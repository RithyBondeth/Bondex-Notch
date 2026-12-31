import Darwin
import Foundation
import SQLite3

/// Where each agent keeps the files the Agents tab reads.
struct AgentUsageRoots: Equatable {
    var claude: [URL]
    var codex: [URL]
    var antigravity: [URL]
    var antigravitySummariesDB: URL?
    var antigravityConfig: URL?
    var antigravityAppStorage: URL?
    var antigravityLog: URL?
    /// Directories scanned for Antigravity language-server / CLI `.log` files
    /// (sorted oldest -> newest so the most recent sign-in tier wins).
    var antigravityLogDirectories: [URL]
    var claudeAppHistory: URL
    /// Claude Code's cached account profile, for the plan name.
    var claudeProfile: URL?

    init(
        claude: [URL],
        codex: [URL],
        antigravity: [URL] = [],
        antigravitySummariesDB: URL? = nil,
        antigravityConfig: URL? = nil,
        antigravityAppStorage: URL? = nil,
        antigravityLog: URL? = nil,
        antigravityLogDirectories: [URL] = [],
        claudeAppHistory: URL,
        claudeProfile: URL? = nil
    ) {
        self.claude = claude
        self.codex = codex
        self.antigravity = antigravity
        self.antigravitySummariesDB = antigravitySummariesDB
        self.antigravityConfig = antigravityConfig
        self.antigravityAppStorage = antigravityAppStorage
        self.antigravityLog = antigravityLog
        self.antigravityLogDirectories = antigravityLogDirectories
        self.claudeAppHistory = claudeAppHistory
        self.claudeProfile = claudeProfile
    }

    /// The default locations, honouring the same environment overrides the
    /// agents themselves do. An app launched from Finder rarely inherits them,
    /// so the standard folders are always included as well.
    static func standard(
        home: URL = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true),
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> AgentUsageRoots {
        let claudeConfigs = (environment["CLAUDE_CONFIG_DIR"] ?? "")
            .split(separator: ",")
            .map { URL(fileURLWithPath: String($0).trimmingCharacters(in: .whitespaces), isDirectory: true) }
        var claude = claudeConfigs.map { $0.appendingPathComponent("projects", isDirectory: true) }
        claude += [
            home.appendingPathComponent(".claude/projects", isDirectory: true),
            home.appendingPathComponent(".config/claude/projects", isDirectory: true)
        ]

        var codexHomes = [home.appendingPathComponent(".codex", isDirectory: true)]
        if let custom = environment["CODEX_HOME"], !custom.isEmpty {
            codexHomes.insert(URL(fileURLWithPath: custom, isDirectory: true), at: 0)
        }
        let codex = codexHomes.flatMap {
            [
                $0.appendingPathComponent("sessions", isDirectory: true),
                $0.appendingPathComponent("archived_sessions", isDirectory: true)
            ]
        }

        var antigravityDataDirs = [
            home.appendingPathComponent(".gemini/antigravity", isDirectory: true),
            home.appendingPathComponent(".gemini/antigravity-cli", isDirectory: true),
            home.appendingPathComponent(".gemini/antigravity-ide", isDirectory: true)
        ]
        if let custom = environment["ANTIGRAVITY_HOME"], !custom.isEmpty {
            antigravityDataDirs.insert(URL(fileURLWithPath: custom, isDirectory: true), at: 0)
        }
        let antigravity = antigravityDataDirs.map { $0.appendingPathComponent("brain", isDirectory: true) }
        let summariesDB = antigravityDataDirs.first?
            .appendingPathComponent("conversation_summaries.db")
        let antigravityConfigDir = environment["ANTIGRAVITY_CONFIG_DIR"]
            .flatMap { $0.isEmpty ? nil : $0 }
            .map { URL(fileURLWithPath: $0, isDirectory: true) }
            ?? home.appendingPathComponent(".gemini/config", isDirectory: true)
        let antigravityConfig = antigravityConfigDir.appendingPathComponent("config.json")
        let antigravityAppStorage = home
            .appendingPathComponent("Library/Application Support/Antigravity/app_storage.json")
        let antigravityLog = home
            .appendingPathComponent("Library/Logs/Antigravity/language_server.log")
        var antigravityLogDirs = [
            home.appendingPathComponent("Library/Logs/Antigravity", isDirectory: true)
        ] + antigravityDataDirs.map { $0.appendingPathComponent("log", isDirectory: true) }
        antigravityLogDirs = unique(antigravityLogDirs)

        return AgentUsageRoots(
            claude: unique(claude),
            codex: unique(codex),
            antigravity: unique(antigravity),
            antigravitySummariesDB: summariesDB,
            antigravityConfig: antigravityConfig,
            antigravityAppStorage: antigravityAppStorage,
            antigravityLog: antigravityLog,
            antigravityLogDirectories: antigravityLogDirs,
            claudeAppHistory: ClaudeAppLimitsReader.historyURL(home: home),
            claudeProfile: claudeConfigs.first.map { $0.appendingPathComponent(".claude.json") }
                ?? home.appendingPathComponent(".claude.json")
        )
    }

    /// All candidate Antigravity `.log` files on disk, ordered oldest to newest
    /// by modification date so the newest sign-in tier wins.
    func antigravityLogFiles(fileManager: FileManager = .default) -> [(url: URL, modified: Date)] {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .contentModificationDateKey]
        var seen = Set<String>()
        var files: [(url: URL, modified: Date)] = []

        func appendIfPresent(_ url: URL) {
            let resolved = url.resolvingSymlinksInPath()
            guard seen.insert(resolved.path).inserted,
                  let values = try? resolved.resourceValues(forKeys: keys),
                  values.isRegularFile == true
            else { return }
            files.append((resolved, values.contentModificationDate ?? .distantPast))
        }

        for dir in antigravityLogDirectories {
            let resolved = dir.resolvingSymlinksInPath()
            guard let items = try? fileManager.contentsOfDirectory(
                at: resolved,
                includingPropertiesForKeys: Array(keys),
                options: [.skipsHiddenFiles]
            ) else { continue }
            for item in items where item.pathExtension.lowercased() == "log" {
                appendIfPresent(item)
            }
        }
        if let antigravityLog {
            appendIfPresent(antigravityLog)
        }
        return files.sorted {
            if $0.modified != $1.modified { return $0.modified < $1.modified }
            return $0.url.path < $1.url.path
        }
    }

    private static func unique(_ urls: [URL]) -> [URL] {
        var seen = Set<String>()
        return urls.filter { seen.insert($0.resolvingSymlinksInPath().path).inserted }
    }
}

// MARK: - Ledger

/// Everything read so far, and where each file was left off.
///
/// Confined to the scanner's serial queue. Usage is kept as 15-minute slots
/// rather than per request, each split by agent, project and model: thirty days
/// of heavy use is a few thousand entries, and quarter hours line up with every
/// local midnight on Earth, including the half- and three-quarter-hour time
/// zones, so a day's total is never smeared across two days.
final class AgentUsageLedger {

    static let slotLength: TimeInterval = 15 * 60
    /// Long enough for the 30-day view, plus a day of slack for time zones.
    static let horizon: TimeInterval = 31 * 86_400
    /// How many sessions the snapshot carries for the activity card.
    static let sessionLimit = 8

    /// What one slot's usage is split by.
    struct Key: Hashable {
        let provider: UsageProvider
        /// Empty when the log did not name one.
        let project: String
        let model: String
    }

    fileprivate struct Cursor: Codable {
        var offset: UInt64 = 0
        var codex = CodexFileState()
    }

    private(set) var slots: [Int: [Key: UsageTally]] = [:]
    private(set) var hasLogs: Set<UsageProvider> = []
    private(set) var codexLimits: ProviderLimits?
    private(set) var codexPlan: String?
    private(set) var antigravityPlan: String?

    private var sessions: [String: AgentSession] = [:]
    private var cursors: [String: Cursor] = [:]
    /// Claude request keys already counted, with the slot they landed in so the
    /// set can be trimmed along with the usage it guards.
    private var seenClaude: [String: Int] = [:]
    /// Antigravity step keys already counted (`<conversationID>:<step_index>`).
    private var seenAntigravity: [String: Int] = [:]
    /// Cached conversation ID -> project name map from Antigravity's summaries DB.
    private var antigravityProjects: [String: String] = [:]
    private var antigravityDBModified: Date?

    /// Something was read or dropped since the last archive, so an idle minute
    /// writes nothing to disk.
    private(set) var hasUnsavedChanges = false

    init() {}

    static func slot(for date: Date) -> Int {
        Int((date.timeIntervalSince1970 / slotLength).rounded(.down))
    }

    // MARK: Scanning

    func scan(_ roots: AgentUsageRoots, now: Date, fileManager: FileManager = .default) {
        let cutoff = now.addingTimeInterval(-Self.horizon)
        var present = Set<String>()

        for (provider, directories) in [(UsageProvider.claude, roots.claude), (.codex, roots.codex)] {
            for file in Self.logFiles(in: directories, modifiedAfter: cutoff, fileManager: fileManager) {
                hasLogs.insert(provider)
                present.insert(file.path)
                read(file, provider: provider, now: now)
            }
        }

        let antigravityFiles = Self.antigravityTranscriptFiles(
            in: roots.antigravity,
            modifiedAfter: cutoff,
            fileManager: fileManager
        )
        if !antigravityFiles.isEmpty {
            refreshAntigravityProjects(from: roots.antigravitySummariesDB)
            for file in antigravityFiles {
                hasLogs.insert(.antigravity)
                present.insert(file.path)
                read(file, provider: .antigravity, now: now)
            }
        }

        // A file that rotated out of the horizon, or was deleted, keeps
        // nothing worth remembering about where it was read up to.
        cursors = cursors.filter { present.contains($0.key) }
        prune(before: cutoff)
    }

    /// Feeds one file's new lines in, from where the last scan stopped.
    ///
    /// Only complete lines are consumed: an agent may be halfway through
    /// writing the last one, and it is read whole on the next pass instead.
    private func read(_ file: URL, provider: UsageProvider, now: Date) {
        let path = file.path
        var cursor = cursors[path] ?? Cursor()
        let size = (try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize).map { UInt64($0) } ?? 0
        if size < cursor.offset {
            // Rewritten or truncated: start over rather than read from the
            // middle of a line.
            cursor = Cursor()
        }
        if cursor.offset != cursors[path]?.offset { hasUnsavedChanges = true }
        guard size > cursor.offset, let handle = try? FileHandle(forReadingFrom: file) else {
            cursors[path] = cursor
            return
        }
        defer { try? handle.close() }

        let antigravityConversationID = provider == .antigravity
            ? AntigravityLogParser.conversationID(forTranscript: file)
            : nil
        let antigravityProject = antigravityConversationID.flatMap { antigravityProjects[$0] }

        do {
            try handle.seek(toOffset: cursor.offset)
            var carry = Data()
            var consumed = cursor.offset
            let markers: [[UInt8]]
            switch provider {
            case .claude: markers = [ClaudeLogParser.marker]
            case .codex: markers = CodexLogParser.markers
            case .antigravity: markers = [AntigravityLogParser.marker]
            }

            while let chunk = try handle.read(upToCount: 4 << 20), !chunk.isEmpty {
                carry.append(chunk)
                let used = Self.forEachLine(in: carry, containingAny: markers) { line in
                    ingest(
                        line,
                        provider: provider,
                        file: path,
                        antigravityConversationID: antigravityConversationID,
                        antigravityProject: antigravityProject,
                        cursor: &cursor,
                        now: now
                    )
                }
                consumed += UInt64(used)
                carry.removeSubrange(0..<used)
            }
            if consumed != cursor.offset { hasUnsavedChanges = true }
            cursor.offset = consumed
        } catch {
            Log.agent.error("Could not read agent log: \(error.localizedDescription)")
        }
        cursors[path] = cursor
    }

    private func ingest(
        _ line: Data,
        provider: UsageProvider,
        file: String,
        antigravityConversationID: String?,
        antigravityProject: String?,
        cursor: inout Cursor,
        now: Date
    ) {
        switch provider {
        case .claude:
            guard let record = ClaudeLogParser.record(from: line) else { return }
            if let key = record.key {
                guard seenClaude[key] == nil else { return }
                seenClaude[key] = Self.slot(for: record.date)
            }
            // Subagents log to their own files under the parent's session ID,
            // so keying on it keeps one session one row.
            let session = "claude:" + (record.session ?? file)
            // A session belongs to the folder it was started in. Claude Code
            // logs the *current* directory on every line, which follows each
            // `cd` into a subfolder and would split one project into several.
            let project = sessions[session]?.project ?? record.project
            add(
                record.tally,
                key: Key(provider: .claude, project: project ?? "", model: record.model),
                session: session,
                at: record.date,
                now: now
            )

        case .codex:
            for event in CodexLogParser.events(from: line, state: &cursor.codex, now: now) {
                switch event {
                case let .usage(date, model, project, tokens):
                    var tally = UsageTally(tokens: tokens)
                    if let model, let cost = AgentPricing.cost(model: model, tokens: tokens) {
                        tally.cost = cost
                    } else {
                        tally.unpricedTokens = tokens.total
                    }
                    add(
                        tally,
                        key: Key(provider: .codex, project: project ?? "", model: model ?? ""),
                        session: "codex:" + file,
                        at: date,
                        now: now
                    )
                case let .limits(limits, plan):
                    // Files are read in no particular order, and a resumed
                    // session appends to an old one, so the newest reading wins
                    // by its own date rather than by arrival.
                    if limits.observedAt >= (codexLimits?.observedAt ?? .distantPast) {
                        hasUnsavedChanges = true
                        codexLimits = limits
                        if let plan { codexPlan = plan }
                    }
                }
            }

        case .antigravity:
            let cid = antigravityConversationID ?? file
            guard let record = AntigravityLogParser.record(from: line, conversationID: cid) else {
                return
            }
            if let key = record.key {
                guard seenAntigravity[key] == nil else { return }
                seenAntigravity[key] = Self.slot(for: record.date)
            }
            let session = "antigravity:" + record.session
            let project = sessions[session]?.project ?? antigravityProject
            add(
                record.tally,
                key: Key(provider: .antigravity, project: project ?? "", model: record.model),
                session: session,
                at: record.date,
                now: now
            )
        }
    }

    private func refreshAntigravityProjects(from dbURL: URL?) {
        guard let dbURL, FileManager.default.fileExists(atPath: dbURL.path) else { return }
        let walURL = URL(fileURLWithPath: dbURL.path + "-wal")
        let dbMod = try? dbURL.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        let walMod = try? walURL.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        let latestMod = [dbMod, walMod].compactMap { $0 }.max()
        if let latestMod, latestMod == antigravityDBModified { return }
        antigravityDBModified = latestMod

        var db: OpaquePointer?
        guard sqlite3_open_v2(dbURL.path, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX, nil) == SQLITE_OK,
              let db else {
            if let db { sqlite3_close(db) }
            return
        }
        defer { sqlite3_close(db) }

        let sql = "SELECT conversation_id, workspace_uris FROM conversation_summaries WHERE workspace_uris IS NOT NULL AND workspace_uris != ''"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return }
        defer { sqlite3_finalize(stmt) }

        var projects: [String: String] = [:]
        while sqlite3_step(stmt) == SQLITE_ROW {
            guard let idPtr = sqlite3_column_text(stmt, 0),
                  let uriPtr = sqlite3_column_text(stmt, 1)
            else { continue }
            let id = String(cString: idPtr)
            let uris = String(cString: uriPtr)
            if let project = AntigravityLogParser.projectName(fromWorkspaceURIs: uris) {
                projects[id] = project
            }
        }
        antigravityProjects = projects
    }

    private func add(_ tally: UsageTally, key: Key, session: String, at date: Date, now: Date) {
        // Clock skew happens; the far future does not.
        guard date > now.addingTimeInterval(-Self.horizon), date < now.addingTimeInterval(86_400) else { return }
        hasUnsavedChanges = true
        slots[Self.slot(for: date), default: [:]][key, default: UsageTally()] += tally

        var entry = sessions[session] ?? AgentSession(id: session, provider: key.provider, lastActivity: date)
        // The project is fixed by the session's first line; the model is the
        // newest one, since a session can switch models partway. Lines arrive
        // in order within a file but files in no order, so only a newer
        // request may change it.
        if entry.project == nil, !key.project.isEmpty { entry.project = key.project }
        if date >= entry.lastActivity {
            entry.lastActivity = date
            if !key.model.isEmpty { entry.model = key.model }
        } else if entry.model == nil, !key.model.isEmpty {
            entry.model = key.model
        }
        sessions[session] = entry
    }

    private func prune(before cutoff: Date) {
        let oldest = Self.slot(for: cutoff)
        let before = (slots.count, sessions.count, seenClaude.count, seenAntigravity.count)
        slots = slots.filter { $0.key >= oldest }
        sessions = sessions.filter { $0.value.lastActivity >= cutoff }
        // Keys are kept a day longer than usage, so a resumed session copying
        // a just-expired request forward cannot count it again.
        let keyCutoff = oldest - Int(86_400 / Self.slotLength)
        seenClaude = seenClaude.filter { $0.value >= keyCutoff }
        seenAntigravity = seenAntigravity.filter { $0.value >= keyCutoff }
        if before != (slots.count, sessions.count, seenClaude.count, seenAntigravity.count) {
            hasUnsavedChanges = true
        }
    }

    // MARK: Archive

    /// Everything a later launch needs to carry on where this one stopped.
    ///
    /// Without it every launch re-read a month of logs from the start —
    /// measured at about five seconds of CPU on a heavy user's Mac — to arrive
    /// at numbers it had already worked out. With it, a launch reads only what
    /// the agents appended while the app was closed.
    ///
    /// Tied to the app's version and the log folders: a new build may parse or
    /// price differently, and figures read from other folders are not these
    /// folders' figures, so either one starts the scan afresh.
    struct Archive: Codable {
        static let currentFormat = 5

        struct Slot: Codable {
            var slot: Int
            var provider: UsageProvider
            var project: String
            var model: String
            var tally: UsageTally
        }

        var format = Archive.currentFormat
        var appVersion: String
        var roots: [String]
        var slots: [Slot]
        var hasLogs: [UsageProvider]
        var codexLimits: ProviderLimits?
        var codexPlan: String?
        var antigravityPlan: String?
        var sessions: [AgentSession]
        fileprivate var cursors: [String: Cursor]
        var seenClaude: [String: Int]
        var seenAntigravity: [String: Int]
    }

    static func rootsIdentity(_ roots: AgentUsageRoots) -> [String] {
        (roots.claude + roots.codex + roots.antigravity).map(\.standardizedFileURL.path).sorted()
    }

    func archive(appVersion: String, roots: AgentUsageRoots) -> Archive {
        Archive(
            appVersion: appVersion,
            roots: Self.rootsIdentity(roots),
            slots: slots.flatMap { slot, tallies in
                tallies.map { key, tally in
                    Archive.Slot(
                        slot: slot,
                        provider: key.provider,
                        project: key.project,
                        model: key.model,
                        tally: tally
                    )
                }
            },
            hasLogs: Array(hasLogs),
            codexLimits: codexLimits,
            codexPlan: codexPlan,
            antigravityPlan: antigravityPlan,
            sessions: Array(sessions.values),
            cursors: cursors,
            seenClaude: seenClaude,
            seenAntigravity: seenAntigravity
        )
    }

    /// A ledger restored from `archive`, or nil when the archive belongs to
    /// another build, another set of log folders, or another format.
    convenience init?(archive: Archive, appVersion: String, roots: AgentUsageRoots, now: Date) {
        guard archive.format == Archive.currentFormat,
              archive.appVersion == appVersion,
              archive.roots == Self.rootsIdentity(roots) else { return nil }
        self.init()
        for entry in archive.slots {
            let key = Key(provider: entry.provider, project: entry.project, model: entry.model)
            slots[entry.slot, default: [:]][key] = entry.tally
        }
        hasLogs = Set(archive.hasLogs)
        codexLimits = archive.codexLimits
        codexPlan = archive.codexPlan
        antigravityPlan = archive.antigravityPlan
        sessions = Dictionary(uniqueKeysWithValues: archive.sessions.map { ($0.id, $0) })
        cursors = archive.cursors
        seenClaude = archive.seenClaude
        seenAntigravity = archive.seenAntigravity
        prune(before: now.addingTimeInterval(-Self.horizon))
        hasUnsavedChanges = false
    }

    func setAntigravityPlan(_ plan: String?) {
        guard let plan, !plan.isEmpty, antigravityPlan != plan else { return }
        antigravityPlan = plan
        hasUnsavedChanges = true
    }

    func markSaved() { hasUnsavedChanges = false }

    /// Calls `body` for each complete line that contains one of `markers`, and
    /// returns how many bytes of complete lines there were.
    ///
    /// The marker test runs on raw bytes with `memmem`, before any JSON is
    /// decoded or any line is copied, which is what keeps a first scan of a
    /// month of logs affordable: the lines that carry usage are a small share
    /// of the bytes.
    static func forEachLine(in data: Data, containingAny markers: [[UInt8]], _ body: (Data) -> Void) -> Int {
        data.withUnsafeBytes { (buffer: UnsafeRawBufferPointer) -> Int in
            guard let base = buffer.baseAddress else { return 0 }
            var start = 0
            while start < buffer.count,
                  let newline = memchr(base + start, 0x0A, buffer.count - start) {
                let end = base.distance(to: newline)
                let length = end - start
                if length > 0, markers.contains(where: { marker in
                    marker.withUnsafeBytes { memmem(base + start, length, $0.baseAddress, $0.count) != nil }
                }) {
                    body(Data(bytes: base + start, count: length))
                }
                start = end + 1
            }
            return start
        }
    }

    static func logFiles(in directories: [URL], modifiedAfter cutoff: Date, fileManager: FileManager) -> [URL] {
        let keys: [URLResourceKey] = [.isRegularFileKey, .contentModificationDateKey]
        var files: [URL] = []
        for directory in directories {
            guard let enumerator = fileManager.enumerator(
                at: directory.resolvingSymlinksInPath(),
                includingPropertiesForKeys: keys,
                options: [.skipsHiddenFiles, .skipsPackageDescendants]
            ) else { continue }
            for case let url as URL in enumerator where url.pathExtension == "jsonl" {
                guard let values = try? url.resourceValues(forKeys: Set(keys)),
                      values.isRegularFile == true,
                      (values.contentModificationDate ?? .distantPast) >= cutoff
                else { continue }
                files.append(url)
            }
        }
        return files
    }

    /// Finds Antigravity conversation transcripts
    /// (`<brain>/<conversation-id>/.system_generated/logs/transcript.jsonl`).
    static func antigravityTranscriptFiles(
        in directories: [URL],
        modifiedAfter cutoff: Date,
        fileManager: FileManager
    ) -> [URL] {
        let keys: [URLResourceKey] = [.isRegularFileKey, .contentModificationDateKey]
        var files: [URL] = []
        for directory in directories {
            let resolved = directory.resolvingSymlinksInPath()
            guard let conversations = try? fileManager.contentsOfDirectory(
                at: resolved,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles]
            ) else { continue }
            for conversation in conversations {
                let transcript = conversation
                    .appendingPathComponent(".system_generated/logs/transcript.jsonl")
                guard let values = try? transcript.resourceValues(forKeys: Set(keys)),
                      values.isRegularFile == true,
                      (values.contentModificationDate ?? .distantPast) >= cutoff
                else { continue }
                files.append(transcript)
            }
        }
        return files
    }

    // MARK: Summaries

    func snapshot(
        now: Date,
        claudeLimits: ProviderLimits?,
        claudePlan: String? = nil,
        antigravityBadge: String? = nil,
        calendar: Calendar = .current
    ) -> AgentUsageSnapshot {
        let recent = sessions.values.sorted { $0.lastActivity > $1.lastActivity }
        var snapshot = AgentUsageSnapshot(
            sessions: Array(recent.prefix(Self.sessionLimit)),
            scannedAt: now
        )
        for range in UsageRange.allCases {
            snapshot.summaries[range] = summary(range, now: now, calendar: calendar)
        }
        let todayStart = calendar.startOfDay(for: now)
        let weekStart = calendar.date(byAdding: .day, value: -(UsageRange.week.barCount - 1), to: todayStart)
            ?? todayStart.addingTimeInterval(-6 * 86_400)
        for provider in UsageProvider.allCases {
            let newest = recent.first { $0.provider == provider }
            let limits: ProviderLimits?
            let plan: String?
            switch provider {
            case .claude:
                limits = claudeLimits
                plan = claudePlan
            case .codex:
                limits = codexLimits?.active(at: now)
                plan = codexPlan
            case .antigravity:
                limits = nil
                plan = antigravityBadge
            }
            let activity = localActivity(
                for: provider,
                today: snapshot.summaries[.today]?.byProvider[provider] ?? UsageTally(),
                week: snapshot.summaries[.week]?.byProvider[provider] ?? UsageTally(),
                month: snapshot.summaries[.month]?.byProvider[provider] ?? UsageTally(),
                weekStart: weekStart,
                now: now
            )
            snapshot.providers[provider] = ProviderStatus(
                limits: limits,
                activity: activity,
                plan: plan,
                model: newest?.model,
                lastActivity: newest?.lastActivity,
                hasLogs: hasLogs.contains(provider)
            )
        }
        return snapshot
    }

    private func localActivity(
        for provider: UsageProvider,
        today: UsageTally,
        week: UsageTally,
        month: UsageTally,
        weekStart: Date,
        now: Date
    ) -> ProviderActivity? {
        guard hasLogs.contains(provider) || month.tokens.total > 0 else { return nil }
        let fiveHourSlots = 20 // 5 hours ÷ 15-minute slots
        let nowSlot = Self.slot(for: now)
        let fiveHourStartSlot = nowSlot - (fiveHourSlots - 1)
        let monthStartSlot = nowSlot - 30 * 96

        var bySlot: [(slot: Int, tokens: Int)] = []
        var fiveHourTokens = 0
        var earliestActiveFiveHourSlot: Int?

        for (slot, entries) in slots where slot >= monthStartSlot && slot <= nowSlot {
            var total = 0
            for (key, tally) in entries where key.provider == provider {
                total += tally.tokens.total
            }
            guard total > 0 else { continue }
            bySlot.append((slot, total))
            if slot >= fiveHourStartSlot {
                fiveHourTokens += total
                if let current = earliestActiveFiveHourSlot {
                    if slot < current { earliestActiveFiveHourSlot = slot }
                } else {
                    earliestActiveFiveHourSlot = slot
                }
            }
        }
        bySlot.sort { $0.slot < $1.slot }

        var peakFiveHour = 0
        var running = 0
        var left = 0
        for right in bySlot.indices {
            running += bySlot[right].tokens
            while bySlot[right].slot - bySlot[left].slot >= fiveHourSlots {
                running -= bySlot[left].tokens
                left += 1
            }
            if running > peakFiveHour { peakFiveHour = running }
        }

        let resetsAt: Date? = earliestActiveFiveHourSlot.flatMap { slot in
            let end = Date(timeIntervalSince1970: Double(slot) * Self.slotLength + 5 * 3_600)
            return end > now ? end : nil
        }

        let sessionsWeek = sessions.values.reduce(into: 0) { count, session in
            if session.provider == provider, session.lastActivity >= weekStart {
                count += 1
            }
        }

        let cacheSource: TokenTally
        if today.tokens.prompt > 0 {
            cacheSource = today.tokens
        } else if week.tokens.prompt > 0 {
            cacheSource = week.tokens
        } else {
            cacheSource = month.tokens
        }
        let cacheShare = cacheSource.prompt > 0
            ? Double(cacheSource.cacheRead) / Double(cacheSource.prompt)
            : nil

        return ProviderActivity(
            fiveHourTokens: fiveHourTokens,
            peakFiveHourTokens: peakFiveHour,
            fiveHourResetsAt: resetsAt,
            weekTokens: week.tokens.total,
            monthTokens: month.tokens.total,
            sessionsWeek: sessionsWeek,
            cacheShare: cacheShare
        )
    }

    private func summary(_ range: UsageRange, now: Date, calendar: Calendar) -> UsageRangeSummary {
        let today = calendar.startOfDay(for: now)
        var bounds: [Date] = []
        if range.barsAreHourly {
            // Iterated by the calendar rather than in 3,600 s steps, so a day
            // that gains or loses an hour to daylight saving still ends at its
            // own midnight.
            let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) ?? today.addingTimeInterval(86_400)
            var hour = today
            while hour < tomorrow {
                bounds.append(hour)
                hour = calendar.date(byAdding: .hour, value: 1, to: hour) ?? tomorrow
            }
            bounds.append(tomorrow)
        } else {
            for offset in stride(from: -(range.barCount - 1), through: 1, by: 1) {
                bounds.append(calendar.date(byAdding: .day, value: offset, to: today) ?? today)
            }
        }

        var summary = UsageRangeSummary(range: range)
        var projects: [String: [UsageProvider: UsageTally]] = [:]
        var models: [String: [UsageProvider: UsageTally]] = [:]

        for index in 0..<(bounds.count - 1) {
            var bar = UsageTrendBar(start: bounds[index])
            for slot in Self.slot(for: bounds[index])..<Self.slot(for: bounds[index + 1]) {
                guard let entries = slots[slot] else { continue }
                for (key, tally) in entries {
                    bar.tokens[key.provider, default: 0] += tally.tokens.total
                    bar.cost[key.provider, default: 0] += tally.cost
                    summary.byProvider[key.provider, default: UsageTally()] += tally
                    let project = key.project.isEmpty ? "Other" : key.project
                    projects[project, default: [:]][key.provider, default: UsageTally()] += tally
                    let model = key.model.isEmpty ? "Unknown model" : AgentModelName.display(key.model)
                    models[model, default: [:]][key.provider, default: UsageTally()] += tally
                }
            }
            summary.trend.append(bar)
        }
        summary.byProject = Self.ranked(projects)
        summary.byModel = Self.ranked(models)
        return summary
    }

    /// Highest spend first; tokens break ties, which matters when nothing in
    /// the range could be priced.
    private static func ranked(_ groups: [String: [UsageProvider: UsageTally]]) -> [UsageBreakdownItem] {
        groups.map { name, byProvider in
            let lead = byProvider.max { $0.value.tokens.total < $1.value.tokens.total }?.key ?? .claude
            return UsageBreakdownItem(
                name: name,
                provider: lead,
                tally: byProvider.values.reduce(UsageTally(), +)
            )
        }
        .sorted {
            ($0.tally.cost, $0.tally.tokens.total, $1.name) > ($1.tally.cost, $1.tally.tokens.total, $0.name)
        }
    }
}

// MARK: - Scanner

/// Runs the ledger on a background queue, one scan at a time.
final class AgentUsageScanner: @unchecked Sendable {

    private let queue = DispatchQueue(label: "com.bondex.notch.agent-usage", qos: .utility)
    private var ledger = AgentUsageLedger()
    private let roots: AgentUsageRoots
    /// Where the ledger is kept between launches; nil to keep it in memory only.
    private let cacheURL: URL?
    private var hasRestored = false
    private var lastSavedAt: Date?

    /// How often a changing ledger is written back. Usage moves every minute
    /// while an agent works; the cache only has to be close enough that the
    /// next launch reads a few minutes of logs rather than a month.
    static let saveInterval: TimeInterval = 5 * 60

    static var standardCacheURL: URL? {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent(Bundle.main.bundleIdentifier ?? "com.bondex.notch", isDirectory: true)
            .appendingPathComponent("agent-usage.plist")
    }

    private static var appVersion: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "0"
        let build = info?["CFBundleVersion"] as? String ?? "0"
        return "\(short) (\(build))"
    }
    /// `~/.claude.json` can run to megabytes of project history, so it is
    /// only reread when it changes.
    private var profileModified: Date?
    private var claudePlan: String?
    private var antigravityMetaSignature: String?
    private var antigravityBadge: String?
    private var persistedAntigravityPlan: String?

    init(
        roots: AgentUsageRoots,
        cacheURL: URL? = nil,
        persistedAntigravityPlan: String? = nil
    ) {
        self.roots = roots
        self.cacheURL = cacheURL
        self.persistedAntigravityPlan = persistedAntigravityPlan
    }

    func setPersistedAntigravityPlan(_ plan: String?) {
        queue.async { [self] in
            if persistedAntigravityPlan != plan {
                persistedAntigravityPlan = plan
                antigravityMetaSignature = nil
            }
        }
    }

    func scan(
        now: Date = Date(),
        completion: @escaping @Sendable (AgentUsageSnapshot, String?) -> Void
    ) {
        queue.async { [self] in
            restoreIfNeeded(now: now)
            ledger.scan(roots, now: now)
            let claudeLimits = (try? Data(contentsOf: roots.claudeAppHistory))
                .flatMap(ClaudeAppLimitsReader.samples(from:))
                .flatMap { ClaudeAppLimitsReader.limits(from: $0, now: now) }
            refreshClaudePlan()
            refreshAntigravityBadge()
            saveIfDue(now: now)
            completion(
                ledger.snapshot(
                    now: now,
                    claudeLimits: claudeLimits,
                    claudePlan: claudePlan,
                    antigravityBadge: antigravityBadge
                ),
                ledger.antigravityPlan
            )
        }
    }

    private func refreshClaudePlan() {
        guard let url = roots.claudeProfile else { return }
        let modified = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        guard modified != profileModified else { return }
        profileModified = modified
        claudePlan = (try? Data(contentsOf: url, options: .mappedIfSafe)).flatMap(ClaudePlanReader.plan(from:))
    }

    private func refreshAntigravityBadge() {
        let storageMod = roots.antigravityAppStorage.flatMap {
            try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        }
        let logFiles = roots.antigravityLogFiles()
        let logsSig = logFiles.map { "\($0.url.path)@\($0.modified.timeIntervalSince1970)" }.joined(separator: "|")
        let signature = [
            persistedAntigravityPlan ?? "",
            ledger.antigravityPlan ?? "",
            storageMod.map { String($0.timeIntervalSince1970) } ?? "",
            logsSig
        ].joined(separator: "#")
        guard signature != antigravityMetaSignature else { return }
        antigravityMetaSignature = signature

        let storageData = roots.antigravityAppStorage.flatMap { try? Data(contentsOf: $0, options: .mappedIfSafe) }
        let logDatas = logFiles.compactMap { try? Data(contentsOf: $0.url, options: .mappedIfSafe) }
        if let detected = AntigravityConfigReader.planFromLogs(logDatas) {
            ledger.setAntigravityPlan(detected)
        }
        let cachedPlan = ledger.antigravityPlan ?? persistedAntigravityPlan
        antigravityBadge = AntigravityConfigReader.badge(
            appStorageData: storageData,
            logDatas: logDatas,
            cachedPlan: cachedPlan
        )
    }

    /// Drops everything read, so a stopped feature holds no usage in memory —
    /// or on disk, when the feature itself was switched off.
    func reset(deletingCache: Bool = true) {
        queue.async { [self] in
            ledger = AgentUsageLedger()
            profileModified = nil
            claudePlan = nil
            antigravityMetaSignature = nil
            antigravityBadge = nil
            hasRestored = false
            lastSavedAt = nil
            if deletingCache, let cacheURL { try? FileManager.default.removeItem(at: cacheURL) }
        }
    }

    /// Writes any unsaved progress now. Called on the way out, so the next
    /// launch starts from the last scan rather than the last periodic save.
    func flush() {
        queue.sync { saveIfDue(now: Date(), force: true) }
    }

    private func restoreIfNeeded(now: Date) {
        guard !hasRestored else { return }
        hasRestored = true
        guard let cacheURL,
              let data = try? Data(contentsOf: cacheURL),
              let archive = try? PropertyListDecoder().decode(AgentUsageLedger.Archive.self, from: data),
              let restored = AgentUsageLedger(
                  archive: archive, appVersion: Self.appVersion, roots: roots, now: now
              )
        else { return }
        ledger = restored
        lastSavedAt = now
    }

    private func saveIfDue(now: Date, force: Bool = false) {
        guard let cacheURL, ledger.hasUnsavedChanges else { return }
        if !force, let lastSavedAt, now.timeIntervalSince(lastSavedAt) < Self.saveInterval { return }
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        guard let data = try? encoder.encode(
            ledger.archive(appVersion: Self.appVersion, roots: roots)
        ) else { return }
        do {
            try FileManager.default.createDirectory(
                at: cacheURL.deletingLastPathComponent(), withIntermediateDirectories: true
            )
            try data.write(to: cacheURL, options: .atomic)
            ledger.markSaved()
            lastSavedAt = now
        } catch {
            Log.agent.error("Could not save the agent usage cache: \(error.localizedDescription)")
        }
    }

    /// Runs one scan synchronously, for the `--agent-usage-report` check.
    func scanNow(now: Date = Date()) -> AgentUsageSnapshot {
        let result = UnsafeMutableTransferBox<AgentUsageSnapshot?>(nil)
        let done = DispatchSemaphore(value: 0)
        scan(now: now) { snapshot, _ in
            result.value = snapshot
            done.signal()
        }
        done.wait()
        return result.value ?? .empty
    }
}

private final class UnsafeMutableTransferBox<Value>: @unchecked Sendable {
    var value: Value
    init(_ value: Value) { self.value = value }
}

// MARK: - Service

/// Reports how much Claude Code and Codex have been used on this Mac: plan
/// allowances, API-equivalent spend, recent sessions and a trend.
///
/// Everything comes from files the agents already write locally. Bondex signs
/// in to nothing, reads no credentials, and sends nothing anywhere — the
/// numbers are only as fresh as those files, which is why each card says when
/// its reading was taken once it is no longer current.
///
/// Logs are read incrementally: the first scan covers the last 31 days, and
/// every later one reads only the bytes appended since. A scan runs every
/// minute while the tab is enabled, on a utility-priority queue.
@MainActor
final class AgentUsageService: ObservableObject {

    @Published private(set) var snapshot: AgentUsageSnapshot = .empty
    @Published private(set) var isScanning = false

    /// Called whenever a scan detects a real Antigravity plan tier from local
    /// logs so `AppEnvironment` can persist it across cache clears.
    var onDetectedAntigravityPlan: ((String) -> Void)?

    static let interval: TimeInterval = 60

    private let scanner: AgentUsageScanner
    private var timer: Timer?
    private var isRunning = false
    private var isPreview = false
    /// Bumped on stop, so a scan that finishes afterwards cannot publish.
    private var generation = 0
    private var persistedAntigravityPlan: String?

    init(
        roots: AgentUsageRoots = .standard(),
        cacheURL: URL? = AgentUsageScanner.standardCacheURL,
        persistedAntigravityPlan: String? = nil
    ) {
        self.persistedAntigravityPlan = persistedAntigravityPlan
        scanner = AgentUsageScanner(
            roots: roots,
            cacheURL: cacheURL,
            persistedAntigravityPlan: persistedAntigravityPlan
        )
    }

    func setPersistedAntigravityPlan(_ plan: String?) {
        guard persistedAntigravityPlan != plan else { return }
        persistedAntigravityPlan = plan
        scanner.setPersistedAntigravityPlan(plan)
    }

    func start() {
        guard !isRunning, !isPreview else { return }
        isRunning = true
        refresh()
        let timer = Timer(timeInterval: Self.interval, repeats: true) { [weak self] _ in
            onMainActor { self?.refresh() }
        }
        timer.tolerance = 10
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    /// The Agents tab was switched off: forget everything, including the cache.
    func stop() {
        guard isRunning else { return }
        halt()
        scanner.reset(deletingCache: true)
        snapshot = .empty
    }

    /// The app is quitting: stop scanning and keep what was read for next time.
    func suspend() {
        guard isRunning else { return }
        halt()
        scanner.flush()
    }

    private func halt() {
        isRunning = false
        generation += 1
        timer?.invalidate()
        timer = nil
        isScanning = false
    }

    /// Scans now, unless a scan is already running.
    func refresh() {
        guard isRunning, !isScanning else { return }
        isScanning = true
        let generation = generation
        scanner.scan { [weak self] snapshot, detectedAntigravityPlan in
            onMainActor {
                guard let self, self.generation == generation else { return }
                self.isScanning = false
                if let detectedAntigravityPlan, !detectedAntigravityPlan.isEmpty,
                   detectedAntigravityPlan != self.persistedAntigravityPlan {
                    self.persistedAntigravityPlan = detectedAntigravityPlan
                    self.onDetectedAntigravityPlan?(detectedAntigravityPlan)
                }
                if snapshot != self.snapshot { self.snapshot = snapshot }
            }
        }
    }

    /// Called when the tab is opened, so it never shows a minute-old figure
    /// to someone who just finished a turn and came to look.
    func refresh(ifOlderThan age: TimeInterval) {
        guard let scannedAt = snapshot.scannedAt else { return refresh() }
        if Date().timeIntervalSince(scannedAt) >= age { refresh() }
    }

    /// Publishes a fixed snapshot without reading anything, for the offscreen
    /// preview tool.
    func seedForPreview(_ snapshot: AgentUsageSnapshot) {
        stop()
        isPreview = true
        self.snapshot = snapshot
    }
}
