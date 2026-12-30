import AppKit
import Darwin
import Foundation
import SwiftUI

// MARK: - Model

/// A coding agent, identified by the name its hook signals with.
///
/// Deliberately *open* rather than a fixed enum. Bondex ships marks, tints and
/// setup instructions for the agents it knows, but an agent it has never heard
/// of still gets to report itself — it simply shows up under the generic mark
/// with whatever name the hook passed. A closed list would mean every new agent
/// needed a release before it could light the notch at all.
///
/// The name becomes a *path component* (the signal file is named for it), so it
/// is sanitised at construction rather than trusted: `--agent-busy ../../../foo`
/// must not be able to write outside the signal directory.
struct AgentKind: Hashable, Identifiable, Sendable {

    /// Lowercased, filesystem-safe. Also the signal file's name.
    let id: String

    /// Rejects anything that is not a plain name, rather than sanitising it into
    /// one. Silently stripping characters would map two different agents onto the
    /// same signal file, and quietly turn a typo into a different agent.
    init?(name: String) {
        let lowered = name.lowercased()
        let isPlain = !lowered.isEmpty
            && lowered.count <= 32
            && lowered.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }
        guard isPlain else { return nil }
        id = lowered
    }

    /// For the built-in list, whose names are known good.
    private init(known id: String) { self.id = id }

    static let claude = AgentKind(known: "claude")
    static let codex = AgentKind(known: "codex")
    static let antigravity = AgentKind(known: "antigravity")
    static let cursor = AgentKind(known: "cursor")
    static let gemini = AgentKind(known: "gemini")
    static let opencode = AgentKind(known: "opencode")
    static let ollama = AgentKind(known: "ollama")

    /// The agents Bondex ships artwork and setup instructions for. Anything else
    /// still works; it just arrives without either.
    static let known: [AgentKind] = [.claude, .codex, .antigravity, .cursor, .gemini, .opencode, .ollama]

    var isKnown: Bool { Self.known.contains(self) }

    var displayName: String {
        switch id {
        case Self.claude.id: return "Claude"
        case Self.codex.id: return "Codex"
        case Self.antigravity.id: return "Antigravity"
        case Self.cursor.id: return "Cursor"
        case Self.gemini.id: return "Gemini"
        // Lowercase is the project's own styling, not a typo.
        case Self.opencode.id: return "opencode"
        case Self.ollama.id: return "Ollama"
        default: return id.prefix(1).uppercased() + id.dropFirst()
        }
    }

    /// Claude's mark, as pixel art: one string per row, `X` for a filled cell.
    ///
    /// The other marks are curves and are built in `AgentMarks`; this one is a
    /// grid because it *is* a grid — squared-off blocks that a path description
    /// would only make harder to read. Nil for every other agent.
    ///
    /// Used nominatively: these identify the products themselves, which is the
    /// one thing a product's mark is always allowed to do.
    var pixelMark: [String]? {
        guard self == .claude else { return nil }
        return [
            "..XXXXXXXXXXXX..",
            "..XXXXXXXXXXXX..",
            "..XX.XXXXXX.XX..",
            "..XX.XXXXXX.XX..",
            "XXXXXXXXXXXXXXXX",
            "XXXXXXXXXXXXXXXX",
            "..XXXXXXXXXXXX..",
            "..XXXXXXXXXXXX..",
            "...X.X....X.X...",
            "...X.X....X.X..."
        ]
    }

    var tint: Color {
        switch id {
        // Each product's own colour, so the mark reads as itself rather than as
        // a recoloured copy of itself.
        case Self.claude.id: return Color(red: 0.851, green: 0.467, blue: 0.341)
        case Self.codex.id: return Color(red: 0.42, green: 0.45, blue: 0.98)
        case Self.antigravity.id: return Color(red: 0.30, green: 0.56, blue: 0.98)
        case Self.cursor.id: return Color(red: 0.90, green: 0.92, blue: 0.96)
        case Self.gemini.id: return Color(red: 0.36, green: 0.62, blue: 1.0)
        case Self.opencode.id: return Color(red: 0.94, green: 0.94, blue: 0.96)
        case Self.ollama.id: return Color(red: 0.86, green: 0.86, blue: 0.88)
        // Unknown agents borrow the generic mark, so they borrow its colour too.
        default: return Color(red: 0.86, green: 0.86, blue: 0.88)
        }
    }

    /// Executable name, as it appears on disk, for the "is this installed"
    /// check that decides whether Settings offers setup instructions.
    ///
    /// Case matters: Claude Code's binary is `claude`, while the Claude desktop
    /// app's is `Claude`. Matching case-insensitively would report the desktop
    /// app as a coding agent.
    var executableName: String {
        switch id {
        case Self.antigravity.id: return "Antigravity"
        case Self.cursor.id: return "Cursor"
        default: return id
        }
    }

    var alternateExecutableNames: [String] {
        switch id {
        case Self.antigravity.id: return ["agy"]
        case Self.cursor.id: return ["cursor-agent"]
        case Self.gemini.id: return ["Gemini"]
        default: return []
        }
    }

}

/// One agent, and what it is currently doing.
struct AgentActivity: Identifiable, Equatable {
    let kind: AgentKind
    /// Identifies one concurrent session of `kind`, when a hook supplies one.
    var sessionID: String? = nil
    /// When this run of work began, for the elapsed clock in the peek.
    var startedAt: Date
    /// Optional one-line description the agent supplied, e.g. a tool name.
    var status: String?
    /// Project name from the hook's working directory, when available.
    var project: String? = nil
    /// Working directory reported by the hook, when available.
    var cwd: String? = nil
    /// Bundle identifier of the terminal or IDE hosting the agent process.
    var hostBundleIdentifier: String? = nil
    /// True when a lifecycle hook reported real work. False means Bondex only
    /// knows that the process is open, which must not be presented as thinking.
    var isHookReported = true
    /// Stopped and waiting on the user: a permission prompt, a question, a plan
    /// to approve. `status` then says what it is waiting for.
    var needsAttention = false

    var id: String { sessionID.map { "\(kind.id).\($0)" } ?? kind.id }

    func elapsed(at date: Date = Date()) -> TimeInterval {
        max(date.timeIntervalSince(startedAt), 0)
    }
}

// MARK: - Service

/// Reports when a coding agent is open or working, so the notch can show it.
///
/// Hook signals remain the authoritative source for the detailed live state:
/// "Thinking", "Editing", and so on. Desktop hosts do not all forward user hooks,
/// though, so process presence is also shown as a conservative `Open` fallback.
/// Presence never claims that the agent is actively thinking; it only prevents a
/// running Claude or Codex session from disappearing from the UI completely.
///
/// So the mechanism is a file the agent touches, and the setup is one hook. That
/// costs a one-time configuration step and buys an answer that is exactly right,
/// including the part no heuristic could ever recover: *what* the agent is doing.
///
/// CPU is deliberately not used. Agents spend most of a turn waiting on network
/// responses or child tools, so low CPU says nothing useful about whether a turn
/// is in progress.
@MainActor
final class AgentActivityService: ObservableObject {

    /// Agents currently working, most recently started first.
    @Published private(set) var active: [AgentActivity] = []
    /// Agents with a process running right now, for the Settings hints.
    @Published private(set) var installed: Set<AgentKind> = []

    /// How stale a signal file may be before the agent is assumed to have died
    /// without cleaning up.
    ///
    /// Generous, because it is a *backstop*, not the normal path: a `Stop` hook
    /// removes the file the moment a turn ends, so this only matters when an
    /// agent is killed mid-run. Too short and a long single tool call — a test
    /// suite, a build — would blink the indicator out halfway through.
    nonisolated static let staleAfter: TimeInterval = 90

    /// The backstop for an agent waiting on the user.
    ///
    /// Much longer, because waiting is exactly when no heartbeat arrives: the
    /// agent is blocked until someone answers. Held to the ordinary 90 seconds,
    /// "needs you" would vanish from the notch after a minute and a half of
    /// being ignored — the moment it matters most. Still finite, so an agent
    /// killed at a prompt does not haunt the notch forever.
    nonisolated static let attentionStaleAfter: TimeInterval = 30 * 60

    /// Called when an agent starts waiting on the user, once per wait.
    var onNeedsAttention: ((AgentActivity) -> Void)?
    /// Called when a run ends, with how long it took.
    var onFinished: ((AgentKind, TimeInterval) -> Void)?

    /// Where an agent declares itself busy.
    ///
    /// One file per agent, named for it. Its modification date is the heartbeat
    /// and its first line, if any, is a status to show. Removing it means idle.
    nonisolated static var signalDirectory: URL {
        URL(fileURLWithPath: NSHomeDirectory())
            .appendingPathComponent(".bondex-notch/agents", isDirectory: true)
    }

    struct Signal: Equatable {
        let date: Date
        let status: String?
        let needsAttention: Bool
        let project: String?
        var cwd: String? = nil
        var hostBundleIdentifier: String? = nil
    }

    struct SignalReference: Hashable, Sendable {
        let kind: AgentKind
        let sessionID: String?

        var id: String { sessionID.map { "\(kind.id).\($0)" } ?? kind.id }
        var filename: String { id }
    }

    typealias AppActivator = @MainActor (_ bundleIdentifier: String) -> Bool

    private let events: EventCenter
    private let directory: URL
    private let activateApplication: AppActivator
    private var source: DispatchSourceFileSystemObject?
    private var descriptor: CInt = -1
    /// Runs only while something is active, to expire a stale signal. There is
    /// nothing to poll for when no agent is working — the watcher wakes us.
    private var expiryTimer: Timer?
    private var presenceTimer: Timer?
    private var isStarted = false
    private var presencePollingPaused = false
    private var presentAgents: Set<AgentKind> = []
    private var presenceStartedAt: [AgentKind: Date] = [:]
    /// Keyed by `AgentActivity.id` so concurrent sessions of the same agent
    /// keep independent clocks and completion tracking.
    private var workingStartedAt: [String: (kind: AgentKind, startedAt: Date)] = [:]
    /// Activity IDs already reported as waiting, so each wait is announced once.
    private var waitingAgents: Set<String> = []

    init(
        events: EventCenter,
        signalDirectory: URL = AgentActivityService.signalDirectory,
        activateApplication: @escaping AppActivator = AgentActivityService.activateRunningApplication
    ) {
        self.events = events
        self.directory = signalDirectory
        self.activateApplication = activateApplication
    }

    var isWorking: Bool { !active.isEmpty }

    // MARK: Lifecycle

    /// Idempotent. It is asked for again on every preference change, and a
    /// restart forgot when each run began — so every working agent's clock in
    /// the peek jumped back to the time since its last tool call.
    func start() {
        guard !isStarted else { return }
        isStarted = true
        // Created eagerly: a directory watcher needs something to watch, and a
        // hook firing before the directory exists would otherwise be the one
        // signal that goes missing.
        try? FileManager.default.createDirectory(
            at: directory, withIntermediateDirectories: true
        )
        watch()
        refresh()
        if !presencePollingPaused {
            startPresenceTimer()
        }
    }

    /// Pauses the 5-second `proc_pidpath` scan while the display is asleep or
    /// locked, while keeping the `DispatchSource` hook watcher live so long
    /// agent runs still deliver "Needs you" and completion notifications.
    func setPresencePollingPaused(_ paused: Bool) {
        guard presencePollingPaused != paused else { return }
        presencePollingPaused = paused
        guard isStarted else { return }
        if paused {
            presenceTimer?.invalidate()
            presenceTimer = nil
        } else {
            startPresenceTimer()
        }
    }

    private func startPresenceTimer() {
        guard presenceTimer == nil else { return }
        refreshPresence()
        // Desktop agents may not emit hooks, so presence is user-visible and
        // needs to react promptly when one launches or quits.
        let timer = Timer(timeInterval: 5, repeats: true) { [weak self] _ in
            onMainActor { self?.refreshPresence() }
        }
        timer.tolerance = 1.0
        RunLoop.main.add(timer, forMode: .common)
        presenceTimer = timer
    }

    func stop() {
        isStarted = false
        source?.cancel()
        source = nil
        descriptor = -1
        expiryTimer?.invalidate()
        expiryTimer = nil
        presenceTimer?.invalidate()
        presenceTimer = nil
        presentAgents.removeAll()
        presenceStartedAt.removeAll()
        workingStartedAt.removeAll()
        waitingAgents.removeAll()
        active = []
    }

    /// Publishes agents without reading the filesystem, so the offscreen preview
    /// tool can render the indicator on a machine where nothing is running.
    func seedForPreview(_ activities: [AgentActivity]) {
        stop()
        active = activities
    }

    // MARK: Signals

    private func watch() {
        descriptor = open(directory.path, O_EVTONLY)
        guard descriptor >= 0 else {
            Log.agent.error("Could not watch the agent signal directory")
            return
        }
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: descriptor,
            eventMask: [.write, .extend, .rename, .delete],
            queue: .main
        )
        source.setEventHandler { [weak self] in
            onMainActor { self?.refresh() }
        }
        source.setCancelHandler { [descriptor] in
            if descriptor >= 0 { close(descriptor) }
        }
        source.resume()
        self.source = source
    }

    func refresh() {
        let now = Date()
        var fresh: [AgentActivity] = []

        for reference in Self.signalledReferences(directory: directory) {
            guard let signal = Self.readSignal(
                for: reference.kind,
                sessionID: reference.sessionID,
                directory: directory
            ),
                  Self.isFresh(signal, at: now)
            else { continue }

            // The *file's* date is a heartbeat that moves on every tool call, so
            // the run's start is remembered here instead — otherwise the elapsed
            // clock in the peek would reset itself every few seconds.
            let started = workingStartedAt[reference.id]?.startedAt ?? signal.date
            workingStartedAt[reference.id] = (reference.kind, started)
            fresh.append(AgentActivity(
                kind: reference.kind,
                sessionID: reference.sessionID,
                startedAt: started,
                status: signal.status,
                project: signal.project,
                cwd: signal.cwd,
                hostBundleIdentifier: signal.hostBundleIdentifier,
                needsAttention: signal.needsAttention
            ))
        }

        // Anything that was working and is no longer reporting has finished.
        // Keyed off each session ID rather than only `AgentKind`, so one
        // session finishing never ends or drops a sibling session of the same
        // agent.
        let stillWorkingIDs = Set(fresh.map(\.id))
        for id in Array(workingStartedAt.keys) where !stillWorkingIDs.contains(id) {
            finish(id)
        }

        // A running desktop/CLI host is the fallback when lifecycle hooks are
        // unavailable. Never overwrite a richer hook-backed activity.
        let stillWorkingKinds = Set(fresh.map(\.kind))
        for kind in presentAgents where !stillWorkingKinds.contains(kind) {
            let started = presenceStartedAt[kind] ?? now
            presenceStartedAt[kind] = started
            fresh.append(AgentActivity(
                kind: kind,
                startedAt: started,
                status: "Open",
                isHookReported: false
            ))
        }
        for kind in Array(presenceStartedAt.keys) where !presentAgents.contains(kind) {
            presenceStartedAt.removeValue(forKey: kind)
        }

        // An agent waiting on you first; then most recently started, so the
        // agent you just set going is the one nearest the notch.
        fresh.sort {
            if $0.needsAttention != $1.needsAttention { return $0.needsAttention }
            if $0.startedAt != $1.startedAt { return $0.startedAt > $1.startedAt }
            return $0.id < $1.id
        }
        announceNewWaits(in: fresh)
        if fresh != active { active = fresh }
        scheduleExpiry()
    }

    /// Collapses concurrent hook-reported sessions of the same agent into one
    /// compact notch entry per `AgentKind`.
    ///
    /// Keeps the compact notch uncluttered — one orb and one clock per agent
    /// kind — while the expanded overlay (`AgentActivityCard`) continues to
    /// list every concurrent session with its individual project and status.
    /// When any sibling session of the same agent needs attention, the compact
    /// entry surfaces that prompt; otherwise it tracks the earliest `startedAt`
    /// so the single clock stays steady as sibling sessions come and go.
    nonisolated static func compactPeekActivities(from active: [AgentActivity]) -> [AgentActivity] {
        var result: [AgentActivity] = []
        var indexByKind: [AgentKind: Int] = [:]

        for activity in active where activity.isHookReported {
            if let index = indexByKind[activity.kind] {
                var existing = result[index]
                if activity.startedAt < existing.startedAt {
                    existing.startedAt = activity.startedAt
                }
                if activity.needsAttention && !existing.needsAttention {
                    existing.needsAttention = true
                    existing.status = activity.status
                }
                result[index] = existing
            } else {
                var collapsed = activity
                // Stable per-agent identity so the orb animation never resets
                // when one concurrent session stops while another continues.
                collapsed.sessionID = nil
                indexByKind[activity.kind] = result.count
                result.append(collapsed)
            }
        }
        return result
    }

    /// Whether a signal still describes a live agent.
    nonisolated static func isFresh(
        _ signal: (date: Date, status: String?, needsAttention: Bool),
        at now: Date
    ) -> Bool {
        now.timeIntervalSince(signal.date)
            < (signal.needsAttention ? attentionStaleAfter : staleAfter)
    }

    nonisolated static func isFresh(_ signal: Signal, at now: Date) -> Bool {
        isFresh((signal.date, signal.status, signal.needsAttention), at: now)
    }

    private func announceNewWaits(in activities: [AgentActivity]) {
        let waiting = Set(activities.filter(\.needsAttention).map(\.id))
        for activity in activities
        where activity.needsAttention && !waitingAgents.contains(activity.id) {
            // Into the feed, so a wait you missed leaves a trace; not as a
            // banner, because the peek is already showing it.
            events.post(NotchEvent(
                kind: .agent,
                title: "\(activity.kind.displayName) needs you",
                subtitle: activity.status,
                agent: activity.kind
            ))
            onNeedsAttention?(activity)
        }
        waitingAgents = waiting
    }

    /// Every agent with at least one signal file present.
    ///
    /// Read from the directory rather than from `AgentKind.known`, which is what
    /// lets an agent Bondex has never heard of report itself. Names that are not
    /// plain (a stray dotfile, anything with a path separator in it) are dropped
    /// rather than trusted.
    nonisolated static func signalledAgents(fileManager: FileManager = .default) -> [AgentKind] {
        var seen = Set<AgentKind>()
        return signalledReferences(fileManager: fileManager)
            .map(\.kind)
            .filter { seen.insert($0).inserted }
    }

    /// Every agent/session signal file currently present in `signalDirectory`.
    nonisolated static func signalledReferences(
        directory: URL = signalDirectory,
        fileManager: FileManager = .default
    ) -> [SignalReference] {
        let names = (try? fileManager.contentsOfDirectory(atPath: directory.path)) ?? []
        return names.compactMap(parseSignalFilename)
    }

    /// Turns a hook's `session_id` into a filesystem-safe suffix so concurrent
    /// sessions of the same agent write to separate signal files without ever
    /// escaping `signalDirectory`.
    nonisolated static func sanitizeSessionID(_ raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else { return nil }
        let lowered = trimmed.lowercased()
        let isPlain = lowered.count <= 64
            && lowered.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }
        if isPlain { return lowered }

        // Deterministic FNV-1a 64-bit hash keeps distinct non-plain session IDs
        // separated while staying strictly path-safe.
        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in trimmed.utf8 {
            hash ^= UInt64(byte)
            hash &*= 1_099_511_628_211
        }
        return String(format: "s-%016llx", hash)
    }

    /// Parses either a legacy `<agent>` filename or a session-scoped
    /// `<agent>.<session>` filename.
    nonisolated static func parseSignalFilename(_ filename: String) -> SignalReference? {
        guard !filename.isEmpty else { return nil }
        guard let dot = filename.firstIndex(of: ".") else {
            guard let kind = AgentKind(name: filename) else { return nil }
            return SignalReference(kind: kind, sessionID: nil)
        }
        let agentPart = String(filename[..<dot])
        let sessionPart = String(filename[filename.index(after: dot)...])
        guard let kind = AgentKind(name: agentPart),
              !sessionPart.isEmpty,
              sessionPart.count <= 64,
              sessionPart.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") })
        else { return nil }
        return SignalReference(kind: kind, sessionID: sessionPart.lowercased())
    }

    nonisolated static func signalURL(
        for kind: AgentKind,
        sessionID: String? = nil,
        directory: URL = signalDirectory
    ) -> URL {
        let filename = sanitizeSessionID(sessionID).map { "\(kind.id).\($0)" } ?? kind.id
        return directory.appendingPathComponent(filename)
    }

    /// A signal that stops being refreshed has to expire on its own: the file has
    /// not changed, so the directory watcher will never fire again for it.
    private func scheduleExpiry() {
        expiryTimer?.invalidate()
        expiryTimer = nil
        guard !active.isEmpty else { return }
        let timer = Timer(timeInterval: 5, repeats: true) { [weak self] _ in
            onMainActor { self?.refresh() }
        }
        timer.tolerance = 1.0
        RunLoop.main.add(timer, forMode: .common)
        expiryTimer = timer
    }

    /// Posts to the feed when a run ends, so work you walked away from leaves a
    /// trace. Feed only — the peek reported it live for the whole run, and a
    /// banner afterwards would announce something you just watched happen.
    private func finish(_ id: String) {
        guard let entry = workingStartedAt.removeValue(forKey: id) else { return }
        let elapsed = Date().timeIntervalSince(entry.startedAt)
        onFinished?(entry.kind, elapsed)
        // Anything this short is not a piece of work worth a line in the feed.
        guard elapsed >= 20 else { return }
        events.post(NotchEvent(
            kind: .agent,
            title: "\(entry.kind.displayName) finished",
            subtitle: "Worked for \(elapsed.clockString)",
            agent: entry.kind
        ))
    }

    /// Reads one agent's (or session's) signal file: when it was last touched,
    /// the optional status line, attention marker, and optional project name.
    nonisolated static func readSignal(
        for kind: AgentKind,
        sessionID: String? = nil,
        directory: URL = signalDirectory,
        fileManager: FileManager = .default
    ) -> Signal? {
        let url = signalURL(for: kind, sessionID: sessionID, directory: directory)
        guard let values = try? url.resourceValues(forKeys: [.contentModificationDateKey]),
              let date = values.contentModificationDate
        else { return nil }

        // Line 1: status. Line 2: exact `attention` marker (empty for busy).
        // Line 3 (optional): project name from the hook's working directory.
        // Line 4 (optional): working directory (`cwd`).
        // Line 5 (optional): host terminal/IDE bundle identifier.
        let lines = ((try? String(contentsOf: url, encoding: .utf8)) ?? "")
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
        let status = lines.first.flatMap { $0.isEmpty ? nil : String($0.prefix(60)) }
        let needsAttention = lines.count > 1 && lines[1] == attentionMarker
        let project = lines.count > 2 ? (lines[2].isEmpty ? nil : String(lines[2].prefix(80))) : nil
        let cwd = lines.count > 3 ? (lines[3].isEmpty ? nil : String(lines[3].prefix(512))) : nil
        let host = lines.count > 4 ? (lines[4].isEmpty ? nil : String(lines[4].prefix(128))) : nil
        return Signal(
            date: date,
            status: status,
            needsAttention: needsAttention,
            project: project,
            cwd: cwd,
            hostBundleIdentifier: host
        )
    }

    private nonisolated static let attentionMarker = "attention"

    // MARK: Writing (the CLI side)

    /// Marks an agent busy. Called by `--agent-busy`, which is what a hook runs.
    nonisolated static func markBusy(
        _ kind: AgentKind,
        status: String?,
        sessionID: String? = nil,
        project: String? = nil,
        cwd: String? = nil,
        hostBundleIdentifier: String? = nil,
        directory: URL = signalDirectory
    ) throws {
        try FileManager.default.createDirectory(
            at: directory, withIntermediateDirectories: true
        )
        let url = signalURL(for: kind, sessionID: sessionID, directory: directory)
        let payload = encodedSignal(
            status: singleLine(status) ?? "",
            attention: false,
            project: singleLine(project),
            cwd: singleLine(cwd),
            hostBundleIdentifier: singleLine(hostBundleIdentifier)
        )
        try payload.write(to: url, atomically: true, encoding: .utf8)
        // An atomic write replaces the file, so its modification date is now —
        // which is exactly the heartbeat the watcher reads.
    }

    /// Marks an agent as waiting on the user. Called by `--agent-attention`,
    /// and by `--agent-hook` for a permission prompt or a question. The next
    /// busy or idle signal replaces it.
    nonisolated static func markNeedsAttention(
        _ kind: AgentKind,
        message: String?,
        sessionID: String? = nil,
        project: String? = nil,
        cwd: String? = nil,
        hostBundleIdentifier: String? = nil,
        directory: URL = signalDirectory
    ) throws {
        try FileManager.default.createDirectory(
            at: directory, withIntermediateDirectories: true
        )
        let url = signalURL(for: kind, sessionID: sessionID, directory: directory)
        let payload = encodedSignal(
            status: singleLine(message) ?? "Needs you",
            attention: true,
            project: singleLine(project),
            cwd: singleLine(cwd),
            hostBundleIdentifier: singleLine(hostBundleIdentifier)
        )
        try payload.write(to: url, atomically: true, encoding: .utf8)
    }

    /// Line 1 is status, line 2 is reserved exclusively for `attention` so
    /// arbitrary status text can never pose as a wait, line 3 is project,
    /// line 4 is `cwd`, and line 5 is host app bundle identifier.
    private nonisolated static func encodedSignal(
        status: String,
        attention: Bool,
        project: String?,
        cwd: String?,
        hostBundleIdentifier: String?
    ) -> String {
        var lines = [
            status,
            attention ? attentionMarker : "",
            project ?? "",
            cwd ?? "",
            hostBundleIdentifier ?? ""
        ]
        while lines.count > 1, lines.last?.isEmpty == true {
            lines.removeLast()
        }
        return lines.joined(separator: "\n")
    }

    /// Marks an agent (or one specific session of it) idle. Called by
    /// `--agent-idle` or a `Stop` hook.
    nonisolated static func markIdle(
        _ kind: AgentKind,
        sessionID: String? = nil,
        directory: URL = signalDirectory
    ) throws {
        let url = signalURL(for: kind, sessionID: sessionID, directory: directory)
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        try FileManager.default.removeItem(at: url)
    }

    private nonisolated static func singleLine(_ value: String?) -> String? {
        guard let value else { return nil }
        let line = value.split(whereSeparator: \.isNewline).first
            .map { String($0).trimmingCharacters(in: .whitespaces) } ?? ""
        return line.isEmpty ? nil : line
    }

    // MARK: Presence

    private func refreshPresence() {
        let running = Self.runningAgents()
        installed = running
        guard running != presentAgents else { return }
        presentAgents = running
        refresh()
    }

    /// Which agents have a process running, from their executable paths.
    ///
    /// Used for the Settings hint and the conservative `Open` fallback.
    /// `proc_pidpath` resolves every process this user owns — measured at 617 of
    /// 617 on a normal desktop — so this is reliable for presence, while hooks
    /// remain responsible for the richer activity state.
    nonisolated static func runningAgents() -> Set<AgentKind> {
        var found: Set<AgentKind> = []
        for pid in runningPIDs() {
            if let kind = agentKind(of: pid) {
                found.insert(kind)
                if found.count == AgentKind.known.count { break }
            }
        }
        return found
    }

    private nonisolated static func runningPIDs() -> [pid_t] {
        let count = proc_listpids(UInt32(PROC_ALL_PIDS), 0, nil, 0)
        guard count > 0 else { return [] }
        // Room to spare: processes can start between sizing the buffer and
        // filling it, and a short buffer silently truncates the list.
        let capacity = Int(count) / MemoryLayout<pid_t>.size + 64
        var pids = [pid_t](repeating: 0, count: capacity)
        let bytes = proc_listpids(
            UInt32(PROC_ALL_PIDS), 0, &pids, Int32(capacity * MemoryLayout<pid_t>.size)
        )
        guard bytes > 0 else { return [] }
        return Array(pids.prefix(Int(bytes) / MemoryLayout<pid_t>.size)).filter { $0 > 0 }
    }

    nonisolated static func agentKind(of pid: pid_t) -> AgentKind? {
        // `PROC_PIDPATHINFO_MAXSIZE` is a C macro (4 * MAXPATHLEN) and macros do
        // not survive the import into Swift, so the size is spelled out.
        var buffer = [UInt8](repeating: 0, count: 4 * Int(MAXPATHLEN))
        let length = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        guard length > 0 else { return nil }
        return agentKind(forExecutablePath: String(decoding: buffer.prefix(Int(length)), as: UTF8.self))
    }

    /// Split out from the pid lookup so the matching rules can be tested without
    /// an agent having to be running.
    nonisolated static func agentKind(forExecutablePath path: String) -> AgentKind? {
        let name = (path as NSString).lastPathComponent
        return AgentKind.known.first {
            $0.executableName == name || $0.alternateExecutableNames.contains(name)
        }
    }

    // MARK: Focus host app

    /// Brings the terminal, IDE, or desktop app running `activity` to the front.
    ///
    /// Prefers the host app captured at hook time from the process ancestry,
    /// then inspects running processes for `activity.kind`, and finally checks
    /// known desktop hosts. Needs no Automation or Accessibility permission.
    @discardableResult
    func focus(_ activity: AgentActivity) -> Bool {
        if let bundleID = activity.hostBundleIdentifier,
           activateApplication(bundleID) {
            return true
        }
        if let discovered = Self.runningHostBundleIdentifier(for: activity.kind),
           activateApplication(discovered) {
            return true
        }
        for fallback in Self.fallbackDesktopBundleIdentifiers(for: activity.kind) {
            if activateApplication(fallback) { return true }
        }
        return false
    }

    /// Friendly display name of the terminal or IDE hosting `activity`, when
    /// known (used for hover tooltips and VoiceOver hints).
    func hostAppName(for activity: AgentActivity) -> String? {
        guard let bundleID = activity.hostBundleIdentifier else { return nil }
        if let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first,
           let name = running.localizedName, !name.isEmpty {
            return name
        }
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            return url.deletingPathExtension().lastPathComponent
        }
        return nil
    }

    private static func activateRunningApplication(_ bundleIdentifier: String) -> Bool {
        guard let app = NSRunningApplication
            .runningApplications(withBundleIdentifier: bundleIdentifier)
            .first(where: { !$0.isTerminated })
        else { return false }
        return app.activate()
    }

    /// Walks the parent-PID chain starting at `pid` to find the enclosing GUI
    /// `.app` bundle (terminal, IDE, or desktop host), skipping Bondex itself.
    nonisolated static func hostAppBundleIdentifier(
        startingFrom pid: pid_t = getpid(),
        excludedBundleID: String = Bundle.main.bundleIdentifier ?? "com.bondex.notch"
    ) -> String? {
        var current = pid
        var visited = Set<pid_t>()
        for _ in 0..<16 {
            guard current > 1, visited.insert(current).inserted else { break }
            if let path = executablePath(of: current),
               let appURL = enclosingAppBundleURL(forExecutablePath: path),
               let bundleID = Bundle(url: appURL)?.bundleIdentifier,
               bundleID != excludedBundleID {
                return bundleID
            }
            guard let parent = parentPID(of: current), parent > 1 else { break }
            current = parent
        }
        return nil
    }

    /// Looks up the enclosing GUI app for any currently running process of `kind`.
    nonisolated static func runningHostBundleIdentifier(for kind: AgentKind) -> String? {
        for pid in runningPIDs() where agentKind(of: pid) == kind {
            if let bundleID = hostAppBundleIdentifier(startingFrom: pid) {
                return bundleID
            }
        }
        return nil
    }

    /// Returns the outermost `.app` bundle URL that owns `path`, ignoring nested
    /// helper `.app` bundles inside `Contents/Frameworks` (such as Electron
    /// helper processes in VS Code, Cursor, or Claude Desktop).
    nonisolated static func enclosingAppBundleURL(forExecutablePath path: String) -> URL? {
        guard !path.isEmpty else { return nil }
        let components = URL(fileURLWithPath: path).standardizedFileURL.pathComponents
        var built = ""
        for component in components {
            if component == "/" {
                built = "/"
                continue
            }
            built = built == "/" ? "/\(component)" : "\(built)/\(component)"
            if component.hasSuffix(".app") {
                return URL(fileURLWithPath: built, isDirectory: true)
            }
        }
        return nil
    }

    private nonisolated static func executablePath(of pid: pid_t) -> String? {
        var buffer = [UInt8](repeating: 0, count: 4 * Int(MAXPATHLEN))
        let length = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        guard length > 0 else { return nil }
        return String(decoding: buffer.prefix(Int(length)), as: UTF8.self)
    }

    private nonisolated static func parentPID(of pid: pid_t) -> pid_t? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.stride)
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size else { return nil }
        return pid_t(info.pbi_ppid)
    }

    private nonisolated static func fallbackDesktopBundleIdentifiers(for kind: AgentKind) -> [String] {
        switch kind.id {
        case AgentKind.claude.id:
            return ["com.anthropic.claudefordesktop"]
        case AgentKind.codex.id:
            return ["com.openai.codex", "com.openai.chat"]
        case AgentKind.antigravity.id:
            return ["com.google.antigravity"]
        case AgentKind.cursor.id:
            return ["com.todesktop.230313mzl4w4u92"]
        case AgentKind.gemini.id:
            return ["com.google.GeminiMacOS"]
        default:
            return []
        }
    }
}
