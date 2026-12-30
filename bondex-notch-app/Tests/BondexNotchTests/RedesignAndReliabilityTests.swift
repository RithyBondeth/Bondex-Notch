import AppKit
import SwiftUI
import XCTest
@testable import BondexNotch

final class NotchShapeAndGeometryTests: XCTestCase {

    func testAttachedNotchShapeStaysWithinBoundsEvenWithExtremeRadii() {
        let rect = CGRect(x: 0, y: 0, width: 320, height: 32)
        // Flare (20) + Bottom (38) exceeds height (32): must clamp cleanly
        // without backtracking or producing out-of-bounds geometry.
        let path = NotchShape(flareRadius: 20, bottomRadius: 38, isFloatingCapsule: false)
            .path(in: rect)

        XCTAssertFalse(path.isEmpty)
        let bounds = path.boundingRect
        XCTAssertGreaterThanOrEqual(bounds.minX, rect.minX - 0.5)
        XCTAssertGreaterThanOrEqual(bounds.minY, rect.minY - 0.5)
        XCTAssertLessThanOrEqual(bounds.maxX, rect.maxX + 0.5)
        XCTAssertLessThanOrEqual(bounds.maxY, rect.maxY + 0.5)
    }

    func testFloatingCapsuleShapeProducesBoundedContinuousPill() {
        let rect = CGRect(x: 0, y: 0, width: 240, height: 32)
        let path = NotchShape(flareRadius: 0, bottomRadius: 16, isFloatingCapsule: true)
            .path(in: rect)

        XCTAssertFalse(path.isEmpty)
        XCTAssertEqual(path.boundingRect.width, rect.width, accuracy: 0.5)
        XCTAssertEqual(path.boundingRect.height, rect.height, accuracy: 0.5)
    }

    func testFloatingIslandGeometryShiftsHitRectAndPreservesTopEdgeHover() {
        let screenFrame = CGRect(x: 0, y: 0, width: 1920, height: 1080)
        let floating = NotchGeometry(
            notchSize: CGSize(width: 190, height: 32),
            hasHardwareNotch: false,
            screenFrame: screenFrame,
            topInset: NotchGeometry.floatingTopInset
        )

        XCTAssertTrue(floating.isFloatingCapsule)
        let hit = floating.hitRect(for: .collapsed)
        XCTAssertEqual(
            hit.maxY,
            floating.windowSize.height - NotchGeometry.floatingTopInset,
            accuracy: 0.01
        )

        // Throwing the cursor to the very top pixel of the display must still
        // trigger hover even when the capsule floats below the top edge.
        let topPixel = CGPoint(x: screenFrame.midX, y: screenFrame.maxY)
        XCTAssertTrue(NotchGeometry.pointer(topPixel, isIn: floating.hoverRect(for: .collapsed)))
    }

    func testHardwareNotchNeverFloatsEvenWhenTopInsetRequested() {
        let notched = NotchGeometry(
            notchSize: CGSize(width: 185, height: 32),
            hasHardwareNotch: true,
            screenFrame: CGRect(x: 0, y: 0, width: 1512, height: 982),
            topInset: NotchGeometry.floatingTopInset
        )
        XCTAssertFalse(notched.isFloatingCapsule)
        XCTAssertEqual(notched.topInset, 0)
    }

    func testCameraFitCalibrationClampsOffsetsAndEnforcesFloors() {
        let base = CGSize(width: 185, height: 32)
        let nudged = NotchGeometry.calibrateCameraFit(baseSize: base, widthOffset: 4, heightOffset: -2)
        XCTAssertEqual(nudged.width, 189, accuracy: 0.01)
        XCTAssertEqual(nudged.height, 30, accuracy: 0.01)

        let clampedHigh = NotchGeometry.calibrateCameraFit(baseSize: base, widthOffset: 100, heightOffset: 50)
        XCTAssertEqual(clampedHigh.width, 185 + 16, accuracy: 0.01)
        XCTAssertEqual(clampedHigh.height, 32 + 4, accuracy: 0.01)

        let floor = NotchGeometry.calibrateCameraFit(
            baseSize: CGSize(width: 124, height: 25),
            widthOffset: -16,
            heightOffset: -4
        )
        XCTAssertEqual(floor.width, 120, accuracy: 0.01)
        XCTAssertEqual(floor.height, 24, accuracy: 0.01)
    }
}

final class MissionControlAndFullscreenReliabilityTests: XCTestCase {

    private let display = FullscreenDetector.DisplaySnapshot(
        id: 1,
        cgBounds: CGRect(x: 0, y: 0, width: 1512, height: 982),
        screenFrame: CGRect(x: 0, y: 0, width: 1512, height: 982),
        visibleFrame: CGRect(x: 0, y: 0, width: 1512, height: 950),
        hasHardwareNotch: true
    )

    func testNormalDesktopDockLayer20DoesNotTriggerMissionControlOrFullscreen() {
        let dockBacking = FullscreenDetector.WindowSnapshot(
            windowID: 10,
            ownerPID: 500,
            ownerName: "Dock",
            layer: 20,
            alpha: 1,
            bounds: display.cgBounds
        )

        XCTAssertFalse(FullscreenDetector.isMissionControlActive(display: display, windows: [dockBacking]))
        XCTAssertFalse(
            FullscreenDetector.isFullscreen(
                display: display,
                windows: [dockBacking],
                frontmostPID: 500,
                ownPID: 999,
                menuBarHiddenByApp: false
            ),
            "Dock's persistent layer-20 desktop backing must never falsely count as fullscreen"
        )
    }

    func testDockLayer18OverviewDetectsMissionControl() {
        let spacesBar = FullscreenDetector.WindowSnapshot(
            windowID: 42,
            ownerPID: 500,
            ownerName: "Dock",
            layer: FullscreenDetector.missionControlWindowLayer,
            alpha: 1,
            bounds: CGRect(x: 0, y: 0, width: 1512, height: 140)
        )

        XCTAssertTrue(FullscreenDetector.isMissionControlActive(display: display, windows: [spacesBar]))
    }

    func testInvisibleOrNarrowDockLayer18WindowIsIgnored() {
        let hidden = FullscreenDetector.WindowSnapshot(
            windowID: 43,
            ownerPID: 500,
            ownerName: "Dock",
            layer: FullscreenDetector.missionControlWindowLayer,
            alpha: 0,
            bounds: display.cgBounds
        )
        let narrow = FullscreenDetector.WindowSnapshot(
            windowID: 44,
            ownerPID: 500,
            ownerName: "Dock",
            layer: FullscreenDetector.missionControlWindowLayer,
            alpha: 1,
            bounds: CGRect(x: 0, y: 200, width: 200, height: 500)
        )

        XCTAssertFalse(FullscreenDetector.isMissionControlActive(display: display, windows: [hidden, narrow]))
    }
}

final class MetricsSparklineHistoryTests: XCTestCase {

    func testAppendingHistoryRespectsCapacityAndSanitizesInvalidValues() {
        var samples: [Double] = []
        for i in 1...30 {
            samples = SystemMetricsService.appendingHistory(samples, value: Double(i), capacity: 24)
        }
        XCTAssertEqual(samples.count, 24)
        XCTAssertEqual(samples.first, 7)
        XCTAssertEqual(samples.last, 30)

        samples = SystemMetricsService.appendingHistory(samples, value: .nan, capacity: 24)
        XCTAssertEqual(samples.last, 0)
        samples = SystemMetricsService.appendingHistory(samples, value: -12, capacity: 24)
        XCTAssertEqual(samples.last, 0)
    }
}

@MainActor
final class RedesignPreferencesAndViewModelTests: XCTestCase {

    private var suite: String!
    private var defaults: UserDefaults!

    override func setUp() async throws {
        suite = "com.bondex.notch.tests.redesign.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suite)
    }

    func testNewAppearanceAndReliabilityPreferencesRoundTripAndReset() throws {
        let store = SettingsStore(defaults: defaults)
        store.preferences.panelStyle = .glass
        store.preferences.notchSilhouette = .floatingIsland
        store.preferences.cameraFitWidthOffset = 6
        store.preferences.cameraFitHeightOffset = -2
        store.preferences.hapticsEnabled = false
        store.preferences.hideInMissionControl = false

        let json = try store.exportPreferencesJSON()
        let decoded = try XCTUnwrap(SettingsStore.decode(json))
        XCTAssertEqual(decoded.panelStyle, .glass)
        XCTAssertEqual(decoded.notchSilhouette, .floatingIsland)
        XCTAssertEqual(decoded.cameraFitWidthOffset, 6)
        XCTAssertEqual(decoded.cameraFitHeightOffset, -2)
        XCTAssertFalse(decoded.hapticsEnabled)
        XCTAssertFalse(decoded.hideInMissionControl)

        store.resetAppearance()
        XCTAssertEqual(store.preferences.panelStyle, .gradient)
        XCTAssertEqual(store.preferences.notchSilhouette, .attached)
        XCTAssertEqual(store.preferences.cameraFitWidthOffset, 0)
        XCTAssertEqual(store.preferences.cameraFitHeightOffset, 0)
        XCTAssertTrue(store.preferences.hapticsEnabled)
    }

    func testMissionControlConcealmentSuppressesHoverAndHUD() throws {
        let store = SettingsStore(defaults: defaults)
        store.preferences.hoverDelay = 0
        let notch = NotchViewModel(
            settings: store,
            events: EventCenter(),
            screen: try XCTUnwrap(NSScreen.main)
        )

        notch.setMissionControl(true)
        XCTAssertTrue(notch.isHiddenInMissionControl)
        XCTAssertTrue(notch.isConcealedBySystemOverlay)

        // Hover and HUDs stay suppressed while Mission Control is open.
        let triggerCenter = CGPoint(
            x: notch.geometry.screenFrame.midX,
            y: notch.geometry.screenFrame.maxY - 2
        )
        notch.pointerMoved(to: triggerCenter)
        XCTAssertNotEqual(notch.state, .expanded)

        notch.show(systemHUD: .init(kind: .volume, level: 0.5))
        XCTAssertNil(notch.systemHUD)

        notch.setMissionControl(false)
        XCTAssertFalse(notch.isHiddenInMissionControl)
        XCTAssertFalse(notch.isConcealedBySystemOverlay)
    }

    func testUserCanChooseActiveCompactNotchAcrossConcurrentLiveActivities() throws {
        let store = SettingsStore(defaults: defaults)
        store.preferences.buddyEnabled = true
        store.preferences.buddyNudgesInNotch = true
        store.preferences.agentActivityEnabled = true
        store.preferences.peekWhilePlaying = true
        let notch = NotchViewModel(
            settings: store,
            events: EventCenter(),
            screen: try XCTUnwrap(NSScreen.main)
        )

        notch.hasLiveActivity = true
        notch.workingAgentCount = 2
        notch.buddyNeedsBreak = true

        XCTAssertEqual(notch.activeLivePeekSources, [.media, .agent, .buddy])
        // Auto priority puts Buddy ahead of Agents and Media.
        XCTAssertEqual(notch.resolvedLivePeekSource, .buddy)
        XCTAssertEqual(notch.peekContent, .buddy)

        // Pin Now Playing in the compact notch without touching Settings.
        notch.selectPreferredPeekSource(.media)
        XCTAssertEqual(notch.preferredPeekSource, .media)
        XCTAssertEqual(notch.resolvedLivePeekSource, .media)
        XCTAssertEqual(notch.peekContent, .media)

        // Transient hardware HUDs still briefly show, while keeping the pin.
        notch.show(systemHUD: .init(kind: .volume, level: 0.6))
        XCTAssertEqual(notch.peekContent, .systemHUD)
        XCTAssertEqual(notch.preferredPeekSource, .media)

        // Urgent "Needs you" agent prompts briefly take precedence, then return
        // right back to the pinned Playing choice once resolved.
        notch.expand()
        notch.collapse()
        XCTAssertEqual(notch.peekContent, .media)

        notch.attentionAgentCount = 1
        XCTAssertEqual(notch.peekContent, .agent(agents: 2, needsAttention: true))
        XCTAssertEqual(notch.preferredPeekSource, .media)
        notch.attentionAgentCount = 0
        XCTAssertEqual(notch.peekContent, .media)

        // Once the pinned activity stops, pin clears automatically back to Auto.
        notch.hasLiveActivity = false
        XCTAssertNil(notch.preferredPeekSource)
        XCTAssertEqual(notch.resolvedLivePeekSource, .buddy)
        XCTAssertEqual(notch.peekContent, .buddy)

        // Selecting an inactive source is ignored cleanly.
        notch.selectPreferredPeekSource(.media)
        XCTAssertNil(notch.preferredPeekSource)

        // Switching to Agents and then resetting manually to Auto works.
        notch.selectPreferredPeekSource(.agent)
        XCTAssertEqual(notch.peekContent, .agent(agents: 2))
        notch.selectPreferredPeekSource(nil)
        XCTAssertNil(notch.preferredPeekSource)
        XCTAssertEqual(notch.peekContent, .buddy)
    }

    func testLocalClickOutsideNotchOverlayDismissesPanelSafely() {
        let hitRect = CGRect(x: 170, y: 360, width: 520, height: 220)

        // Click inside the visible notch area stays open.
        XCTAssertFalse(
            NotchWindowController.shouldDismissForLocalClick(
                isExpanded: true,
                hasActiveModalOrOverlay: false,
                isPanelWindow: true,
                isPanelChildWindow: false,
                isStatusBarWindow: false,
                locationInWindow: CGPoint(x: 400, y: 460),
                panelHitRect: hitRect
            )
        )

        // Click in transparent margin of the notch window closes it.
        XCTAssertTrue(
            NotchWindowController.shouldDismissForLocalClick(
                isExpanded: true,
                hasActiveModalOrOverlay: false,
                isPanelWindow: true,
                isPanelChildWindow: false,
                isStatusBarWindow: false,
                locationInWindow: CGPoint(x: 50, y: 100),
                panelHitRect: hitRect
            )
        )

        // Click in another Bondex window (e.g. Settings) closes the notch.
        XCTAssertTrue(
            NotchWindowController.shouldDismissForLocalClick(
                isExpanded: true,
                hasActiveModalOrOverlay: false,
                isPanelWindow: false,
                isPanelChildWindow: false,
                isStatusBarWindow: false,
                locationInWindow: CGPoint(x: 200, y: 200),
                panelHitRect: hitRect
            )
        )

        // Menu bar status item and attached popovers/modals do not dismiss prematurely.
        XCTAssertFalse(
            NotchWindowController.shouldDismissForLocalClick(
                isExpanded: true,
                hasActiveModalOrOverlay: false,
                isPanelWindow: false,
                isPanelChildWindow: false,
                isStatusBarWindow: true,
                locationInWindow: CGPoint(x: 10, y: 10),
                panelHitRect: hitRect
            )
        )
        XCTAssertFalse(
            NotchWindowController.shouldDismissForLocalClick(
                isExpanded: true,
                hasActiveModalOrOverlay: false,
                isPanelWindow: false,
                isPanelChildWindow: true,
                isStatusBarWindow: false,
                locationInWindow: CGPoint(x: 10, y: 10),
                panelHitRect: hitRect
            )
        )
        XCTAssertFalse(
            NotchWindowController.shouldDismissForLocalClick(
                isExpanded: true,
                hasActiveModalOrOverlay: true,
                isPanelWindow: false,
                isPanelChildWindow: false,
                isStatusBarWindow: false,
                locationInWindow: CGPoint(x: 10, y: 10),
                panelHitRect: hitRect
            )
        )
    }

    func testCollapsingNotchDismissesCommandPaletteAndCameraMirror() throws {
        let environment = AppEnvironment(
            screen: try XCTUnwrap(NSScreen.main),
            defaults: defaults
        )
        environment.activatesServices = false

        environment.presentCommandPalette()
        XCTAssertTrue(environment.notch.state.isExpanded)
        XCTAssertTrue(environment.commandPalette.isPresented)

        environment.notch.clickedOutside()
        XCTAssertFalse(environment.notch.state.isExpanded)
        XCTAssertFalse(environment.commandPalette.isPresented)

        environment.cameraMirror.seedForPreview(presented: true)
        environment.notch.expand()
        XCTAssertTrue(environment.cameraMirror.isPresented)

        environment.notch.clickedOutside()
        XCTAssertFalse(environment.notch.state.isExpanded)
        XCTAssertFalse(environment.cameraMirror.isPresented)
    }

    func testOfficialAgentLogosLoadForEveryKnownAgent() throws {
        for kind in AgentKind.known {
            XCTAssertTrue(
                AgentLogoStore.hasLogo(for: kind),
                "Expected bundled official logo for \(kind.id)"
            )
            XCTAssertNotNil(AgentLogoStore.cgImage(for: kind), kind.id)
        }
        let custom = try XCTUnwrap(AgentKind(name: "custom-unknown-agent"))
        XCTAssertFalse(AgentLogoStore.hasLogo(for: custom))
    }

    func testCursorHookPayloadsParseCamelCaseEventsAndWorkspace() throws {
        let submit = try JSONSerialization.data(withJSONObject: [
            "hook_event_name": "beforeSubmitPrompt",
            "conversation_id": "cur-123",
            "workspace_roots": ["/Users/dev/Bondex-Notch"]
        ])
        let submitPayload = AgentHookInput.parse(from: submit)
        XCTAssertEqual(submitPayload.action, .busy(status: "Thinking"))
        XCTAssertEqual(submitPayload.sessionID, "cur-123")
        XCTAssertEqual(submitPayload.project, "Bondex-Notch")

        let tool = try JSONSerialization.data(withJSONObject: [
            "hook_event_name": "preToolUse",
            "tool_name": "Shell",
            "tool_input": ["command": "swift test"]
        ])
        XCTAssertEqual(AgentHookInput.action(from: tool), .busy(status: "Running swift test"))

        let stop = try JSONSerialization.data(withJSONObject: [
            "hook_event_name": "stop",
            "conversation_id": "cur-123"
        ])
        XCTAssertEqual(AgentHookInput.action(from: stop), .idle)
    }

    func testScrollDownNeverOpensCollapsedOrPeekingNotchOverlay() {
        let hitRect = CGRect(x: 230, y: 548, width: 400, height: 32)

        // Trackpad vertical scroll on the collapsed/peeking notch must not open it.
        let collapsedTrackpad = NotchWindowController.scrollGesturePolicy(
            locationInWindow: CGPoint(x: 430, y: 560),
            panelHitRect: hitRect,
            hasHitView: true,
            isPrecise: true,
            isExpanded: false,
            inHeaderZone: true,
            inScrollView: false,
            inTextOrControl: false,
            canSkipMediaTrack: false
        )
        XCTAssertFalse(collapsedTrackpad.allowVertical)
        XCTAssertFalse(collapsedTrackpad.allowHorizontal)

        // Mouse wheel scrolling never triggers panel gestures even on media peek.
        let mouseWheel = NotchWindowController.scrollGesturePolicy(
            locationInWindow: CGPoint(x: 430, y: 560),
            panelHitRect: hitRect,
            hasHitView: true,
            isPrecise: false,
            isExpanded: false,
            inHeaderZone: true,
            inScrollView: false,
            inTextOrControl: false,
            canSkipMediaTrack: true
        )
        XCTAssertFalse(mouseWheel.allowVertical)
        XCTAssertFalse(mouseWheel.allowHorizontal)

        // Events in the transparent area outside hitRect are always ignored.
        let transparentMargin = NotchWindowController.scrollGesturePolicy(
            locationInWindow: CGPoint(x: 430, y: 200),
            panelHitRect: hitRect,
            hasHitView: false,
            isPrecise: true,
            isExpanded: true,
            inHeaderZone: false,
            inScrollView: false,
            inTextOrControl: false,
            canSkipMediaTrack: false
        )
        XCTAssertFalse(transparentMargin.allowVertical)
        XCTAssertFalse(transparentMargin.allowHorizontal)

        // Precise trackpad swipe sideways on media peek still skips tracks,
        // without enabling vertical open.
        let mediaPeek = NotchWindowController.scrollGesturePolicy(
            locationInWindow: CGPoint(x: 430, y: 560),
            panelHitRect: hitRect,
            hasHitView: true,
            isPrecise: true,
            isExpanded: false,
            inHeaderZone: true,
            inScrollView: false,
            inTextOrControl: false,
            canSkipMediaTrack: true
        )
        XCTAssertFalse(mediaPeek.allowVertical)
        XCTAssertTrue(mediaPeek.allowHorizontal)
        XCTAssertTrue(mediaPeek.horizontalTargetsMedia)

        // While expanded, precise trackpad swipe-up in the header still closes.
        let expandedHeader = NotchWindowController.scrollGesturePolicy(
            locationInWindow: CGPoint(x: 430, y: 560),
            panelHitRect: CGRect(x: 170, y: 220, width: 520, height: 360),
            hasHitView: true,
            isPrecise: true,
            isExpanded: true,
            inHeaderZone: true,
            inScrollView: false,
            inTextOrControl: false,
            canSkipMediaTrack: false
        )
        XCTAssertTrue(expandedHeader.allowVertical)
        XCTAssertTrue(expandedHeader.allowHorizontal)
    }

    func testWindowServerPassthroughIgnoresMouseOutsideVisibleNotch() {
        let notchRect = CGRect(x: 560, y: 1044, width: 400, height: 36)

        // Pointer in apps below the notch passes clicks and scrolls right through.
        XCTAssertTrue(
            NotchWindowController.shouldIgnoreMouseEvents(
                isConcealedByOverlay: false,
                isDropTargeted: false,
                hasActiveModalOrOverlay: false,
                isKeyWindow: false,
                isPointerDragging: false,
                pointer: CGPoint(x: 760, y: 700),
                interactiveRect: notchRect
            )
        )

        // Pointer over the notch/peek strip stays interactive.
        XCTAssertFalse(
            NotchWindowController.shouldIgnoreMouseEvents(
                isConcealedByOverlay: false,
                isDropTargeted: false,
                hasActiveModalOrOverlay: false,
                isKeyWindow: false,
                isPointerDragging: false,
                pointer: CGPoint(x: 760, y: 1060),
                interactiveRect: notchRect
            )
        )

        // Dragging a file from Finder keeps the panel eligible for Shelf drops.
        XCTAssertFalse(
            NotchWindowController.shouldIgnoreMouseEvents(
                isConcealedByOverlay: false,
                isDropTargeted: false,
                hasActiveModalOrOverlay: false,
                isKeyWindow: false,
                isPointerDragging: true,
                pointer: CGPoint(x: 760, y: 700),
                interactiveRect: notchRect
            )
        )

        // Fullscreen / Mission Control concealment always passes through.
        XCTAssertTrue(
            NotchWindowController.shouldIgnoreMouseEvents(
                isConcealedByOverlay: true,
                isDropTargeted: false,
                hasActiveModalOrOverlay: true,
                isKeyWindow: true,
                isPointerDragging: true,
                pointer: CGPoint(x: 760, y: 1060),
                interactiveRect: notchRect
            )
        )
    }

    func testCompactPeekDeduplicatesConcurrentSessionsPerAgentKind() throws {
        let now = Date()
        let older = AgentActivity(
            kind: .antigravity,
            sessionID: "session-a",
            startedAt: now.addingTimeInterval(-140),
            status: "Building app",
            project: "Bondex-Notch"
        )
        let newer = AgentActivity(
            kind: .antigravity,
            sessionID: "session-b",
            startedAt: now.addingTimeInterval(-16),
            status: "Needs your approval",
            project: "Bondex-Buddy",
            needsAttention: true
        )
        let codex = AgentActivity(
            kind: .codex,
            sessionID: "session-c",
            startedAt: now.addingTimeInterval(-45),
            status: "Running tests"
        )
        let openClaude = AgentActivity(
            kind: .claude,
            startedAt: now.addingTimeInterval(-600),
            status: "Open",
            isHookReported: false
        )

        let compact = AgentActivityService.compactPeekActivities(
            from: [newer, older, codex, openClaude]
        )

        // Two Antigravity sessions collapse into one compact entry; Codex gets
        // its own single entry; open-only Claude stays out of the compact peek.
        XCTAssertEqual(compact.map(\.kind), [.antigravity, .codex])
        XCTAssertEqual(compact[0].id, "antigravity")
        XCTAssertNil(compact[0].sessionID)
        XCTAssertTrue(compact[0].needsAttention)
        XCTAssertEqual(compact[0].startedAt, older.startedAt)
        XCTAssertEqual(compact[1].id, "codex")

        // Verify AppEnvironment sizes the compact notch from distinct agent kinds,
        // while keeping all concurrent sessions available for the expanded overlay.
        let environment = AppEnvironment(
            screen: try XCTUnwrap(NSScreen.main),
            defaults: defaults
        )
        environment.activatesServices = false
        environment.agents.seedForPreview([newer, older])

        XCTAssertEqual(environment.agents.active.count, 2)
        XCTAssertEqual(environment.notch.workingAgentCount, 1)
        XCTAssertEqual(environment.notch.attentionAgentCount, 1)
        XCTAssertEqual(environment.notch.peekContent, .agent(agents: 1, needsAttention: true))
    }
}
