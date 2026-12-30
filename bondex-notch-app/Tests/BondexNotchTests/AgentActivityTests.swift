import Foundation
import XCTest
@testable import BondexNotch

/// The one rule that keeps this feature from misfiring: the Claude *desktop app*
/// must never be mistaken for Claude Code. They differ only by the case of the
/// executable name, which makes a careless `lowercased()` a real risk.
final class AgentDetectionTests: XCTestCase {

    func testClaudeCodeIsRecognisedFromItsRealInstallPath() {
        // Verbatim from a live install.
        let path = "/Users/x/Library/Application Support/Claude/claude-code/2.1.219/claude.app/Contents/MacOS/claude"
        XCTAssertEqual(AgentActivityService.agentKind(forExecutablePath: path), .claude)
    }

    func testCodexIsRecognisedFromItsRealInstallPath() {
        let path = "/Users/x/.cursor/extensions/openai.chatgpt-26.721.30844-darwin-arm64/bin/macos-aarch64/codex"
        XCTAssertEqual(AgentActivityService.agentKind(forExecutablePath: path), .codex)
    }

    func testAntigravityIsRecognisedFromAppAndCLIPaths() {
        XCTAssertEqual(
            AgentActivityService.agentKind(forExecutablePath: "/Applications/Antigravity.app/Contents/MacOS/Antigravity"),
            .antigravity
        )
        XCTAssertEqual(
            AgentActivityService.agentKind(forExecutablePath: "/usr/local/bin/agy"),
            .antigravity
        )
    }

    func testDetectionDoesNotDependOnUsernameInstallRootOrVersion() {
        let paths: [(String, AgentKind)] = [
            ("/opt/homebrew/bin/claude", .claude),
            ("/usr/local/bin/claude", .claude),
            ("/Users/another-person/.local/bin/claude", .claude),
            ("/Applications/Claude.app/Contents/Resources/claude-code/99.4.1/claude.app/Contents/MacOS/claude", .claude),
            ("/opt/homebrew/bin/codex", .codex),
            ("/usr/local/bin/codex", .codex),
            ("/Applications/ChatGPT.app/Contents/Resources/codex", .codex),
            ("/Users/someone/.editor/extensions/openai.chatgpt-next/bin/x86_64/codex", .codex)
        ]

        for (path, expected) in paths {
            XCTAssertEqual(AgentActivityService.agentKind(forExecutablePath: path), expected, path)
        }
    }

    func testTheClaudeDesktopAppIsNotACodingAgent() {
        // Capital C. Matching case-insensitively would light the notch up for
        // every minute the desktop app is open.
        XCTAssertNil(
            AgentActivityService.agentKind(
                forExecutablePath: "/Applications/Claude.app/Contents/MacOS/Claude"
            )
        )
        XCTAssertNil(
            AgentActivityService.agentKind(
                forExecutablePath: "/Applications/Claude.app/Contents/Frameworks/Claude Helper.app/Contents/MacOS/Claude Helper"
            )
        )
    }

    func testUnrelatedBinariesAreIgnored() {
        for path in ["/usr/bin/node", "/bin/zsh", "/usr/local/bin/claudia", "/opt/homebrew/bin/codexify"] {
            XCTAssertNil(AgentActivityService.agentKind(forExecutablePath: path), path)
        }
    }
}

/// The command an agent's hook actually runs.
final class AgentSignalCommandTests: XCTestCase {

    func testBusyIsParsedWithAStatus() {
        let command = AgentSignalCommand.parse(
            ["BondexNotch", "--agent-busy", "claude", "Editing", "PeekView.swift"]
        )
        guard case .command(.busy(let kind, let status)) = command else {
            return XCTFail("expected a busy command, got \(String(describing: command))")
        }
        XCTAssertEqual(kind, .claude)
        // Everything after the agent name is the status, so a hook can pass an
        // unquoted tool name without it being dropped.
        XCTAssertEqual(status, "Editing PeekView.swift")
    }

    func testBusyWithoutAStatusCarriesNone() {
        guard case .command(.busy(let kind, let status)) = AgentSignalCommand.parse(
            ["BondexNotch", "--agent-busy", "codex"]
        ) else {
            return XCTFail("expected a busy command")
        }
        XCTAssertEqual(kind, .codex)
        XCTAssertNil(status, "an empty status must not render as a blank line")
    }

    func testIdleIsParsed() {
        guard case .command(.idle(let kind)) = AgentSignalCommand.parse(
            ["BondexNotch", "--agent-idle", "Claude"]
        ) else {
            return XCTFail("expected an idle command")
        }
        // Case-insensitive on the *argument*, unlike executable matching: this is
        // something a human typed into a config file.
        XCTAssertEqual(kind, .claude)
    }

    func testHookModeIsParsed() {
        XCTAssertEqual(
            AgentSignalCommand.parse(["BondexNotch", "--agent-hook", "codex"]),
            .command(.hook(.codex))
        )
    }

    /// An agent Bondex ships no artwork for still gets to report itself, rather
    /// than needing a release before it can light the notch at all.
    func testAnAgentWithNoBuiltInSupportIsStillAccepted() {
        guard case .command(.busy(let kind, _)) = AgentSignalCommand.parse(
            ["BondexNotch", "--agent-busy", "aider", "Refactoring"]
        ) else {
            return XCTFail("expected a busy command")
        }
        XCTAssertEqual(kind.id, "aider")
        XCTAssertFalse(kind.isKnown)
        XCTAssertEqual(kind.displayName, "Aider", "an unknown name still has to read as a name")
    }

    func testFlagsThatAreNotAgentSignalsLeaveTheAppToStartNormally() {
        XCTAssertEqual(AgentSignalCommand.parse(["BondexNotch"]), .none)
        XCTAssertEqual(AgentSignalCommand.parse(["BondexNotch", "--render-previews", "/tmp"]), .none)
    }

    /// The bug this replaced: `parse` returned nil for a malformed agent flag
    /// exactly as it did for "no agent flag here", so `main` fell through and
    /// launched the *app*. A hook fires dozens of times a turn, so that was a
    /// duplicate panel per tool call, none of which ever exited.
    func testAMalformedAgentFlagIsAnErrorRatherThanASilentAppLaunch() {
        for arguments in [
            ["BondexNotch", "--agent-busy"],                     // no name at all
            ["BondexNotch", "--agent-idle"],
            ["BondexNotch", "--agent-busy", "cla ude"],          // not a plain name
            ["BondexNotch", "--agent-busy", "clau/de"]
        ] {
            guard case .invalid = AgentSignalCommand.parse(arguments) else {
                return XCTFail("expected \(arguments) to be rejected outright")
            }
        }
    }

    /// The name becomes a path component, so this is a containment check, not a
    /// tidiness one.
    func testAnAgentNameCannotEscapeTheSignalDirectory() {
        for name in ["../../../etc/passwd", "..", "/absolute", "a/b", ""] {
            XCTAssertNil(AgentKind(name: name), "\(name) must not become a signal file")
        }
    }
}

final class AgentHookInputTests: XCTestCase {
    func testCodexBashPayloadShowsTheCommand() throws {
        let data = try payload(
            event: "PreToolUse",
            tool: "Bash",
            input: ["command": "swift test\nsecond command"]
        )
        XCTAssertEqual(
            AgentHookInput.action(from: data),
            .busy(status: "Running swift test")
        )
    }

    func testApplyPatchNamesTheFileBeingEdited() throws {
        let data = try payload(
            event: "PreToolUse",
            tool: "apply_patch",
            input: ["command": "*** Begin Patch\n*** Update File: /tmp/PeekView.swift\n"]
        )
        XCTAssertEqual(
            AgentHookInput.action(from: data),
            .busy(status: "Editing PeekView.swift")
        )
    }

    func testMCPToolGetsAReadableFallback() throws {
        let data = try payload(
            event: "PreToolUse",
            tool: "mcp__Claude_Browser__computer",
            input: [:]
        )
        XCTAssertEqual(
            AgentHookInput.action(from: data),
            .busy(status: "Using computer")
        )
    }

    func testStopClearsTheAgent() throws {
        XCTAssertEqual(
            AgentHookInput.action(from: try payload(event: "Stop")),
            .idle
        )
    }

    func testMalformedAndUnrelatedEventsAreIgnored() throws {
        XCTAssertEqual(AgentHookInput.action(from: Data("nope".utf8)), .ignore)
        XCTAssertEqual(
            AgentHookInput.action(from: try payload(event: "SessionStart")),
            .ignore
        )
    }

    func testParseExtractsSessionIDAndProjectFromHookPayload() throws {
        let object: [String: Any] = [
            "hook_event_name": "PreToolUse",
            "session_id": "sess-42",
            "cwd": "/Users/dev/Bondex-Notch/.claude/worktrees/feature-a",
            "tool_name": "Edit",
            "tool_input": ["file_path": "/Users/dev/Bondex-Notch/Sources/Main.swift"]
        ]
        let parsed = AgentHookInput.parse(from: try JSONSerialization.data(withJSONObject: object))
        XCTAssertEqual(parsed.action, .busy(status: "Editing Main.swift"))
        XCTAssertEqual(parsed.sessionID, "sess-42")
        XCTAssertEqual(parsed.project, "Bondex-Notch")
    }

    private func payload(
        event: String,
        tool: String? = nil,
        input: [String: Any] = [:]
    ) throws -> Data {
        var object: [String: Any] = ["hook_event_name": event]
        if let tool {
            object["tool_name"] = tool
            object["tool_input"] = input
        }
        return try JSONSerialization.data(withJSONObject: object)
    }
}

@MainActor
final class AgentActivityModelTests: XCTestCase {

    func testElapsedNeverRunsBackwards() {
        // Clock changes and NTP steps are real; a negative duration would format
        // as nonsense in the peek.
        let activity = AgentActivity(kind: .claude, startedAt: Date().addingTimeInterval(60), status: nil)
        XCTAssertEqual(activity.elapsed(), 0)
    }

    func testElapsedFormatsAsAClock() {
        let started = Date().addingTimeInterval(-125)
        let activity = AgentActivity(kind: .claude, startedAt: started, status: nil)
        XCTAssertEqual(activity.elapsed().clockString, "2:05")
    }

    func testPresenceFallbackDoesNotClaimHookReportedWork() {
        let activity = AgentActivity(
            kind: .codex,
            startedAt: Date(),
            status: "Open",
            isHookReported: false
        )
        XCTAssertFalse(activity.isHookReported)
    }

    /// The staleness backstop only has to catch an agent that was killed without
    /// its `Stop` hook running. It must be long enough to sit through a single
    /// slow tool call — a test suite or a build — without blinking out.
    func testTheStalenessBackstopOutlastsALongToolCall() {
        XCTAssertGreaterThanOrEqual(AgentActivityService.staleAfter, 60)
    }

    func testTheSignalDirectoryIsUnderTheHomeDirectory() {
        XCTAssertTrue(
            AgentActivityService.signalDirectory.path.hasPrefix(NSHomeDirectory()),
            "hooks run as the user, so the signal has to live somewhere they can write"
        )
    }
}

/// Round-trips the signal through the real filesystem, which is what the CLI and
/// the watcher actually share.
final class AgentSignalFileTests: XCTestCase {

    /// A made-up name, for the reason spelled out in `ConcurrentAgentTests`:
    /// this writes to the live signal directory, so using `.codex` here would
    /// delete a real Codex run's signal on tearDown.
    private let agent = AgentKind(name: "bondex-test-signal")!

    override func tearDown() {
        try? AgentActivityService.markIdle(agent)
        super.tearDown()
    }

    func testBusyThenIdleRoundTrips() throws {
        try AgentActivityService.markBusy(agent, status: "Running tests")

        let signal = try XCTUnwrap(AgentActivityService.readSignal(for: agent))
        XCTAssertEqual(signal.status, "Running tests")
        XCTAssertLessThan(abs(signal.date.timeIntervalSinceNow), 5)

        try AgentActivityService.markIdle(agent)
        XCTAssertNil(AgentActivityService.readSignal(for: agent))
    }

    /// A second `--agent-busy` is the heartbeat, and it has to move the file's
    /// date or the staleness backstop would expire a working agent.
    func testASecondBusyRefreshesTheHeartbeat() throws {
        try AgentActivityService.markBusy(agent, status: nil)
        let first = try XCTUnwrap(AgentActivityService.readSignal(for: agent)).date

        Thread.sleep(forTimeInterval: 1.1)
        try AgentActivityService.markBusy(agent, status: nil)
        let second = try XCTUnwrap(AgentActivityService.readSignal(for: agent)).date

        XCTAssertGreaterThan(second, first)
    }

    func testAStatusIsClampedToOneShortLine() throws {
        try AgentActivityService.markBusy(
            agent,
            status: String(repeating: "x", count: 400) + "\nsecond line"
        )
        let status = try XCTUnwrap(AgentActivityService.readSignal(for: agent)).status
        // The peek is one strip beside the notch; anything longer is not a status
        // but a paragraph, and the second line would never be seen anyway.
        XCTAssertEqual(status?.count, 60)
    }

    func testIdleOnAnAgentThatWasNeverBusyIsNotAnError() {
        XCTAssertNoThrow(try AgentActivityService.markIdle(agent))
    }
}


/// The mark is drawn from a grid of strings, which is easy to get subtly wrong
/// in ways no compiler catches: a short row, a mirrored layout, or a path built
/// upside down because layer geometry has its origin at the bottom.
final class PixelMarkTests: XCTestCase {

    func testClaudesMarkIsARectangularGrid() throws {
        let mark = try XCTUnwrap(AgentKind.claude.pixelMark)
        XCTAssertTrue(
            mark.allSatisfy { $0.count == 16 },
            "a short row shifts every cell after it and silently skews the mark"
        )
        XCTAssertEqual(mark.count, 10)
    }

    /// The mark is symmetric, so a mirrored row is the one error that still
    /// looks plausible in the source.
    func testClaudesMarkIsHorizontallySymmetric() throws {
        let mark = try XCTUnwrap(AgentKind.claude.pixelMark)
        for (index, row) in mark.enumerated() {
            XCTAssertEqual(row, String(row.reversed()), "row \(index) is not symmetric")
        }
    }

    func testTheGridBecomesOneRectPerFilledCell() throws {
        let mark = ["X.", ".X"]
        let path = AgentOrbView.path(for: mark, in: CGRect(x: 0, y: 0, width: 2, height: 2))
        XCTAssertFalse(path.isEmpty)

        // Row 0 is the *top* row, and layer geometry counts up from the bottom,
        // so the first row's cell must land in the upper half.
        var rects: [CGRect] = []
        path.applyWithBlock { element in
            if element.pointee.type == .moveToPoint {
                rects.append(CGRect(origin: element.pointee.points[0], size: .zero))
            }
        }
        XCTAssertEqual(rects.count, 2)
        let topLeft = try XCTUnwrap(rects.first { $0.origin.x == 0 })
        XCTAssertEqual(topLeft.origin.y, 1, "the first row must be drawn at the top")
    }

    func testAnEmptyGridIsNotACrash() {
        XCTAssertTrue(
            AgentOrbView.path(for: [], in: CGRect(x: 0, y: 0, width: 10, height: 10)).isEmpty
        )
        XCTAssertTrue(
            AgentOrbView.path(for: ["XX"], in: .zero).isEmpty
        )
    }
}

/// The drawn marks. A mark that silently produces nothing looks exactly like an
/// agent that is not running, which is the failure this is here to catch.
final class AgentMarkTests: XCTestCase {

    private let box = CGRect(x: 0, y: 0, width: 32, height: 32)

    func testEveryKnownAgentDrawsSomething() {
        for kind in AgentKind.known {
            XCTAssertFalse(
                AgentMarks.path(for: kind, in: box).isEmpty,
                "\(kind.id) draws an empty mark, which renders as no agent at all"
            )
        }
    }

    /// Unknown agents fall back to the generic mark rather than to nothing.
    func testAnUnknownAgentStillDrawsAMark() throws {
        let kind = try XCTUnwrap(AgentKind(name: "aider"))
        XCTAssertFalse(AgentMarks.path(for: kind, in: box).isEmpty)
    }

    /// Each mark has to stay inside the box it is given: the orb positions the
    /// glyph layer by its bounds, so a path that overflows is drawn clipped or
    /// off-centre rather than scaled to fit.
    func testMarksStayInsideTheirBox() {
        for kind in AgentKind.known {
            let bounds = AgentMarks.path(for: kind, in: box).boundingBox
            XCTAssertTrue(
                box.insetBy(dx: -0.5, dy: -0.5).contains(bounds),
                "\(kind.id) overflows its box: \(bounds)"
            )
        }
    }

    func testAZeroSizedBoxIsNotACrash() {
        for kind in AgentKind.known {
            XCTAssertTrue(AgentMarks.path(for: kind, in: .zero).isEmpty, kind.id)
        }
    }

    /// Claude's mark is the wide one; everything drawn is square. Getting this
    /// wrong stretches a mark instead of failing visibly.
    func testAspectsMatchTheArtwork() {
        XCTAssertEqual(AgentMarks.aspect(for: .claude), 1.6, accuracy: 0.001)
        for kind in [AgentKind.codex, .antigravity, .opencode, .ollama] {
            XCTAssertEqual(AgentMarks.aspect(for: kind), 1, accuracy: 0.001, kind.id)
        }
    }

    /// Official opencode mark: 4×5 outer frame, inner cutout, and lower counter block.
    func testOpenCodeMarkDrawsFrameCutoutAndLowerBlock() {
        let path = AgentMarks.path(for: .opencode, in: box)
        var subpaths = 0
        path.applyWithBlock { element in
            if element.pointee.type == .moveToPoint { subpaths += 1 }
        }
        XCTAssertEqual(subpaths, 3)
        XCTAssertEqual(path.boundingBox.width / path.boundingBox.height, 0.8, accuracy: 0.01)
    }
}

/// Two agents at once is a real state, not a corner case: a Claude Code session
/// and a Codex session on the same machine both signal independently.
final class ConcurrentAgentTests: XCTestCase {

    // Throwaway names, never `.claude` or `.codex`.
    //
    // These write to the *live* signal directory — that is the point, it is the
    // real channel the CLI and the watcher share — so a test that used a real
    // agent's name would delete that agent's signal on tearDown and blank the
    // notch of whoever happened to be running one. Which is exactly what
    // happened: a suite run mid-session wiped the Claude signal out from under
    // the app. Made-up names also exercise the open-agent path for free.
    private let first = AgentKind(name: "bondex-test-a")!
    private let second = AgentKind(name: "bondex-test-b")!

    override func tearDown() {
        try? AgentActivityService.markIdle(first)
        try? AgentActivityService.markIdle(second)
        super.tearDown()
    }

    func testEachAgentGetsItsOwnSignalFile() throws {
        try AgentActivityService.markBusy(first, status: "Editing")
        try AgentActivityService.markBusy(second, status: "Running tests")

        XCTAssertEqual(AgentActivityService.readSignal(for: first)?.status, "Editing")
        XCTAssertEqual(AgentActivityService.readSignal(for: second)?.status, "Running tests")

        // One going idle must not take the other down with it.
        try AgentActivityService.markIdle(first)
        XCTAssertNil(AgentActivityService.readSignal(for: first))
        XCTAssertEqual(AgentActivityService.readSignal(for: second)?.status, "Running tests")
    }

    /// The service discovers agents by listing the directory rather than by
    /// walking a fixed list, which is what lets an unknown agent appear at all.
    func testSignalledAgentsAreDiscoveredFromTheDirectory() throws {
        try AgentActivityService.markBusy(first, status: nil)
        try AgentActivityService.markBusy(second, status: nil)

        let found = Set(AgentActivityService.signalledAgents())
        XCTAssertTrue(found.contains(first), "an agent with no built-in support must still be found")
        XCTAssertTrue(found.contains(second))
    }

    func testSessionIDSanitizationAndFilenameParsing() {
        XCTAssertEqual(AgentActivityService.sanitizeSessionID("ABC-123_def"), "abc-123_def")
        XCTAssertNil(AgentActivityService.sanitizeSessionID("   "))

        let unsafeA = AgentActivityService.sanitizeSessionID("../../../etc/passwd")
        let unsafeB = AgentActivityService.sanitizeSessionID("session/with/slashes")
        XCTAssertNotNil(unsafeA)
        XCTAssertNotNil(unsafeB)
        XCTAssertNotEqual(unsafeA, unsafeB)
        XCTAssertFalse(unsafeA?.contains("/") ?? true)
        XCTAssertFalse(unsafeA?.contains(".") ?? true)

        XCTAssertEqual(
            AgentActivityService.parseSignalFilename("claude"),
            .init(kind: .claude, sessionID: nil)
        )
        XCTAssertEqual(
            AgentActivityService.parseSignalFilename("claude.sess-1"),
            .init(kind: .claude, sessionID: "sess-1")
        )
        XCTAssertNil(AgentActivityService.parseSignalFilename(".DS_Store"))
        XCTAssertNil(AgentActivityService.parseSignalFilename("claude."))
        XCTAssertNil(AgentActivityService.parseSignalFilename("claude.bad.dot"))
    }

    /// Two concurrent sessions of the same agent must keep independent signal
    /// files so one finishing does not wipe out the sibling session.
    @MainActor
    func testConcurrentSessionsOfTheSameAgentStayIndependent() throws {
        let directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("bondex-sessions-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let service = AgentActivityService(events: EventCenter(), signalDirectory: directory)

        try AgentActivityService.markBusy(
            .claude,
            status: "Editing PeekView.swift",
            sessionID: "session-a",
            project: "Bondex-Notch",
            directory: directory
        )
        try AgentActivityService.markNeedsAttention(
            .claude,
            message: "Approve: Running swift test",
            sessionID: "session-b",
            project: "Portfolio",
            directory: directory
        )

        service.refresh()
        XCTAssertEqual(service.active.count, 2)
        // Waiting session sorts first.
        XCTAssertEqual(service.active[0].sessionID, "session-b")
        XCTAssertTrue(service.active[0].needsAttention)
        XCTAssertEqual(service.active[0].project, "Portfolio")
        XCTAssertEqual(service.active[1].sessionID, "session-a")
        XCTAssertFalse(service.active[1].needsAttention)
        XCTAssertEqual(service.active[1].project, "Bondex-Notch")

        // Ending session-b must leave session-a running untouched.
        try AgentActivityService.markIdle(.claude, sessionID: "session-b", directory: directory)
        service.refresh()
        XCTAssertEqual(service.active.count, 1)
        XCTAssertEqual(service.active[0].sessionID, "session-a")
        XCTAssertEqual(service.active[0].status, "Editing PeekView.swift")
        XCTAssertEqual(service.active[0].project, "Bondex-Notch")
    }
}

/// What the peek shows when agents and playback compete for it.
@MainActor
final class PeekPriorityTests: XCTestCase {

    private var defaults: UserDefaults!
    private var suite: String!

    override func setUp() async throws {
        suite = "com.bondex.notch.tests.peek-priority.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suite)
    }

    private func model() throws -> NotchViewModel {
        NotchViewModel(
            settings: SettingsStore(defaults: defaults),
            events: EventCenter(),
            screen: try XCTUnwrap(NSScreen.main)
        )
    }

    /// Builds a real environment, with nothing started, so agents can be
    /// seeded through the service and followed all the way to the notch.
    private func environment() throws -> AppEnvironment {
        let environment = AppEnvironment(
            screen: try XCTUnwrap(NSScreen.main),
            defaults: defaults
        )
        environment.activatesServices = false
        return environment
    }

    private func open(_ kind: AgentKind) -> AgentActivity {
        AgentActivity(kind: kind, startedAt: Date(), status: "Open", isHookReported: false)
    }

    private func working(_ kind: AgentKind) -> AgentActivity {
        AgentActivity(kind: kind, startedAt: Date(), status: "Editing PeekView.swift")
    }

    /// The Claude and ChatGPT desktop apps each carry an agent binary, so
    /// "open" is the everyday state. It belongs in the expanded panel, not in a
    /// still strip over the menu bar all day.
    func testOpenAgentsStayOutOfThePeek() throws {
        let environment = try environment()
        environment.agents.seedForPreview([open(.claude), open(.codex)])

        XCTAssertEqual(environment.notch.workingAgentCount, 0)
        XCTAssertEqual(environment.notch.state, .collapsed)
    }

    func testAnOpenAgentDoesNotHidePlayback() throws {
        let environment = try environment()
        environment.agents.seedForPreview([open(.claude)])
        environment.notch.hasLiveActivity = true

        XCTAssertEqual(environment.notch.peekContent, .media)
        XCTAssertEqual(environment.notch.state, .peek)
    }

    /// Only the working agents are counted, so the strip is sized for the
    /// marks it actually draws.
    func testOnlyWorkingAgentsAreCountedForThePeek() throws {
        let environment = try environment()
        environment.agents.seedForPreview([working(.claude), open(.codex)])

        XCTAssertEqual(environment.notch.workingAgentCount, 1)
        XCTAssertEqual(environment.notch.peekContent, .agent(agents: 1))
        XCTAssertEqual(environment.notch.state, .peek)
    }

    func testAWorkingAgentStillOutranksPlayback() throws {
        let notch = try model()
        notch.workingAgentCount = 1
        notch.hasLiveActivity = true

        XCTAssertEqual(notch.peekContent, .agent(agents: 1))
    }

    func testEnclosingAppBundleExtractsTopLevelAppForNestedHelpers() {
        let vscodeHelper = "/Applications/Visual Studio Code.app/Contents/Frameworks/Code Helper.app/Contents/MacOS/Code Helper"
        XCTAssertEqual(
            AgentActivityService.enclosingAppBundleURL(forExecutablePath: vscodeHelper)?.path,
            "/Applications/Visual Studio Code.app"
        )

        let ghostty = "/Applications/Ghostty.app/Contents/MacOS/ghostty"
        XCTAssertEqual(
            AgentActivityService.enclosingAppBundleURL(forExecutablePath: ghostty)?.path,
            "/Applications/Ghostty.app"
        )

        XCTAssertNil(AgentActivityService.enclosingAppBundleURL(forExecutablePath: "/bin/zsh"))
    }

    func testSignalRoundTripsCwdAndHostBundleIdentifier() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("agent-focus-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let kind = try XCTUnwrap(AgentKind(name: "bondex-focus-test"))
        try AgentActivityService.markNeedsAttention(
            kind,
            message: "Approve: Running swift test",
            sessionID: "sess-9",
            project: "Bondex-Notch",
            cwd: "/Users/dev/Bondex-Notch",
            hostBundleIdentifier: "com.mitchellh.ghostty",
            directory: dir
        )

        let signal = try XCTUnwrap(
            AgentActivityService.readSignal(for: kind, sessionID: "sess-9", directory: dir)
        )
        XCTAssertTrue(signal.needsAttention)
        XCTAssertEqual(signal.status, "Approve: Running swift test")
        XCTAssertEqual(signal.project, "Bondex-Notch")
        XCTAssertEqual(signal.cwd, "/Users/dev/Bondex-Notch")
        XCTAssertEqual(signal.hostBundleIdentifier, "com.mitchellh.ghostty")
    }

    func testFocusActivatesCapturedHostBundleIdentifier() {
        var activated: [String] = []
        let service = AgentActivityService(
            events: EventCenter(),
            activateApplication: { bundleID in
                activated.append(bundleID)
                return true
            }
        )
        let activity = AgentActivity(
            kind: .claude,
            startedAt: Date(),
            status: "Approve: Running swift test",
            project: "Bondex-Notch",
            hostBundleIdentifier: "com.mitchellh.ghostty",
            needsAttention: true
        )

        XCTAssertTrue(service.focus(activity))
        XCTAssertEqual(activated, ["com.mitchellh.ghostty"])
    }
}
