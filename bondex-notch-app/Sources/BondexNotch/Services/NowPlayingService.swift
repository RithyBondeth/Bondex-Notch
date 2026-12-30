import AppKit
import Foundation

struct NowPlaying: Equatable, @unchecked Sendable {

    var source: MediaApp
    var title: String
    var artist: String
    var album: String
    var isPlaying: Bool
    var duration: TimeInterval
    var position: TimeInterval
    var artwork: NSImage?
    /// Set instead of `artwork` when the art has to be fetched over the network
    /// (Spotify and every browser report a URL, not bytes).
    var artworkURL: URL?
    /// When `position` was measured, so the UI can advance it between polls
    /// instead of stepping once a second.
    var sampledAt = Date()
    /// False when playback can be seen but not driven — a browser read from its
    /// window title has no handle on the media element to play or pause. The UI
    /// hides the transport rather than offering buttons that do nothing.
    var supportsTransport = true

    /// True for a live stream, which reports no meaningful duration.
    var isLive: Bool { duration <= 0 }

    var progress: Double {
        guard duration > 0 else { return 0 }
        return min(max(position / duration, 0), 1)
    }

    /// `position` carried forward by wall-clock time. Polling is once a second;
    /// this is what keeps the progress bar and elapsed clock moving smoothly in
    /// between.
    func position(at date: Date) -> TimeInterval {
        guard isPlaying else { return position }
        let elapsed = max(date.timeIntervalSince(sampledAt), 0)
        guard duration > 0 else { return position + elapsed }
        return min(position + elapsed, duration)
    }

    func progress(at date: Date) -> Double {
        guard duration > 0 else { return 0 }
        return min(max(position(at: date) / duration, 0), 1)
    }

    static func == (lhs: NowPlaying, rhs: NowPlaying) -> Bool {
        lhs.source == rhs.source
            && lhs.title == rhs.title
            && lhs.artist == rhs.artist
            && lhs.album == rhs.album
            && lhs.isPlaying == rhs.isPlaying
            && lhs.supportsTransport == rhs.supportsTransport
            && abs(lhs.duration - rhs.duration) < 0.5
            && abs(lhs.position - rhs.position) < 0.9
            && lhs.artwork === rhs.artwork
            && lhs.artworkURL == rhs.artworkURL
    }

    /// True when `next` is this sample carried forward in time: the same track
    /// in the same state, at a position the projection already predicts.
    ///
    /// Publishing such a sample changes nothing anyone can see — every view
    /// that shows a position advances it from `sampledAt` — but it still
    /// re-rendered every observer, the peek included, once a second for as
    /// long as anything played.
    func continues(as next: NowPlaying) -> Bool {
        trackKey == next.trackKey
            && isPlaying == next.isPlaying
            && supportsTransport == next.supportsTransport
            && abs(duration - next.duration) < 0.5
            && artwork === next.artwork
            && artworkURL == next.artworkURL
            && abs(position(at: next.sampledAt) - next.position) < 1.5
    }

    /// Identity of the *track*, ignoring transport position. Used to decide when
    /// to refetch artwork and when to announce a change.
    var trackKey: String {
        "\(source.bundleIdentifier)|\(title)|\(artist)|\(album)"
    }
}

/// Reports what the Mac is playing, wherever it is playing from.
///
/// macOS has no public system-wide Now Playing API: `MPNowPlayingInfoCenter`
/// only describes the *current process*, and the private MediaRemote framework
/// has been entitlement-gated since macOS 15.4. So playback is read from the
/// apps themselves — Music and Spotify over their scripting dictionaries, and
/// browsers by evaluating a small script in the tab that owns the media, which
/// is what makes YouTube and other web players visible.
@MainActor
final class NowPlayingService: ObservableObject {

    @Published private(set) var nowPlaying: NowPlaying?
    /// True when Automation access was denied for an app we tried to read.
    @Published private(set) var automationDenied = false
    /// Set when a running browser still has "Allow JavaScript from Apple Events"
    /// turned off, which is the one thing the user has to do by hand for web
    /// media to appear.
    @Published private(set) var blockedBrowser: MediaApp?
    /// The blocked browser has a media site open, so the refusal is hiding
    /// something the user is likely trying to see — not just a docs page.
    @Published private(set) var blockedOnMediaSite = false
    /// Lowercased bundle identifiers of browsers currently connected through
    /// the Bondex Companion Extension (Native Messaging).
    @Published private(set) var connectedExtensionBrowsers: Set<String> = []

    /// Whether browser tabs are scanned at all. Owned by settings.
    var includeBrowsers = true {
        didSet {
            guard includeBrowsers != oldValue else { return }
            if !includeBrowsers {
                blockedBrowser = nil
                connectedExtensionBrowsers = []
                reader.stopExtensionWatcher()
            } else if isRunning {
                reader.startExtensionWatcher()
            }
            reader.resetBrowserState()
        }
    }

    var isRunning: Bool { timer != nil }

    private var timer: Timer?
    private let reader = MediaReader()
    /// Dedicated serial queue for AppleScript / OSA execution so blocking
    /// Apple Events and Dia's pacing sleep never stall Swift Concurrency's
    /// cooperative thread pool.
    private let mediaQueue = DispatchQueue(
        label: "com.bondex.notch.media",
        qos: .utility
    )
    private let events: EventCenter
    private var lastAnnouncedTrackKey: String?
    private var artworkKey: String?
    private var artworkFailureKey: String?
    private var artworkRetryAfter = Date.distantPast
    private var isSampling = false
    /// True while a browser is being quit and reopened with a launch flag.
    /// Pauses media polling so an in-flight `tell application` cannot respawn
    /// the browser mid-quit without its required launch arguments.
    private var isFixingBlockedBrowser = false
    /// Bumped whenever the user issues a transport command (including seek), so
    /// an already-in-flight poll cannot snap the UI back to the pre-seek value.
    private var transportGeneration = 0
    /// Brief grace window held when a playing track temporarily reports empty
    /// between songs (common during Spotify/YouTube track transitions) so the
    /// peek and player do not blink to "Nothing playing" mid-skip.
    static let trackGapGracePeriod: TimeInterval = 1.8
    private var gapClearWorkItem: DispatchWorkItem?
    private var artworkTask: Task<Void, Never>?
    /// Browser launches already told that they are hiding web media, keyed by
    /// bundle and process, so the banner comes once per launch rather than on
    /// every scan — and once more if the browser is reopened the old way.
    private var announcedBlockedLaunches: Set<String> = []
    /// See `seedForPreview`. Always false in the running app.
    private var isPreviewSeeded = false

    init(events: EventCenter) {
        self.events = events
        reader.onExtensionChange = { [weak self] in
            onMainActor { self?.refresh() }
        }
    }

    /// Idempotent: every preference change asks for this again, and restarting
    /// an already-running poll fired a fresh round of Apple Events each time.
    func start(interval: TimeInterval = 1.0) {
        guard !isPreviewSeeded, timer == nil else { return }
        if includeBrowsers {
            reader.startExtensionWatcher()
        }
        refresh()
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            onMainActor { self?.refresh() }
        }
        timer.tolerance = min(interval * 0.2, 0.25)
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        gapClearWorkItem?.cancel()
        gapClearWorkItem = nil
        reader.stopExtensionWatcher()
        artworkTask?.cancel()
        artworkTask = nil
        // If a download was interrupted, the same song must be allowed to start
        // it again when the widget is re-enabled.
        if nowPlaying?.artwork == nil {
            artworkKey = nil
        }
    }

    /// Publishes a track without polling for it, so the offscreen preview tool can
    /// render the playback states on a machine where nothing happens to be
    /// playing. Nothing in the running app calls this.
    ///
    /// Latches polling off for good: a read already in flight would otherwise land
    /// afterwards and clear the seeded track back to "nothing playing".
    func seedForPreview(_ track: NowPlaying?, blockedBrowser: MediaApp? = nil) {
        stop()
        isPreviewSeeded = true
        nowPlaying = track
        self.blockedBrowser = blockedBrowser
        blockedOnMediaSite = blockedBrowser != nil
    }

    // MARK: Transport

    func playPause() {
        if var track = nowPlaying, track.supportsTransport {
            let now = Date()
            track.position = track.position(at: now)
            track.sampledAt = now
            track.isPlaying.toggle()
            nowPlaying = track
        }
        perform(.playPause)
    }

    func next() { perform(.next) }
    func previous() { perform(.previous) }

    /// Activates the application currently providing playback (e.g. Music,
    /// Spotify, or the playing browser).
    @discardableResult
    func activateSourceApp() -> Bool {
        guard let source = nowPlaying?.source else { return false }
        if let app = NSRunningApplication
            .runningApplications(withBundleIdentifier: source.bundleIdentifier)
            .first(where: { !$0.isTerminated }) {
            return app.activate()
        }
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: source.bundleIdentifier) {
            NSWorkspace.shared.openApplication(
                at: url,
                configuration: NSWorkspace.OpenConfiguration()
            )
            return true
        }
        return false
    }

    /// Pure decision for whether an empty poll reading should wait briefly
    /// before clearing the currently shown track (to absorb track-change gaps).
    nonisolated static func shouldHoldThroughGap(
        previous: NowPlaying?,
        next: NowPlaying?,
        sourceStillRunning: Bool
    ) -> Bool {
        guard let previous, next == nil else { return false }
        return previous.isPlaying && sourceStillRunning
    }

    /// Seeks the active player or pinned browser tab to `position` (seconds).
    func seek(to position: TimeInterval) {
        guard var track = nowPlaying,
              track.supportsTransport,
              !track.isLive,
              track.duration > 0,
              position.isFinite else { return }

        let target = min(max(position, 0), track.duration)
        track.position = target
        track.sampledAt = Date()
        nowPlaying = track

        transportGeneration &+= 1
        let source = track.source
        let reader = self.reader
        mediaQueue.async(qos: .userInitiated) { [weak self] in
            reader.seek(to: target, on: source)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
                self?.refresh()
            }
        }
    }

    private func perform(_ command: MediaReader.Transport) {
        guard let track = nowPlaying, track.supportsTransport else { return }
        transportGeneration &+= 1
        let source = track.source
        let reader = self.reader
        mediaQueue.async(qos: .userInitiated) { [weak self] in
            reader.perform(command, on: source)
            // Reflect the new transport state without waiting for the next tick.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
                self?.refresh()
            }
        }
    }

    // MARK: Polling

    private func refresh() {
        // A blocked Apple Event can take seconds; never stack requests or probe
        // a browser that is mid-relaunch.
        guard !isSampling, !isFixingBlockedBrowser else { return }
        isSampling = true

        // Which apps are running is an AppKit question, and `NSWorkspace` traps if
        // it is asked off the main thread — so the target list is resolved here and
        // handed to the reader, which then only talks to Apple Events.
        let reader = self.reader
        let generation = transportGeneration
        let players = MediaApp.runningPlayers()
        let browsers = includeBrowsers ? MediaApp.runningBrowsers() : []

        mediaQueue.async { [weak self] in
            let result = reader.read(players: players, browsers: browsers)
            onMainActor { self?.apply(result, generation: generation) }
        }
    }

    private func apply(_ result: MediaReader.Result, generation: Int) {
        isSampling = false
        guard !isPreviewSeeded, !isFixingBlockedBrowser, generation == transportGeneration else { return }
        automationDenied = result.automationDenied
        connectedExtensionBrowsers = includeBrowsers ? result.connectedExtensionBrowsers : []
        blockedBrowser = includeBrowsers ? result.blockedBrowser : nil
        blockedOnMediaSite = blockedBrowser != nil && result.blockedOnMediaSite
        // Only flash the "hiding what's playing" banner when nothing is shown;
        // when the zero-JS CoreAudio fallback is already displaying the live
        // track, the compact "Enable controls" button handles the upgrade quietly.
        if let browser = blockedBrowser, result.blockedOnMediaSite, result.track == nil {
            announceBlocked(browser)
        }

        guard var track = result.track else {
            let sourceStillRunning = nowPlaying.map { current in
                !NSRunningApplication
                    .runningApplications(withBundleIdentifier: current.source.bundleIdentifier)
                    .filter { !$0.isTerminated }
                    .isEmpty
            } ?? false

            if Self.shouldHoldThroughGap(
                previous: nowPlaying,
                next: nil,
                sourceStillRunning: sourceStillRunning
            ) {
                scheduleGapClear(generation: generation)
                return
            }

            clearPlayback()
            return
        }

        cancelGapClear()

        // Artwork is fetched once per track, so carry the current image across
        // the position-only updates in between.
        if track.artwork == nil, track.trackKey == artworkKey {
            track.artwork = nowPlaying?.artwork
        } else if track.artwork != nil {
            artworkKey = track.trackKey
        }

        if track.trackKey != lastAnnouncedTrackKey, track.isPlaying, !track.title.isEmpty {
            lastAnnouncedTrackKey = track.trackKey
            events.post(NotchEvent(
                kind: .music,
                title: track.title,
                subtitle: track.artist.isEmpty ? track.source.displayName : track.artist
            ))
        }

        if let current = nowPlaying, current.continues(as: track) {
            // Keep the earlier sample: it projects to the same position, and
            // replacing it would redraw the whole panel for nothing.
            fetchArtworkIfNeeded(for: current)
            return
        }
        nowPlaying = track
        fetchArtworkIfNeeded(for: track)
    }

    private func scheduleGapClear(generation: Int) {
        guard gapClearWorkItem == nil else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.transportGeneration == generation else { return }
            self.gapClearWorkItem = nil
            self.clearPlayback()
        }
        gapClearWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.trackGapGracePeriod, execute: work)
    }

    private func cancelGapClear() {
        gapClearWorkItem?.cancel()
        gapClearWorkItem = nil
    }

    private func clearPlayback() {
        cancelGapClear()
        nowPlaying = nil
        lastAnnouncedTrackKey = nil
        artworkKey = nil
        artworkFailureKey = nil
        artworkRetryAfter = .distantPast
        artworkTask?.cancel()
        artworkTask = nil
    }

    // MARK: Browser setup

    /// Tells someone who just opened YouTube in a browser that hides it why the
    /// notch stayed empty — without this, the fix sat in a panel they had no
    /// reason to open. Only for a media site actually open in that browser, so
    /// a browser used for nothing but reading never raises it.
    private func announceBlocked(_ browser: MediaApp) {
        guard let pid = NSRunningApplication
            .runningApplications(withBundleIdentifier: browser.bundleIdentifier)
            .first?.processIdentifier else { return }
        let launch = "\(browser.bundleIdentifier):\(pid)"
        guard announcedBlockedLaunches.insert(launch).inserted else { return }
        events.post(NotchEvent(
            kind: .app,
            title: "\(browser.displayName) is hiding what’s playing",
            subtitle: "Hover the notch to fix it in one click"
        ))
    }

    /// Runs the blocked browser's fix: reopens Dia with its switch, or brings
    /// a browser with a menu setting to the front.
    @discardableResult
    func fixBlockedBrowser() async -> BrowserMediaSetup.Outcome {
        guard let browser = blockedBrowser, let fix = browser.mediaAccessFix else { return .couldNotOpen }
        switch fix {
        case .browserSetting:
            BrowserMediaSetup.bringToFront(browser)
            return .done
        case let .relaunch(arguments):
            guard !isFixingBlockedBrowser else { return .done }
            isFixingBlockedBrowser = true
            transportGeneration &+= 1
            defer { isFixingBlockedBrowser = false }

            // Wait for any in-flight AppleScript/OSA read to finish completely
            // before terminating the browser, so nothing on `mediaQueue` can
            // respawn it without `arguments` while it is shutting down.
            await drainMediaQueue()
            reader.resetBrowserState()

            let outcome = await BrowserMediaSetup.relaunch(browser, arguments: arguments)
            if outcome == .done {
                // Give the browser a moment to restore its windows before the
                // next poll probes its tabs.
                try? await Task.sleep(for: .milliseconds(800))
                reader.resetBrowserState()
                blockedBrowser = nil
                blockedOnMediaSite = false
                announcedBlockedLaunches = announcedBlockedLaunches.filter {
                    !$0.hasPrefix("\(browser.bundleIdentifier):")
                }
                isFixingBlockedBrowser = false
                refresh()
            }
            return outcome
        }
    }

    private func drainMediaQueue() async {
        await withCheckedContinuation { continuation in
            mediaQueue.async {
                continuation.resume()
            }
        }
    }

    /// Remote artwork is fetched off the Apple Event lock, so a slow CDN can
    /// never wedge the transport controls.
    private func fetchArtworkIfNeeded(for track: NowPlaying) {
        guard track.artwork == nil,
              let url = track.artworkURL,
              track.trackKey != artworkKey else { return }

        // A CDN hiccup must not condemn the track to its placeholder forever,
        // but retrying every one-second media poll would be needlessly noisy.
        if track.trackKey == artworkFailureKey, Date() < artworkRetryAfter {
            return
        }

        artworkKey = track.trackKey
        artworkTask?.cancel()
        let key = track.trackKey

        artworkTask = Task { [weak self] in
            var request = URLRequest(url: url)
            request.timeoutInterval = 4
            request.cachePolicy = .returnCacheDataElseLoad
            request.setValue("image/avif,image/webp,image/*,*/*;q=0.8", forHTTPHeaderField: "Accept")

            let image: NSImage?
            do {
                let (data, response) = try await URLSession.shared.data(for: request)
                if let response = response as? HTTPURLResponse,
                   !(200 ... 299).contains(response.statusCode) {
                    image = nil
                } else {
                    image = NSImage(data: data)
                }
            } catch {
                image = nil
            }

            guard let self, !Task.isCancelled else { return }
            // The track may have moved on while the image was in flight.
            guard self.nowPlaying?.trackKey == key else { return }
            guard let image else {
                self.artworkKey = nil
                self.artworkFailureKey = key
                self.artworkRetryAfter = Date().addingTimeInterval(15)
                return
            }
            self.artworkFailureKey = nil
            self.artworkRetryAfter = .distantPast
            self.nowPlaying?.artwork = image
        }
    }
}

// MARK: - Reading

/// Aggregates every place playback can be read from, in priority order.
///
/// Not `@MainActor`: it runs on a background queue behind a shared Apple Event
/// lock, because a single blocked event can stall for seconds.
final class MediaReader: @unchecked Sendable {

    typealias Transport = BrowserMediaReader.Transport

    struct Result {
        var track: NowPlaying?
        var automationDenied = false
        var blockedBrowser: MediaApp?
        /// The blocked browser has a media site open, so it is hiding
        /// something the user is likely trying to see.
        var blockedOnMediaSite = false
        /// Browsers currently feeding media via the Bondex Companion Extension.
        var connectedExtensionBrowsers: Set<String> = []
    }

    private let engine = AppleScriptEngine()
    private let browsers: BrowserMediaReader
    private let extensionMedia: BrowserExtensionMediaService
    /// Music's artwork for the track it was read for. Touched only under the
    /// engine lock, like everything else here.
    private var musicArtworkKey: String?
    private var musicArtwork: NSImage?

    var onExtensionChange: (@Sendable () -> Void)? {
        didSet {
            if let callback = onExtensionChange {
                extensionMedia.onChange = { _ in callback() }
            } else {
                extensionMedia.onChange = nil
            }
        }
    }

    init(extensionMedia: BrowserExtensionMediaService = BrowserExtensionMediaService()) {
        self.browsers = BrowserMediaReader(engine: engine)
        self.extensionMedia = extensionMedia
    }

    func startExtensionWatcher() {
        extensionMedia.start()
    }

    func stopExtensionWatcher() {
        extensionMedia.stop()
    }

    func resetBrowserState() {
        engine.withLock { browsers.reset() }
    }

    /// Support detail for `--diagnose-media`; see `BrowserMediaReader.diagnose`.
    func diagnoseBrowsers(_ apps: [MediaApp]) -> [String] {
        engine.withLock {
            let ext = extensionMedia.refresh()
            var lines: [String] = []
            if !ext.connectedBundleIDs.isEmpty {
                lines.append("extension.connected=\(ext.connectedBundleIDs.sorted().joined(separator: ","))")
            } else {
                lines.append("extension.connected=none")
            }
            let activeAudio = BrowserAudioMonitor.activeOutputBundleIdentifiers(
                runningBundleIDs: Set(apps.map { $0.bundleIdentifier.lowercased() })
            )
            lines.append("coreaudio.activeOutput=\(activeAudio.isEmpty ? "none" : activeAudio.sorted().joined(separator: ","))")
            lines += apps.flatMap { browsers.diagnose($0) }
            return lines
        }
    }

    // MARK: Reading

    /// Music and Spotify win over a browser tab, and a playing source wins over a
    /// paused one — so a paused YouTube tab never hides the album that is actually
    /// playing.
    ///
    /// Both lists are resolved by the caller on the main actor; an empty
    /// `browsers` means web media is switched off or no browser is open.
    func read(players: [MediaApp], browsers browserApps: [MediaApp]) -> Result {
        engine.withLock {
            var result = Result()
            var paused: NowPlaying?

            for app in players {
                let outcome = readPlayer(app)
                if outcome.failure == .automationDenied { result.automationDenied = true }
                guard let track = outcome.track else { continue }
                if track.isPlaying {
                    result.track = track
                    return result
                }
                if paused == nil { paused = track }
            }

            if !browserApps.isEmpty {
                let ext = extensionMedia.refresh()
                result.connectedExtensionBrowsers = ext.connectedBundleIDs

                if let extTrack = ext.activeTrack {
                    if extTrack.isPlaying {
                        result.track = extTrack
                        return result
                    }
                    if paused == nil { paused = extTrack }
                }

                // Skip AppleScript polling for browsers already reporting via
                // the companion extension — zero Automation overhead.
                let remainingBrowsers = browserApps.filter {
                    !ext.connectedBundleIDs.contains($0.bundleIdentifier.lowercased())
                }
                if !remainingBrowsers.isEmpty {
                    let reading = browsers.read(in: remainingBrowsers)
                    switch reading.failure {
                    case .automationDenied: result.automationDenied = true
                    case .javaScriptDisabled:
                        result.blockedBrowser = reading.failedApp
                        result.blockedOnMediaSite = reading.failedOnMediaSite
                    default: break
                    }
                    if let track = reading.track {
                        if track.isPlaying {
                            result.track = track
                            return result
                        }
                        if paused == nil { paused = track }
                    }
                }
            }

            result.track = paused
            return result
        }
    }

    // MARK: Native players

    private func readPlayer(_ app: MediaApp) -> BrowserMediaReader.Reading {
        // Spotify reports duration in milliseconds, Music in seconds.
        let durationExpression = app.engine == .spotify
            ? "((duration of current track) / 1000)"
            : "(duration of current track)"

        let script = app.onlyWhileRunning("""
        tell application "\(app.scriptName)"
            if player state is stopped then return "STOPPED"
            set trackName to name of current track
            set trackArtist to artist of current track
            set trackAlbum to album of current track
            set trackDuration to \(durationExpression)
            set trackPosition to player position
            set playState to (player state as text)
            return trackName & "\\n" & trackArtist & "\\n" & trackAlbum & "\\n" ¬
                & trackDuration & "\\n" & trackPosition & "\\n" & playState
        end tell
        """)

        let outcome = engine.run(script)
        if let failure = outcome.failure {
            return BrowserMediaReader.Reading(track: nil, failure: failure)
        }
        guard let raw = outcome.value, raw != "STOPPED" else {
            return BrowserMediaReader.Reading(track: nil, failure: nil)
        }

        let fields = raw.components(separatedBy: "\n")
        guard fields.count >= 6 else {
            return BrowserMediaReader.Reading(track: nil, failure: nil)
        }

        var track = NowPlaying(
            source: app,
            title: fields[0],
            artist: fields[1],
            album: fields[2],
            isPlaying: fields[5].lowercased().contains("playing"),
            duration: Double(fields[3]) ?? 0,
            position: Double(fields[4]) ?? 0,
            artwork: nil
        )

        switch app.engine {
        case .music:
            // Only Music.app hands over raw artwork bytes. They are the full
            // resolution image — often megabytes — so they are read once per
            // track, not on every one-second poll.
            let key = track.trackKey
            if key != musicArtworkKey || musicArtwork == nil {
                musicArtwork = readMusicArtwork(app)
                musicArtworkKey = key
            }
            track.artwork = musicArtwork
        case .spotify:
            track.artworkURL = engine
                .run(app.onlyWhileRunning(
                    "tell application \"Spotify\" to return artwork url of current track"
                ))
                .value
                .flatMap(URL.init(string:))
        case .webkit, .chromium, .dia, .external:
            break
        }

        return BrowserMediaReader.Reading(track: track, failure: nil)
    }

    private func readMusicArtwork(_ app: MediaApp) -> NSImage? {
        let script = app.onlyWhileRunning("""
        tell application "Music"
            if (count of artworks of current track) is 0 then return missing value
            return data of artwork 1 of current track
        end tell
        """)
        guard let data = engine.runForData(script) else { return nil }
        return NSImage(data: data)
    }

    // MARK: Transport

    func perform(_ transport: Transport, on app: MediaApp) {
        engine.withLock {
            if app.isBrowser {
                if extensionMedia.perform(transport, on: app.bundleIdentifier) {
                    return
                }
                _ = browsers.perform(transport, on: app)
                return
            }

            let verb: String
            switch transport {
            case .playPause: verb = "playpause"
            case .next: verb = "next track"
            // A single `previous track` already restarts the track when the
            // position is past ~2s, which is what users expect from one tap.
            case .previous: verb = "previous track"
            }
            _ = engine.run(app.onlyWhileRunning(
                "tell application \"\(app.scriptName)\" to \(verb)"
            ))
        }
    }

    func seek(to position: TimeInterval, on app: MediaApp) {
        engine.withLock {
            if app.isBrowser {
                if extensionMedia.seek(to: position, on: app.bundleIdentifier) {
                    return
                }
                _ = browsers.seek(to: position, on: app)
                return
            }
            let script = Self.seekScript(to: position, for: app)
            guard !script.isEmpty else { return }
            _ = engine.run(script)
        }
    }

    static func seekScript(to position: TimeInterval, for app: MediaApp) -> String {
        guard !app.isBrowser else { return "" }
        let clamped = position.isFinite ? max(position, 0) : 0
        let seconds = String(format: "%.3f", locale: Locale(identifier: "en_US_POSIX"), clamped)
        return app.onlyWhileRunning(
            "tell application \"\(app.scriptName)\" to set player position to \(seconds)"
        )
    }
}
