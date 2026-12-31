import AppKit
import XCTest
@testable import BondexNotch

/// "Needs you": an agent stopped for a permission prompt, a question or a plan
/// to approve.
final class AgentAttentionHookTests: XCTestCase {

    private func action(_ object: [String: Any]) throws -> AgentHookAction {
        AgentHookInput.action(from: try JSONSerialization.data(withJSONObject: object))
    }

    func testAPermissionRequestNeedsYou() throws {
        XCTAssertEqual(try action([
            "hook_event_name": "PermissionRequest",
            "tool_name": "Bash",
            "tool_input": ["command": "swift test"]
        ]), .attention(message: "Approve: Running swift test"))
    }

    /// A turn that dies on an API error sends StopFailure instead of Stop.
    func testATurnThatFailedIsIdle() throws {
        XCTAssertEqual(try action(["hook_event_name": "StopFailure"]), .idle)
    }

    // MARK: Antigravity

    /// CamelCase protojson sent by Antigravity hooks.
    private func antigravityPayload(_ event: String, _ fields: [String: Any] = [:]) throws -> AgentHookPayload {
        var object: [String: Any] = [
            "hookEventName": event,
            "conversationId": "conv-42",
            "workspacePaths": ["/Users/me/Projects/Bondex-Notch"]
        ]
        object.merge(fields) { _, new in new }
        return AgentHookInput.parse(from: try JSONSerialization.data(withJSONObject: object))
    }

    func testAnAntigravityTurnReadsLikeAnyOther() throws {
        let pre = try antigravityPayload("PreInvocation")
        XCTAssertEqual(pre.action, .busy(status: "Thinking"))
        XCTAssertEqual(pre.sessionID, "conv-42")
        XCTAssertEqual(pre.project, "Bondex-Notch")
        XCTAssertEqual(pre.cwd, "/Users/me/Projects/Bondex-Notch")

        XCTAssertEqual(try antigravityPayload("PreToolUse", [
            "toolCall": [
                "id": "call-1",
                "name": "run_command",
                "args": ["CommandLine": "swift test", "toolSummary": "Running unit tests"]
            ]
        ]).action, .busy(status: "Running unit tests"))
        XCTAssertEqual(try antigravityPayload("PreToolUse", [
            "toolCall": [
                "id": "call-2",
                "name": "run_command",
                "args": ["CommandLine": "swift test"]
            ]
        ]).action, .busy(status: "Running swift test"))
        XCTAssertEqual(try antigravityPayload("PreToolUse", [
            "toolCall": [
                "id": "call-3",
                "name": "update_focus",
                "args": ["focus": "Inspecting auth refresh"]
            ]
        ]).action, .busy(status: "Inspecting auth refresh"))
        XCTAssertEqual(try antigravityPayload("PostToolUse", [
            "toolCall": [
                "id": "call-4",
                "name": "edit_file",
                "args": ["Path": "/tmp/work/main.swift"]
            ]
        ]).action, .busy(status: "Editing main.swift"))
        XCTAssertEqual(try antigravityPayload("PreToolUse", [
            "toolCall": ["id": "call-5", "name": "read_file", "args": ["Path": "/tmp/work/README.md"]]
        ]).action, .busy(status: "Reading README.md"))
        XCTAssertEqual(try antigravityPayload("PreToolUse", [
            "toolCall": ["id": "call-6", "name": "search_web", "args": ["query": "swift"]]
        ]).action, .busy(status: "Searching the web"))
        XCTAssertEqual(try antigravityPayload("PreToolUse", [
            "toolCall": ["id": "call-7", "name": "invoke_subagent", "args": [:]]
        ]).action, .busy(status: "Delegating work"))
        XCTAssertEqual(try antigravityPayload("PostInvocation").action, .busy(status: "Thinking"))
        XCTAssertEqual(try antigravityPayload("Stop").action, .idle)
        XCTAssertEqual(try antigravityPayload("SessionStart").action, .ignore)
    }

    func testAnAntigravityQuestionNeedsYou() throws {
        XCTAssertEqual(try antigravityPayload("PreToolUse", [
            "toolCall": ["id": "call-q", "name": "ask_question", "args": [:]]
        ]).action, .attention(message: "Has a question for you"))
        guard case .busy = try antigravityPayload("PostToolUse", [
            "toolCall": ["id": "call-q", "name": "ask_question", "args": [:]]
        ]).action else {
            return XCTFail("an answered Antigravity question should resume as busy")
        }
    }

    func testAPermissionPromptNotificationNeedsYou() throws {
        XCTAssertEqual(try action([
            "hook_event_name": "Notification",
            "notification_type": "permission_prompt",
            "message": "Claude needs your permission to use Bash"
        ]), .attention(message: "Claude needs your permission to use Bash"))
    }

    /// The idle reminder fires after a turn has already ended; the agent is not
    /// blocked on anything, so it must not light the notch.
    func testTheIdleReminderIsNotAWait() throws {
        XCTAssertEqual(try action([
            "hook_event_name": "Notification",
            "notification_type": "idle_prompt",
            "message": "Claude is waiting for your input"
        ]), .ignore)
    }

    /// Builds that do not label their notifications.
    func testAnUnlabelledNotificationIsReadFromItsMessage() throws {
        XCTAssertEqual(try action([
            "hook_event_name": "Notification",
            "message": "Claude needs your permission to use Edit"
        ]), .attention(message: "Claude needs your permission to use Edit"))
        XCTAssertEqual(try action([
            "hook_event_name": "Notification",
            "message": "Claude is waiting for your input"
        ]), .ignore)
    }

    func testAQuestionOrAPlanNeedsYou() throws {
        XCTAssertEqual(
            try action(["hook_event_name": "PreToolUse", "tool_name": "AskUserQuestion", "tool_input": [:]]),
            .attention(message: "Has a question for you")
        )
        XCTAssertEqual(
            try action(["hook_event_name": "PreToolUse", "tool_name": "ExitPlanMode", "tool_input": [:]]),
            .attention(message: "Plan ready for review")
        )
    }

    /// Once the question has been answered the tool finishes, and the agent is
    /// working again.
    func testAnAnsweredQuestionIsWorkAgain() throws {
        guard case .busy = try action([
            "hook_event_name": "PostToolUse", "tool_name": "AskUserQuestion", "tool_input": [:]
        ]) else { return XCTFail("an answered question should read as work") }
    }

    func testClaudeFileToolsNameTheFile() throws {
        XCTAssertEqual(try action([
            "hook_event_name": "PreToolUse",
            "tool_name": "Edit",
            "tool_input": ["file_path": "/repo/Views/PeekView.swift"]
        ]), .busy(status: "Editing PeekView.swift"))
        XCTAssertEqual(try action([
            "hook_event_name": "PreToolUse",
            "tool_name": "Read",
            "tool_input": ["file_path": "/repo/README.md"]
        ]), .busy(status: "Reading README.md"))
    }

    func testTheAttentionFlagParses() {
        guard case .command(.attention(let kind, let message)) = AgentSignalCommand.parse(
            ["bondex", "--agent-attention", "antigravity", "Approve", "the", "edit"]
        ) else { return XCTFail("--agent-attention should parse") }
        XCTAssertEqual(kind, .antigravity)
        XCTAssertEqual(message, "Approve the edit")
    }

    // MARK: Gemini CLI, Codex & Cursor

    func testGeminiCLIHooksMapToBusyAttentionAndIdle() throws {
        XCTAssertEqual(try action(["hook_event_name": "BeforeAgent"]), .busy(status: "Thinking"))
        XCTAssertEqual(try action([
            "hook_event_name": "BeforeTool",
            "tool_name": "run_shell_command",
            "tool_input": ["command": "swift test"]
        ]), .busy(status: "Running swift test"))
        XCTAssertEqual(try action([
            "hook_event_name": "AfterTool",
            "tool_name": "replace",
            "tool_input": ["file_path": "/repo/Settings.swift"]
        ]), .busy(status: "Editing Settings.swift"))
        XCTAssertEqual(try action([
            "hook_event_name": "BeforeTool",
            "tool_name": "ask_user",
            "tool_input": [:]
        ]), .attention(message: "Has a question for you"))
        XCTAssertEqual(try action([
            "hook_event_name": "Notification",
            "notification_type": "ToolPermission",
            "message": "Tool Shell requires execution",
            "details": ["type": "exec", "command": "rm -rf build"]
        ]), .attention(message: "Approve: Running rm -rf build"))
        XCTAssertEqual(try action(["hook_event_name": "AfterAgent"]), .idle)
    }

    func testCodexAndCursorToolsMapCleanly() throws {
        XCTAssertEqual(try action([
            "hook_event_name": "PreToolUse",
            "tool_name": "exec_command",
            "tool_input": ["cmd": "git status"]
        ]), .busy(status: "Running git status"))
        XCTAssertEqual(try action(["hook_event_name": "Interrupt"]), .idle)
        XCTAssertEqual(try action([
            "hook_event_name": "preToolUse",
            "tool_name": "StrReplace",
            "tool_input": ["path": "/repo/NotchBar.tsx"]
        ]), .busy(status: "Editing NotchBar.tsx"))
        XCTAssertEqual(try action([
            "hook_event_name": "preToolUse",
            "tool_name": "AskQuestion",
            "tool_input": [:]
        ]), .attention(message: "Has a question for you"))
        XCTAssertEqual(try action([
            "hook_event_name": "PreToolUse",
            "tool_name": "call_mcp_tool",
            "tool_input": ["ToolName": "list_tables"]
        ]), .busy(status: "Using list tables"))
    }
}

final class AgentAttentionSignalTests: XCTestCase {

    /// A made-up name: this writes to the live signal directory.
    private let agent = AgentKind(name: "bondex-test-attention")!

    override func tearDown() {
        try? AgentActivityService.markIdle(agent)
        super.tearDown()
    }

    func testAWaitRoundTripsAndTheNextBusyClearsIt() throws {
        try AgentActivityService.markNeedsAttention(agent, message: "Approve: Running swift test")
        let waiting = try XCTUnwrap(AgentActivityService.readSignal(for: agent))
        XCTAssertTrue(waiting.needsAttention)
        XCTAssertEqual(waiting.status, "Approve: Running swift test")

        try AgentActivityService.markBusy(agent, status: "Running swift test")
        let working = try XCTUnwrap(AgentActivityService.readSignal(for: agent))
        XCTAssertFalse(working.needsAttention)
    }

    /// A busy status can never pose as a wait, whatever it contains.
    func testABusyStatusCannotMarkAWait() throws {
        try AgentActivityService.markBusy(agent, status: "Editing\nattention")
        XCTAssertFalse(try XCTUnwrap(AgentActivityService.readSignal(for: agent)).needsAttention)
    }

    /// Waiting is exactly when no heartbeat arrives, so the ordinary 90-second
    /// backstop would drop the agent the moment it most needs to be seen.
    func testAWaitOutlivesTheWorkingBackstop() {
        let now = Date()
        let tenMinutesAgo = now.addingTimeInterval(-600)
        XCTAssertTrue(AgentActivityService.isFresh((tenMinutesAgo, nil, true), at: now))
        XCTAssertFalse(AgentActivityService.isFresh((tenMinutesAgo, nil, false), at: now))
        XCTAssertFalse(AgentActivityService.isFresh(
            (now.addingTimeInterval(-AgentActivityService.attentionStaleAfter - 1), nil, true),
            at: now
        ))
    }
}

@MainActor
final class AgentAttentionPeekTests: XCTestCase {

    private var suite: String!
    private var defaults: UserDefaults!

    override func setUp() async throws {
        suite = "com.bondex.notch.tests.attention.\(UUID().uuidString)"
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

    /// A running focus timer outranks an agent that is merely working — but
    /// not one that is stuck waiting for you.
    func testAWaitingAgentOutranksTheFocusTimer() throws {
        let notch = try model()
        notch.hasFocusTimer = true
        notch.hasLiveActivity = true
        notch.workingAgentCount = 1
        XCTAssertEqual(notch.peekContent, .focus)

        notch.attentionAgentCount = 1
        XCTAssertEqual(notch.peekContent, .agent(agents: 1, needsAttention: true))
    }

    func testAWaitingAgentStillYieldsToHardwareFeedback() throws {
        let notch = try model()
        notch.workingAgentCount = 1
        notch.attentionAgentCount = 1
        notch.show(systemHUD: SystemHUDPresentation(kind: .volume, level: 0.5))
        XCTAssertEqual(notch.peekContent, .systemHUD)
    }
}
