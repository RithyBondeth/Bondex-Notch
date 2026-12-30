import Darwin
import Foundation

// MARK: - Shared Bridge Models

struct BrowserBridgeTrack: Codable, Equatable, Sendable {
    var title: String
    var artist: String
    var album: String
    var isPlaying: Bool
    var duration: Double
    var position: Double
    var artworkURL: String?
    var pageURL: String?
    var tabID: Int?
    var sampledAt: Date

    func toNowPlaying(source: MediaApp) -> NowPlaying {
        let validDuration = duration.isFinite && duration > 0 ? duration : 0
        let validPosition = position.isFinite && position >= 0 ? position : 0
        let validArtwork = artworkURL.flatMap { raw -> URL? in
            guard let url = URL(string: raw),
                  let scheme = url.scheme?.lowercased(),
                  scheme == "https" || scheme == "http"
            else { return nil }
            return url
        }
        return NowPlaying(
            source: source,
            title: BrowserMediaReader.strippedTitle(title),
            artist: artist,
            album: album,
            isPlaying: isPlaying,
            duration: validDuration,
            position: validPosition,
            artwork: nil,
            artworkURL: validArtwork,
            sampledAt: sampledAt,
            supportsTransport: true
        )
    }
}

struct BrowserBridgeState: Codable, Equatable, Sendable {
    var sessionID: String
    var pid: Int32
    var browserBundleID: String
    var browserName: String
    var track: BrowserBridgeTrack?
    var updatedAt: Date
}

struct BrowserBridgeCommandPayload: Codable, Equatable, Sendable {
    enum Action: String, Codable, Equatable, Sendable {
        case playPause
        case next
        case previous
        case seek
    }

    var id: String
    var action: Action
    var position: Double?
    var createdAt: Date
}

// MARK: - Receiver Service

/// Watches playback state published by the Bondex Companion Browser Extension
/// over Chrome/Firefox Native Messaging (`~/.bondex-notch/media/states/`) and
/// dispatches transport commands (`playPause`, `next`, `previous`, `seek`)
/// back to the connected bridge process.
///
/// Uses a `DispatchSourceFileSystemObject` watcher with zero open network ports
/// and zero macOS Automation or JavaScript-from-Apple-Events prompts.
final class BrowserExtensionMediaService: @unchecked Sendable {

    nonisolated static var rootDirectory: URL {
        URL(fileURLWithPath: NSHomeDirectory())
            .appendingPathComponent(".bondex-notch/media", isDirectory: true)
    }

    nonisolated static func statesDirectory(root: URL = rootDirectory) -> URL {
        root.appendingPathComponent("states", isDirectory: true)
    }

    nonisolated static func commandsDirectory(root: URL = rootDirectory) -> URL {
        root.appendingPathComponent("commands", isDirectory: true)
    }

    struct Snapshot: Equatable, Sendable {
        var connectedBundleIDs: Set<String> = []
        var activeTrack: NowPlaying?
        var activeSessionID: String?
        var activeBrowserBundleID: String?
    }

    /// Backstop expiry in case a browser crashes hard and leaves a stale state file.
    nonisolated static let playingStaleAfter: TimeInterval = 45
    nonisolated static let sessionStaleAfter: TimeInterval = 10 * 60

    private let root: URL
    private let lock = NSLock()
    private var currentSnapshot = Snapshot()
    private var source: DispatchSourceFileSystemObject?
    private var descriptor: CInt = -1
    private var isStarted = false
    private let watchQueue = DispatchQueue(
        label: "com.bondex.notch.browser-extension.watch",
        qos: .utility
    )

    /// Invoked whenever the extension state changes on disk.
    var onChange: (@Sendable (Snapshot) -> Void)?

    init(root: URL = BrowserExtensionMediaService.rootDirectory) {
        self.root = root
    }

    var snapshot: Snapshot {
        lock.lock()
        defer { lock.unlock() }
        return currentSnapshot
    }

    func start() {
        lock.lock()
        guard !isStarted else {
            lock.unlock()
            return
        }
        isStarted = true
        lock.unlock()

        let statesDir = Self.statesDirectory(root: root)
        let commandsDir = Self.commandsDirectory(root: root)
        try? FileManager.default.createDirectory(at: statesDir, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: commandsDir, withIntermediateDirectories: true)

        watch(statesDir)
        refresh()
    }

    func stop() {
        lock.lock()
        guard isStarted else {
            lock.unlock()
            return
        }
        isStarted = false
        let existingSource = source
        source = nil
        descriptor = -1
        currentSnapshot = Snapshot()
        lock.unlock()

        existingSource?.cancel()
    }

    @discardableResult
    func refresh(now: Date = Date()) -> Snapshot {
        let next = Self.readSnapshot(root: root, now: now)
        let changed: Bool
        let callback: (@Sendable (Snapshot) -> Void)?
        lock.lock()
        changed = (next != currentSnapshot)
        currentSnapshot = next
        callback = onChange
        lock.unlock()
        if changed {
            callback?(next)
        }
        return next
    }

    /// Sends a transport command (`playPause`, `next`, `previous`) to the
    /// connected extension session owning `bundleIdentifier`.
    @discardableResult
    func perform(
        _ transport: BrowserMediaReader.Transport,
        on bundleIdentifier: String
    ) -> Bool {
        let action: BrowserBridgeCommandPayload.Action
        switch transport {
        case .playPause: action = .playPause
        case .next: action = .next
        case .previous: action = .previous
        }
        return sendCommand(action: action, position: nil, bundleIdentifier: bundleIdentifier)
    }

    /// Seeks the active extension-tracked media element to `position` seconds.
    @discardableResult
    func seek(to position: TimeInterval, on bundleIdentifier: String) -> Bool {
        let clamped = position.isFinite ? max(position, 0) : 0
        return sendCommand(action: .seek, position: clamped, bundleIdentifier: bundleIdentifier)
    }

    private func sendCommand(
        action: BrowserBridgeCommandPayload.Action,
        position: Double?,
        bundleIdentifier: String
    ) -> Bool {
        let current = refresh()
        guard let sessionID = current.activeSessionID,
              current.activeBrowserBundleID?.lowercased() == bundleIdentifier.lowercased(),
              Self.isValidSessionID(sessionID)
        else { return false }

        let commandsDir = Self.commandsDirectory(root: root)
        try? FileManager.default.createDirectory(at: commandsDir, withIntermediateDirectories: true)
        let payload = BrowserBridgeCommandPayload(
            id: UUID().uuidString,
            action: action,
            position: position,
            createdAt: Date()
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(payload) else { return false }
        let file = commandsDir.appendingPathComponent("\(sessionID).json")
        do {
            try data.write(to: file, options: .atomic)
            return true
        } catch {
            Log.music.error("Failed to write browser extension command: \(error.localizedDescription)")
            return false
        }
    }

    private func watch(_ directory: URL) {
        let fd = open(directory.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let dispatchSource = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .extend, .rename, .delete],
            queue: watchQueue
        )
        dispatchSource.setEventHandler { [weak self] in
            _ = self?.refresh()
        }
        dispatchSource.setCancelHandler {
            close(fd)
        }

        lock.lock()
        guard isStarted else {
            lock.unlock()
            dispatchSource.cancel()
            return
        }
        descriptor = fd
        source = dispatchSource
        lock.unlock()

        dispatchSource.resume()
    }

    // MARK: State reading

    nonisolated static func readSnapshot(
        root: URL = rootDirectory,
        now: Date = Date(),
        processAlive: (Int32) -> Bool = isProcessAlive
    ) -> Snapshot {
        let statesDir = statesDirectory(root: root)
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: statesDir,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )) ?? []

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        var liveStates: [BrowserBridgeState] = []
        for url in urls where url.pathExtension == "json" {
            let name = url.deletingPathExtension().lastPathComponent
            guard isValidSessionID(name),
                  let data = try? Data(contentsOf: url),
                  let state = try? decoder.decode(BrowserBridgeState.self, from: data)
            else { continue }

            let age = now.timeIntervalSince(state.updatedAt)
            let alive = state.pid > 0 && processAlive(state.pid)
            if !alive || age > sessionStaleAfter {
                try? FileManager.default.removeItem(at: url)
                continue
            }
            liveStates.append(state)
        }

        let connected = Set(liveStates.map { $0.browserBundleID.lowercased() })

        // Pick the best track: playing beats paused, newest update wins ties.
        let candidates: [(state: BrowserBridgeState, track: BrowserBridgeTrack)] = liveStates
            .compactMap { state in
                guard let track = state.track, !track.title.isEmpty else { return nil }
                // A playing track should be heartbeating; if the bridge went quiet
                // past `playingStaleAfter`, treat it as paused rather than stuck playing.
                var adjusted = track
                if adjusted.isPlaying && now.timeIntervalSince(state.updatedAt) > playingStaleAfter {
                    adjusted.isPlaying = false
                }
                return (state, adjusted)
            }
            .sorted { lhs, rhs in
                if lhs.track.isPlaying != rhs.track.isPlaying {
                    return lhs.track.isPlaying
                }
                return lhs.state.updatedAt > rhs.state.updatedAt
            }

        guard let best = candidates.first else {
            return Snapshot(connectedBundleIDs: connected)
        }

        let mediaApp = MediaApp.matching(bundleIdentifier: best.state.browserBundleID)
            ?? MediaApp(
                bundleIdentifier: best.state.browserBundleID,
                scriptName: best.state.browserName,
                displayName: best.state.browserName,
                engine: .external,
                canEnableJavaScript: false
            )

        return Snapshot(
            connectedBundleIDs: connected,
            activeTrack: best.track.toNowPlaying(source: mediaApp),
            activeSessionID: best.state.sessionID,
            activeBrowserBundleID: best.state.browserBundleID
        )
    }

    nonisolated static func isValidSessionID(_ value: String) -> Bool {
        !value.isEmpty
            && value.count <= 64
            && value.allSatisfy {
                $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_")
            }
    }

    nonisolated static func isProcessAlive(_ pid: Int32) -> Bool {
        guard pid > 1 else { return false }
        if kill(pid, 0) == 0 { return true }
        return errno == EPERM
    }
}
