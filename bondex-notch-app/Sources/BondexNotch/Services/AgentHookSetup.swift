import Foundation

/// Writes Bondex's hook into an agent's own settings, and checks that it is
/// still there and complete.
///
/// Setting hooks up by hand meant copying a command into a file that differs
/// per agent, once for each of several events — and it went stale silently.
/// Installs from before "Needs you" have no `PermissionRequest` hook, so the
/// notch never says an agent is waiting; moving the app breaks every hook at
/// once. Both look exactly like "nothing is happening".
///
/// The agent's file is edited, not replaced: every other key and every other
/// hook stays where it was, in the file's own layout, and the original is kept
/// beside it as `<name>.bondex-backup`. A file that cannot be read as plain JSON
/// is left alone and reported, never "repaired".
struct AgentHookSetup {

    /// Where one agent keeps its hooks, and the events Bondex listens to.
    struct Target: Equatable {
        /// How the agent structures its hooks JSON file.
        enum Format: Equatable {
            /// Claude Code & Codex: `{ "hooks": { "<Event>": [{ "hooks": [...] }] } }`.
            case standard
            /// Cursor: `{ "version": 1, "hooks": { "<event>": [{ "type": "command", ... }] } }`.
            case flatHooks(version: Int?)
            /// Antigravity: top-level named hook groups `{ "<group>": { "<Event>": [...] } }`
            /// where tool events are grouped with `"matcher": "*"` and lifecycle
            /// events (`PreInvocation`, `PostInvocation`, `Stop`) are flat lists.
            case antigravityNamedGroup(groupName: String, groupedEvents: Set<String>)
        }

        let kind: AgentKind
        let file: URL
        let events: [String]
        /// Written on each new hook, in the agent's own unit: seconds for
        /// Claude Code, Codex, Antigravity, and Cursor; milliseconds for Gemini
        /// CLI. A hook that hangs holds the agent up, and Bondex's returns in
        /// about 12 ms.
        let timeout: Int?
        /// The agent holds back new or changed hooks until they are reviewed,
        /// so the person should expect that rather than be surprised by it.
        let asksToTrustChanges: Bool
        var format: Format = .standard
        /// Optional marker files that prove this specific agent is installed
        /// when its parent directory is shared with another tool (for example,
        /// Antigravity and Gemini CLI both live under `~/.gemini`).
        var presenceFiles: [URL]? = nil

        /// The folder the agent keeps its settings in. Its absence means the
        /// agent is not on this Mac, so there is nothing to set up.
        var agentDirectory: URL { file.deletingLastPathComponent() }

        func isAgentInstalled(fileManager: FileManager = .default) -> Bool {
            if let presenceFiles {
                return presenceFiles.contains { fileManager.fileExists(atPath: $0.path) }
            }
            return fileManager.fileExists(atPath: agentDirectory.path)
        }

        /// The path the way people write it, for display.
        var displayPath: String {
            let home = NSHomeDirectory()
            let path = file.path
            return path.hasPrefix(home + "/") ? "~" + path.dropFirst(home.count) : path
        }

        static func standard(
            for kind: AgentKind,
            home: URL = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true),
            environment: [String: String] = ProcessInfo.processInfo.environment
        ) -> Target? {
            switch kind.id {
            case AgentKind.claude.id:
                let directory = environment["CLAUDE_CONFIG_DIR"]?
                    .split(separator: ",").first
                    .map { URL(fileURLWithPath: String($0).trimmingCharacters(in: .whitespaces), isDirectory: true) }
                    ?? home.appendingPathComponent(".claude", isDirectory: true)
                return Target(
                    kind: kind,
                    file: directory.appendingPathComponent("settings.json"),
                    // PostToolUse clears "Needs you" the moment an approved
                    // tool finishes, rather than at the next one. StopFailure
                    // ends a turn that died on an API error, which never sends
                    // Stop.
                    events: [
                        "UserPromptSubmit", "PreToolUse", "PostToolUse", "PermissionRequest",
                        "Notification", "Stop", "StopFailure", "SessionEnd"
                    ],
                    timeout: 2,
                    asksToTrustChanges: false
                )
            case AgentKind.codex.id:
                let directory = environment["CODEX_HOME"].flatMap { $0.isEmpty ? nil : $0 }
                    .map { URL(fileURLWithPath: $0, isDirectory: true) }
                    ?? home.appendingPathComponent(".codex", isDirectory: true)
                return Target(
                    kind: kind,
                    file: directory.appendingPathComponent("hooks.json"),
                    // Read off the installed build's own event list. Codex has
                    // no Notification event; its approvals arrive as
                    // PermissionRequest, as Claude Code's do.
                    events: ["UserPromptSubmit", "PreToolUse", "PostToolUse", "PermissionRequest", "Stop", "SessionEnd"],
                    timeout: 2,
                    // Codex records a hash per hook, and a new or changed one
                    // "needs review before it can run".
                    asksToTrustChanges: true
                )
            case AgentKind.antigravity.id:
                let directory = environment["ANTIGRAVITY_CONFIG_DIR"]
                    .flatMap { $0.isEmpty ? nil : $0 }
                    .map { URL(fileURLWithPath: $0, isDirectory: true) }
                    ?? home.appendingPathComponent(".gemini/config", isDirectory: true)
                return Target(
                    kind: kind,
                    file: directory.appendingPathComponent("hooks.json"),
                    events: ["PreInvocation", "PreToolUse", "PostToolUse", "PostInvocation", "Stop"],
                    timeout: 2,
                    asksToTrustChanges: false,
                    format: .antigravityNamedGroup(
                        groupName: "bondex-notch",
                        groupedEvents: ["PreToolUse", "PostToolUse"]
                    )
                )
            case AgentKind.cursor.id:
                let directory = environment["CURSOR_CONFIG_DIR"]
                    .flatMap { $0.isEmpty ? nil : $0 }
                    .map { URL(fileURLWithPath: $0, isDirectory: true) }
                    ?? home.appendingPathComponent(".cursor", isDirectory: true)
                return Target(
                    kind: kind,
                    file: directory.appendingPathComponent("hooks.json"),
                    events: [
                        "beforeSubmitPrompt", "preToolUse", "postToolUse",
                        "postToolUseFailure", "afterAgentThought", "stop", "sessionEnd"
                    ],
                    timeout: 2,
                    asksToTrustChanges: false,
                    format: .flatHooks(version: 1)
                )
            case AgentKind.gemini.id:
                // GEMINI_CLI_HOME holds a .gemini folder, as the home folder does.
                let root = environment["GEMINI_CLI_HOME"].flatMap { $0.isEmpty ? nil : $0 }
                    .map { URL(fileURLWithPath: $0, isDirectory: true) } ?? home
                let directory = root.appendingPathComponent(".gemini", isDirectory: true)
                let file = directory.appendingPathComponent("settings.json")
                return Target(
                    kind: kind,
                    file: file,
                    // Gemini CLI's names for the same moments: BeforeAgent is a
                    // prompt, AfterAgent the end of a turn, and Notification
                    // carries its tool-permission prompts.
                    events: ["BeforeAgent", "BeforeTool", "AfterTool", "Notification", "AfterAgent", "SessionEnd"],
                    // Milliseconds: a 2 here would kill the hook after 2 ms.
                    timeout: 2000,
                    asksToTrustChanges: false,
                    // Antigravity also creates `~/.gemini/` (`antigravity/` and
                    // `config/`), so require a Gemini CLI-specific file before
                    // treating Gemini CLI as installed on this Mac.
                    presenceFiles: [
                        file,
                        directory.appendingPathComponent("oauth_creds.json"),
                        directory.appendingPathComponent("google_accounts.json")
                    ]
                )
            default:
                return nil
            }
        }
    }

    enum State: Equatable {
        /// The agent's settings folder is not on this Mac.
        case agentMissing
        case notSetUp
        /// Set up, but without some events — typically an install from before
        /// they were added.
        case incomplete(missing: [String])
        /// Every event is wired, but to a different copy of the app.
        case otherCopy(path: String)
        case ready
        /// The file is there but is not JSON Bondex can safely edit.
        case unreadable(String)

        var hasBondexHooks: Bool {
            switch self {
            case .incomplete, .otherCopy, .ready: return true
            case .agentMissing, .notSetUp, .unreadable: return false
            }
        }
    }

    enum Change: Equatable {
        case unchanged
        /// What was written, and where the original went (nil for a file Bondex
        /// created).
        case updated(added: [String], repointed: Int, removed: Int, backup: URL?)
    }

    struct SetupError: Error, LocalizedError, Equatable {
        let message: String
        var errorDescription: String? { message }
    }

    let target: Target
    /// The executable the hooks should run: this copy of the app.
    let binaryPath: String

    init(target: Target, binaryPath: String = AgentHookSetup.currentBinaryPath) {
        self.target = target
        self.binaryPath = binaryPath
    }

    static var currentBinaryPath: String {
        Bundle.main.executableURL?.path ?? "/Applications/Bondex Notch.app/Contents/MacOS/BondexNotch"
    }

    /// The one command every event runs. Claude Code and Codex pass the event
    /// as JSON on stdin, which is how one command covers all of them.
    var command: String { "\"\(binaryPath)\" --agent-hook \(target.kind.id)" }

    /// Automatically installs or updates Bondex hooks for installed agents
    /// whose configuration folder exists on this Mac so live agent activity
    /// works out of the box without manual JSON editing.
    ///
    /// Agents that require an interactive trust review (such as Codex) are only
    /// repointed if the user already installed Bondex hooks previously.
    @discardableResult
    static func syncInstalledAgents(
        home: URL = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true),
        environment: [String: String] = ProcessInfo.processInfo.environment,
        binaryPath: String = currentBinaryPath
    ) -> [AgentKind] {
        var synced: [AgentKind] = []
        for kind in AgentKind.known {
            guard let target = Target.standard(for: kind, home: home, environment: environment) else {
                continue
            }
            let setup = AgentHookSetup(target: target, binaryPath: binaryPath)
            switch setup.state() {
            case .notSetUp, .incomplete:
                guard !target.asksToTrustChanges else { continue }
                if (try? setup.install()) != nil { synced.append(kind) }
            case .otherCopy:
                if (try? setup.install()) != nil { synced.append(kind) }
            case .agentMissing, .ready, .unreadable:
                continue
            }
        }
        return synced
    }

    // MARK: Files

    func state() -> State {
        guard target.isAgentInstalled() else { return .agentMissing }
        let file = target.file.resolvingSymlinksInPath()
        guard FileManager.default.fileExists(atPath: file.path) else { return .notSetUp }
        guard let data = FileManager.default.contents(atPath: file.path) else {
            return .unreadable("the file couldn't be opened")
        }
        do {
            return Self.evaluate(try OrderedJSON.parse(data), target: target, binaryPath: binaryPath)
        } catch {
            return .unreadable(Self.describe(error))
        }
    }

    /// Adds whatever is missing and repoints hooks at this copy of the app.
    @discardableResult
    func install() throws -> Change {
        try edit { root in
            var summary = Summary()
            let updated = try Self.installing(into: root, target: target, binaryPath: binaryPath, summary: &summary)
            return (updated, summary)
        }
    }

    /// Takes out every hook that runs Bondex for this agent, and nothing else.
    @discardableResult
    func remove() throws -> Change {
        try edit { root in
            var summary = Summary()
            let updated = try Self.removing(from: root, target: target, summary: &summary)
            return (updated, summary)
        }
    }

    struct Summary: Equatable {
        var added: [String] = []
        var repointed = 0
        var removed = 0
    }

    private func edit(_ transform: (OrderedJSON) throws -> (OrderedJSON, Summary)) throws -> Change {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: target.agentDirectory.path) else {
            throw SetupError(message: "\(target.kind.displayName) isn't set up on this Mac.")
        }
        // Through a symlink to the real file: settings kept in a dotfiles
        // repository are linked into place, and an atomic write to the link
        // would replace it with a plain file.
        let file = target.file.resolvingSymlinksInPath()
        let original = fileManager.contents(atPath: file.path)
        // A file that is there but cannot be opened is not an empty one.
        if original == nil, fileManager.fileExists(atPath: file.path) {
            throw SetupError(message: "\(target.displayPath) couldn't be opened, so it was left alone.")
        }

        let root: OrderedJSON
        do {
            root = try original.map(OrderedJSON.parse) ?? .object([])
        } catch {
            throw SetupError(message: "\(target.displayPath) couldn't be read: \(Self.describe(error)).")
        }

        let (updated, summary) = try transform(root)
        guard updated != root else { return .unchanged }

        let style = original.map(OrderedJSON.Style.detect) ?? OrderedJSON.Style()
        var backup: URL?
        let attributes = try? fileManager.attributesOfItem(atPath: file.path)
        if let original {
            let backupURL = file.appendingPathExtension("bondex-backup")
            try original.write(to: backupURL, options: .atomic)
            backup = backupURL
        }
        try updated.serialized(style: style).write(to: file, options: .atomic)
        // An atomic write makes a new file with default permissions; a
        // settings file someone locked down to 0600 should stay that way.
        if let permissions = attributes?[.posixPermissions] {
            try? fileManager.setAttributes([.posixPermissions: permissions], ofItemAtPath: file.path)
        }

        return .updated(
            added: summary.added,
            repointed: summary.repointed,
            removed: summary.removed,
            backup: backup
        )
    }

    private static func describe(_ error: Error) -> String {
        if let parse = error as? OrderedJSON.ParseError {
            return "\(parse.reason.prefix(1).lowercased() + parse.reason.dropFirst()) at byte \(parse.offset)"
        }
        return error.localizedDescription
    }

    // MARK: Reading the hooks

    /// A hook command that runs Bondex, taken apart.
    struct BondexCommand: Equatable {
        /// The executable, unquoted.
        let binary: String
        /// Everything from the `--agent-` flag on, kept verbatim so repointing
        /// a hook changes only its path.
        let arguments: String
        let agent: String

        private static let flags = ["--agent-hook", "--agent-busy", "--agent-idle", "--agent-attention"]

        init?(_ command: String) {
            guard let flagRange = Self.flags
                .compactMap({ command.range(of: " " + $0 + " ") })
                .min(by: { $0.lowerBound < $1.lowerBound })
            else { return nil }

            var binary = command[..<flagRange.lowerBound].trimmingCharacters(in: .whitespaces)
            if binary.count >= 2,
               let first = binary.first, first == "\"" || first == "'",
               binary.last == first {
                binary = String(binary.dropFirst().dropLast())
            } else {
                binary = binary.replacingOccurrences(of: "\\ ", with: " ")
            }
            guard URL(fileURLWithPath: binary).lastPathComponent == "BondexNotch" else { return nil }

            let arguments = String(command[command.index(after: flagRange.lowerBound)...])
            let words = arguments.split(separator: " ", omittingEmptySubsequences: true)
            guard words.count >= 2 else { return nil }

            self.binary = binary
            self.arguments = arguments
            self.agent = words[1].lowercased()
        }

        func runs(_ kind: AgentKind) -> Bool { agent == kind.id }

        func pointing(at binaryPath: String) -> String {
            "\"\(binaryPath)\" \(arguments)"
        }
    }

    /// Every Bondex command for this agent under one event (supports both
    /// grouped `[{ "hooks": [{ "command": ... }] }]` and flat `[{ "command": ... }]` lists).
    private static func bondexCommands(in event: OrderedJSON?, for kind: AgentKind) -> [BondexCommand] {
        (event?.arrayValue ?? [])
            .flatMap { entry -> [String] in
                if let nested = entry["hooks"]?.arrayValue {
                    return nested.compactMap { $0["command"]?.stringValue }
                }
                if let direct = entry["command"]?.stringValue {
                    return [direct]
                }
                return []
            }
            .compactMap(BondexCommand.init)
            .filter { $0.runs(kind) }
    }

    static func evaluate(_ root: OrderedJSON, target: Target, binaryPath: String) -> State {
        guard root.isObject else { return .unreadable("the file isn't a JSON object") }

        switch target.format {
        case .standard, .flatHooks:
            guard let hooks = root["hooks"] else { return .notSetUp }
            guard case .object(let events) = hooks else { return .unreadable("\"hooks\" isn't an object") }

            let missing = target.events.filter { bondexCommands(in: hooks[$0], for: target.kind).isEmpty }
            if missing.count == target.events.count {
                // Nothing for the listed events, but a hook elsewhere — say an old
                // explicit-flag install on events no longer listed — still counts
                // as a setup to bring up to date.
                let elsewhere = events.contains { !bondexCommands(in: $0.value, for: target.kind).isEmpty }
                return elsewhere ? .incomplete(missing: missing) : .notSetUp
            }
            if !missing.isEmpty { return .incomplete(missing: missing) }

            let wanted = URL(fileURLWithPath: binaryPath).standardizedFileURL.path
            for event in events {
                for command in bondexCommands(in: event.value, for: target.kind)
                where URL(fileURLWithPath: command.binary).standardizedFileURL.path != wanted {
                    return .otherCopy(path: command.binary)
                }
            }
            return .ready

        case .antigravityNamedGroup:
            guard case .object(let groups) = root else { return .unreadable("the file isn't a JSON object") }
            var commandsByEvent: [String: [BondexCommand]] = [:]
            var allCommands: [BondexCommand] = []
            for group in groups {
                guard case .object(let events) = group.value else { continue }
                for event in events {
                    let found = bondexCommands(in: event.value, for: target.kind)
                    if !found.isEmpty {
                        commandsByEvent[event.key, default: []] += found
                        allCommands += found
                    }
                }
            }
            guard !allCommands.isEmpty else { return .notSetUp }
            let missing = target.events.filter { (commandsByEvent[$0] ?? []).isEmpty }
            if !missing.isEmpty { return .incomplete(missing: missing) }

            let wanted = URL(fileURLWithPath: binaryPath).standardizedFileURL.path
            for command in allCommands
            where URL(fileURLWithPath: command.binary).standardizedFileURL.path != wanted {
                return .otherCopy(path: command.binary)
            }
            return .ready
        }
    }

    // MARK: Editing the hooks

    static func installing(
        into root: OrderedJSON,
        target: Target,
        binaryPath: String,
        summary: inout Summary
    ) throws -> OrderedJSON {
        guard root.isObject else { throw SetupError(message: "The file isn't a JSON object.") }

        switch target.format {
        case .standard:
            var hooks = root["hooks"] ?? .object([])
            guard case .object(var events) = hooks else {
                throw SetupError(message: "\"hooks\" isn't an object, so it was left alone.")
            }

            // Repoint first, in place. Order matters to Codex, which keys its trust
            // on each hook's position: appending keeps every existing hook where
            // it was.
            let wanted = URL(fileURLWithPath: binaryPath).standardizedFileURL.path
            for index in events.indices {
                events[index].value = mapHooks(in: events[index].value) { hook in
                    guard let text = hook["command"]?.stringValue,
                          let command = BondexCommand(text), command.runs(target.kind),
                          URL(fileURLWithPath: command.binary).standardizedFileURL.path != wanted
                    else { return hook }
                    var repointed = hook
                    repointed.set("command", to: .string(command.pointing(at: binaryPath)))
                    summary.repointed += 1
                    return repointed
                }
            }
            hooks = .object(events)

            let command = "\"\(binaryPath)\" --agent-hook \(target.kind.id)"
            for event in target.events where bondexCommands(in: hooks[event], for: target.kind).isEmpty {
                var entries: [OrderedJSON]
                switch hooks[event] {
                case nil: entries = []
                case .array(let existing)?: entries = existing
                case _?: throw SetupError(message: "\"\(event)\" isn't a list of hooks, so it was left alone.")
                }
                var hook: [(key: String, value: OrderedJSON)] = [
                    ("type", .string("command")),
                    ("command", .string(command))
                ]
                if let timeout = target.timeout { hook.append(("timeout", .number(String(timeout)))) }
                entries.append(.object([("hooks", .array([.object(hook)]))]))
                hooks.set(event, to: .array(entries))
                summary.added.append(event)
            }

            var updated = root
            updated.set("hooks", to: hooks)
            return updated

        case .flatHooks(let version):
            var hooks = root["hooks"] ?? .object([])
            guard case .object(var events) = hooks else {
                throw SetupError(message: "\"hooks\" isn't an object, so it was left alone.")
            }

            let wanted = URL(fileURLWithPath: binaryPath).standardizedFileURL.path
            for index in events.indices {
                events[index].value = mapHooks(in: events[index].value) { hook in
                    guard let text = hook["command"]?.stringValue,
                          let command = BondexCommand(text), command.runs(target.kind),
                          URL(fileURLWithPath: command.binary).standardizedFileURL.path != wanted
                    else { return hook }
                    var repointed = hook
                    repointed.set("command", to: .string(command.pointing(at: binaryPath)))
                    summary.repointed += 1
                    return repointed
                }
            }
            hooks = .object(events)

            let command = "\"\(binaryPath)\" --agent-hook \(target.kind.id)"
            for event in target.events where bondexCommands(in: hooks[event], for: target.kind).isEmpty {
                var entries: [OrderedJSON]
                switch hooks[event] {
                case nil: entries = []
                case .array(let existing)?: entries = existing
                case _?: throw SetupError(message: "\"\(event)\" isn't a list of hooks, so it was left alone.")
                }
                var hook: [(key: String, value: OrderedJSON)] = [
                    ("type", .string("command")),
                    ("command", .string(command))
                ]
                if let timeout = target.timeout { hook.append(("timeout", .number(String(timeout)))) }
                entries.append(.object(hook))
                hooks.set(event, to: .array(entries))
                summary.added.append(event)
            }

            var updated = root
            if let version, updated["version"] == nil {
                updated.set("version", to: .number(String(version)))
            }
            updated.set("hooks", to: hooks)
            return updated

        case let .antigravityNamedGroup(groupName, groupedEvents):
            guard case .object(var groups) = root else {
                throw SetupError(message: "The file isn't a JSON object.")
            }

            let wanted = URL(fileURLWithPath: binaryPath).standardizedFileURL.path
            for groupIndex in groups.indices {
                guard case .object(var events) = groups[groupIndex].value else { continue }
                for eventIndex in events.indices {
                    events[eventIndex].value = mapHooks(in: events[eventIndex].value) { hook in
                        guard let text = hook["command"]?.stringValue,
                              let command = BondexCommand(text), command.runs(target.kind),
                              URL(fileURLWithPath: command.binary).standardizedFileURL.path != wanted
                        else { return hook }
                        var repointed = hook
                        repointed.set("command", to: .string(command.pointing(at: binaryPath)))
                        summary.repointed += 1
                        return repointed
                    }
                }
                groups[groupIndex].value = .object(events)
            }

            var updated = OrderedJSON.object(groups)
            var group = updated[groupName] ?? .object([])
            guard group.isObject else {
                throw SetupError(message: "\"\(groupName)\" isn't an object, so it was left alone.")
            }

            func hasEventAnywhere(_ eventName: String) -> Bool {
                groups.contains { pair in
                    guard case .object(let events) = pair.value,
                          let existing = events.first(where: { $0.key == eventName })?.value
                    else { return false }
                    return !bondexCommands(in: existing, for: target.kind).isEmpty
                }
            }

            let command = "\"\(binaryPath)\" --agent-hook \(target.kind.id)"
            for event in target.events where !hasEventAnywhere(event) {
                var entries: [OrderedJSON]
                switch group[event] {
                case nil: entries = []
                case .array(let existing)?: entries = existing
                case _?: throw SetupError(message: "\"\(event)\" isn't a list of hooks, so it was left alone.")
                }
                var hook: [(key: String, value: OrderedJSON)] = [
                    ("type", .string("command")),
                    ("command", .string(command))
                ]
                if let timeout = target.timeout { hook.append(("timeout", .number(String(timeout)))) }
                if groupedEvents.contains(event) {
                    entries.append(.object([
                        ("matcher", .string("*")),
                        ("hooks", .array([.object(hook)]))
                    ]))
                } else {
                    entries.append(.object(hook))
                }
                group.set(event, to: .array(entries))
                summary.added.append(event)
            }

            if !summary.added.isEmpty {
                updated.set(groupName, to: group)
            }
            return updated
        }
    }

    static func removing(from root: OrderedJSON, kind: AgentKind, summary: inout Summary) throws -> OrderedJSON {
        let target = Target.standard(for: kind) ?? Target(
            kind: kind,
            file: URL(fileURLWithPath: "/dev/null"),
            events: [],
            timeout: nil,
            asksToTrustChanges: false
        )
        return try removing(from: root, target: target, summary: &summary)
    }

    static func removing(from root: OrderedJSON, target: Target, summary: inout Summary) throws -> OrderedJSON {
        guard root.isObject else { throw SetupError(message: "The file isn't a JSON object.") }
        let kind = target.kind

        func isBondex(_ hook: OrderedJSON) -> Bool {
            hook["command"]?.stringValue.flatMap(BondexCommand.init)?.runs(kind) == true
        }

        func stripEvents(_ events: [(key: String, value: OrderedJSON)]) -> [(key: String, value: OrderedJSON)] {
            var kept: [(key: String, value: OrderedJSON)] = []
            for event in events {
                guard case .array(let entries) = event.value else {
                    kept.append(event)
                    continue
                }
                var keptEntries: [OrderedJSON] = []
                for entry in entries {
                    if case .array(let entryHooks)? = entry["hooks"] {
                        let remaining = entryHooks.filter { !isBondex($0) }
                        summary.removed += entryHooks.count - remaining.count
                        if remaining.isEmpty, !entryHooks.isEmpty { continue }
                        var updated = entry
                        if remaining.count != entryHooks.count { updated.set("hooks", to: .array(remaining)) }
                        keptEntries.append(updated)
                    } else if isBondex(entry) {
                        summary.removed += 1
                    } else {
                        keptEntries.append(entry)
                    }
                }
                if keptEntries.isEmpty, !entries.isEmpty { continue }
                kept.append((event.key, .array(keptEntries)))
            }
            return kept
        }

        switch target.format {
        case .standard, .flatHooks:
            guard let hooks = root["hooks"] else { return root }
            guard case .object(let events) = hooks else {
                throw SetupError(message: "\"hooks\" isn't an object, so it was left alone.")
            }
            let kept = stripEvents(events)
            var updated = root
            if kept.isEmpty, !events.isEmpty {
                updated.remove("hooks")
            } else {
                updated.set("hooks", to: .object(kept))
            }
            return updated

        case .antigravityNamedGroup:
            guard case .object(let groups) = root else { return root }
            var keptGroups: [(key: String, value: OrderedJSON)] = []
            for group in groups {
                guard case .object(let events) = group.value else {
                    keptGroups.append(group)
                    continue
                }
                let removedBefore = summary.removed
                let kept = stripEvents(events)
                let removedHere = summary.removed - removedBefore
                if removedHere > 0, kept.isEmpty {
                    continue
                }
                keptGroups.append((group.key, .object(kept)))
            }
            return .object(keptGroups)
        }
    }

    /// Applies `transform` to every hook object under one event (both grouped and flat).
    private static func mapHooks(in event: OrderedJSON, _ transform: (OrderedJSON) -> OrderedJSON) -> OrderedJSON {
        guard case .array(let entries) = event else { return event }
        return .array(entries.map { entry in
            if case .array(let hooks)? = entry["hooks"] {
                var updated = entry
                updated.set("hooks", to: .array(hooks.map(transform)))
                return updated
            }
            if entry["command"] != nil {
                return transform(entry)
            }
            return entry
        })
    }
}
