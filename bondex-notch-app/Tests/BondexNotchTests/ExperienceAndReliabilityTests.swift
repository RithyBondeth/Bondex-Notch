import AppKit
import XCTest
@testable import BondexNotch

// MARK: - Fullscreen Detection

final class FullscreenDetectorTests: XCTestCase {

    private let display = FullscreenDetector.DisplaySnapshot(
        id: 1,
        cgBounds: CGRect(x: 0, y: 0, width: 1512, height: 982),
        screenFrame: CGRect(x: 0, y: 0, width: 1512, height: 982),
        visibleFrame: CGRect(x: 0, y: 0, width: 1512, height: 950),
        hasHardwareNotch: true
    )

    func testNormalWindowDoesNotTriggerFullscreen() {
        let windows = [
            FullscreenDetector.WindowSnapshot(
                windowID: 10,
                ownerPID: 500,
                layer: 0,
                alpha: 1,
                bounds: CGRect(x: 100, y: 100, width: 1200, height: 700)
            )
        ]
        XCTAssertFalse(
            FullscreenDetector.isFullscreen(
                display: display,
                windows: windows,
                frontmostPID: 500,
                ownPID: 999,
                menuBarHiddenByApp: false
            )
        )
    }

    func testBorderlessGameOrVideoOverlayTriggersFullscreen() {
        let windows = [
            FullscreenDetector.WindowSnapshot(
                windowID: 20,
                ownerPID: 600,
                layer: 25,
                alpha: 1,
                bounds: CGRect(x: 0, y: 0, width: 1512, height: 982)
            )
        ]
        XCTAssertTrue(
            FullscreenDetector.isFullscreen(
                display: display,
                windows: windows,
                frontmostPID: 600,
                ownPID: 999,
                menuBarHiddenByApp: false
            )
        )
    }

    func testMacOSDraggingWindowLayerIsIgnored() {
        let windows = [
            FullscreenDetector.WindowSnapshot(
                windowID: 21,
                ownerPID: 600,
                layer: FullscreenDetector.draggingWindowLayer,
                alpha: 1,
                bounds: CGRect(x: 0, y: 0, width: 1512, height: 982)
            )
        ]
        XCTAssertFalse(
            FullscreenDetector.isFullscreen(
                display: display,
                windows: windows,
                frontmostPID: 600,
                ownPID: 999,
                menuBarHiddenByApp: false
            )
        )
    }

    func testOwnProcessWindowIsNeverTreatedAsFullscreen() {
        let windows = [
            FullscreenDetector.WindowSnapshot(
                windowID: 22,
                ownerPID: 999,
                layer: 25,
                alpha: 1,
                bounds: CGRect(x: 0, y: 0, width: 1512, height: 982)
            )
        ]
        XCTAssertFalse(
            FullscreenDetector.isFullscreen(
                display: display,
                windows: windows,
                frontmostPID: 999,
                ownPID: 999,
                menuBarHiddenByApp: true
            )
        )
    }

    func testNativeFullscreenSpaceWithHiddenMenuBarTriggersFullscreen() {
        let fullscreenDisplay = FullscreenDetector.DisplaySnapshot(
            id: 1,
            cgBounds: CGRect(x: 0, y: 0, width: 1512, height: 982),
            screenFrame: CGRect(x: 0, y: 0, width: 1512, height: 982),
            visibleFrame: CGRect(x: 0, y: 0, width: 1512, height: 982),
            hasHardwareNotch: true
        )
        let windows = [
            FullscreenDetector.WindowSnapshot(
                windowID: 30,
                ownerPID: 700,
                layer: 0,
                alpha: 1,
                bounds: CGRect(x: 0, y: 0, width: 1512, height: 982)
            )
        ]
        XCTAssertTrue(
            FullscreenDetector.isFullscreen(
                display: fullscreenDisplay,
                windows: windows,
                frontmostPID: 700,
                ownPID: 999,
                menuBarHiddenByApp: true
            )
        )
    }

    func testZoomedWindowUnderNormalMenuBarDoesNotTriggerFullscreen() {
        let windows = [
            FullscreenDetector.WindowSnapshot(
                windowID: 31,
                ownerPID: 700,
                layer: 0,
                alpha: 1,
                bounds: CGRect(x: 0, y: 0, width: 1512, height: 982)
            )
        ]
        XCTAssertFalse(
            FullscreenDetector.isFullscreen(
                display: display,
                windows: windows,
                frontmostPID: 700,
                ownPID: 999,
                menuBarHiddenByApp: false
            )
        )
    }
}

// MARK: - Trackpad & Scroll Gestures

final class NotchGestureInterpreterTests: XCTestCase {

    func testSwipeDownOnCollapsedExpandsOncePerGesture() {
        var gesture = NotchGestureInterpreter()

        XCTAssertNil(gesture.process(
            deltaX: 0, deltaY: 6, timestamp: 1.0,
            began: true, ended: false, isMomentum: false, isPrecise: true, hasPhase: true,
            allowVertical: true, allowHorizontal: false, isExpanded: false
        ))

        let action = gesture.process(
            deltaX: 0, deltaY: 16, timestamp: 1.02,
            began: false, ended: false, isMomentum: false, isPrecise: true, hasPhase: true,
            allowVertical: true, allowHorizontal: false, isExpanded: false
        )
        XCTAssertEqual(action, .expand)

        // Further movement in the same gesture must not re-fire.
        XCTAssertNil(gesture.process(
            deltaX: 0, deltaY: 30, timestamp: 1.04,
            began: false, ended: false, isMomentum: false, isPrecise: true, hasPhase: true,
            allowVertical: true, allowHorizontal: false, isExpanded: true
        ))
    }

    func testSwipeUpOnExpandedCollapses() {
        var gesture = NotchGestureInterpreter()

        XCTAssertNil(gesture.process(
            deltaX: 0, deltaY: -8, timestamp: 2.0,
            began: true, ended: false, isMomentum: false, isPrecise: true, hasPhase: true,
            allowVertical: true, allowHorizontal: true, isExpanded: true
        ))

        let action = gesture.process(
            deltaX: 0, deltaY: -15, timestamp: 2.02,
            began: false, ended: false, isMomentum: false, isPrecise: true, hasPhase: true,
            allowVertical: true, allowHorizontal: true, isExpanded: true
        )
        XCTAssertEqual(action, .collapse)
    }

    func testHorizontalSwipeSwitchesTabsAndNeverDoubleFires() {
        var gesture = NotchGestureInterpreter()

        XCTAssertNil(gesture.process(
            deltaX: -10, deltaY: 0, timestamp: 3.0,
            began: true, ended: false, isMomentum: false, isPrecise: true, hasPhase: true,
            allowVertical: true, allowHorizontal: true, isExpanded: true
        ))

        let next = gesture.process(
            deltaX: -36, deltaY: 0, timestamp: 3.02,
            began: false, ended: false, isMomentum: false, isPrecise: true, hasPhase: true,
            allowVertical: true, allowHorizontal: true, isExpanded: true
        )
        XCTAssertEqual(next, .nextTab)

        // Continuing the swipe must not advance another tab.
        XCTAssertNil(gesture.process(
            deltaX: -60, deltaY: 0, timestamp: 3.04,
            began: false, ended: false, isMomentum: false, isPrecise: true, hasPhase: true,
            allowVertical: true, allowHorizontal: true, isExpanded: true
        ))
    }

    func testHorizontalSwipeOnMediaPeekSkipsTracks() {
        var gesture = NotchGestureInterpreter()

        XCTAssertNil(gesture.process(
            deltaX: 12, deltaY: 0, timestamp: 4.0,
            began: true, ended: false, isMomentum: false, isPrecise: true, hasPhase: true,
            allowVertical: true, allowHorizontal: true, horizontalTargetsMedia: true, isExpanded: false
        ))

        let prev = gesture.process(
            deltaX: 36, deltaY: 0, timestamp: 4.02,
            began: false, ended: false, isMomentum: false, isPrecise: true, hasPhase: true,
            allowVertical: true, allowHorizontal: true, horizontalTargetsMedia: true, isExpanded: false
        )
        XCTAssertEqual(prev, .previousTrack)
    }

    func testQuickFlickCompletesViaMomentumForOpen() {
        var gesture = NotchGestureInterpreter()

        XCTAssertNil(gesture.process(
            deltaX: 0, deltaY: 10, timestamp: 5.0,
            began: true, ended: false, isMomentum: false, isPrecise: true, hasPhase: true,
            allowVertical: true, allowHorizontal: false, isExpanded: false
        ))
        XCTAssertNil(gesture.process(
            deltaX: 0, deltaY: 0, timestamp: 5.02,
            began: false, ended: true, isMomentum: false, isPrecise: true, hasPhase: true,
            allowVertical: true, allowHorizontal: false, isExpanded: false
        ))

        let momentumAction = gesture.process(
            deltaX: 0, deltaY: 12, timestamp: 5.04,
            began: false, ended: false, isMomentum: true, isPrecise: true, hasPhase: false,
            allowVertical: true, allowHorizontal: false, isExpanded: false
        )
        XCTAssertEqual(momentumAction, .expand)
    }
}

// MARK: - Scroll-to-Adjust Sliders

final class SliderScrollInterpreterTests: XCTestCase {

    func testDiscreteMouseWheelMovesInPredictableStepsAndClamps() {
        var interpreter = SliderScrollInterpreter()

        let up = interpreter.handle(
            phase: .none, dx: 0, dy: 1, isPrecise: false, inverted: false,
            timestamp: 1.0, current: 0.5
        )
        XCTAssertEqual(up, .update(0.55))

        let clampedTop = interpreter.handle(
            phase: .none, dx: 0, dy: 1, isPrecise: false, inverted: false,
            timestamp: 1.1, current: 0.98
        )
        XCTAssertEqual(clampedTop, .update(1.0))

        let clampedBottom = interpreter.handle(
            phase: .none, dx: 0, dy: -1, isPrecise: false, inverted: false,
            timestamp: 1.2, current: 0.02
        )
        XCTAssertEqual(clampedBottom, .update(0.0))
    }

    func testTrackpadGestureTracksContinuouslyAndSwallowsMomentum() {
        var interpreter = SliderScrollInterpreter()

        let start = interpreter.handle(
            phase: .began, dx: 0, dy: -20, isPrecise: true, inverted: true,
            timestamp: 2.0, current: 0.5
        )
        if case let .update(value) = start {
            XCTAssertEqual(value, 0.6, accuracy: 0.0001)
        } else {
            XCTFail("Expected .update")
        }

        let moved = interpreter.handle(
            phase: .changed, dx: 0, dy: -20, isPrecise: true, inverted: true,
            timestamp: 2.02, current: 0.5 // stale external sample must not pull back
        )
        if case let .update(value) = moved {
            XCTAssertEqual(value, 0.7, accuracy: 0.0001)
        } else {
            XCTFail("Expected .update")
        }

        let ended = interpreter.handle(
            phase: .ended, dx: 0, dy: 0, isPrecise: true, inverted: true,
            timestamp: 2.04, current: 0.7
        )
        XCTAssertEqual(ended, .hold)

        let momentum = interpreter.handle(
            phase: .momentum, dx: 0, dy: -15, isPrecise: true, inverted: true,
            timestamp: 2.06, current: 0.7
        )
        XCTAssertEqual(momentum, .hold)
    }
}

// MARK: - Pinning, Fullscreen Suppression, Settings Backup & Media Smoothness

@MainActor
final class ExperienceUpgradeTests: XCTestCase {

    private var suite: String!
    private var defaults: UserDefaults!

    override func setUp() async throws {
        suite = "com.bondex.notch.tests.experience.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suite)
    }

    func testLockedOpenPanelSurvivesOutsideClicksUntilUnpinnedOrCollapsed() throws {
        let store = SettingsStore(defaults: defaults)
        let notch = NotchViewModel(
            settings: store,
            events: EventCenter(),
            screen: try XCTUnwrap(NSScreen.main)
        )

        notch.toggleLockOpen()
        XCTAssertTrue(notch.isLockedOpen)
        XCTAssertEqual(notch.state, .expanded)

        // Clicking elsewhere while locked open must keep the panel visible.
        notch.clickedOutside()
        XCTAssertEqual(notch.state, .expanded)

        // Explicitly closing releases the lock.
        notch.collapse()
        XCTAssertFalse(notch.isLockedOpen)
        XCTAssertNotEqual(notch.state, .expanded)
    }

    func testOverlayInteractionHoldsPanelOpenDuringOutsideClicks() throws {
        let store = SettingsStore(defaults: defaults)
        let notch = NotchViewModel(
            settings: store,
            events: EventCenter(),
            screen: try XCTUnwrap(NSScreen.main)
        )

        notch.panelTapped()
        notch.setHoldsOpenForOverlay(true)
        notch.clickedOutside()
        XCTAssertEqual(notch.state, .expanded)

        notch.setHoldsOpenForOverlay(false)
        notch.clickedOutside()
        XCTAssertNotEqual(notch.state, .expanded)
    }

    func testFullscreenSuppressesHoverAndSystemHUDWhenEnabled() throws {
        let store = SettingsStore(defaults: defaults)
        store.preferences.hideInFullscreen = true
        store.preferences.hoverDelay = 0
        let notch = NotchViewModel(
            settings: store,
            events: EventCenter(),
            screen: try XCTUnwrap(NSScreen.main)
        )

        notch.setFullscreen(true)
        XCTAssertTrue(notch.isHiddenInFullscreen)

        let topCenter = CGPoint(
            x: notch.geometry.screenFrame.midX,
            y: notch.geometry.screenFrame.maxY
        )
        notch.pointerMoved(to: topCenter)
        XCTAssertEqual(notch.state, .collapsed)
        XCTAssertFalse(notch.isHoveringTrigger)

        notch.show(systemHUD: .init(kind: .volume, level: 0.7))
        XCTAssertNil(notch.systemHUD)

        // Leaving fullscreen restores normal behaviour.
        notch.setFullscreen(false)
        XCTAssertFalse(notch.isHiddenInFullscreen)
        notch.show(systemHUD: .init(kind: .volume, level: 0.7))
        XCTAssertNotNil(notch.systemHUD)
    }

    func testSettingsExportAndImportRoundTripsAndRejectsGarbage() throws {
        let source = SettingsStore(defaults: defaults)
        source.preferences.accent = .sunset
        source.preferences.panelWidth = 600
        source.preferences.hideInFullscreen = false
        source.preferences.gesturesEnabled = false

        let exported = try source.exportPreferencesJSON()

        let targetSuite = "com.bondex.notch.tests.import.\(UUID().uuidString)"
        let targetDefaults = try XCTUnwrap(UserDefaults(suiteName: targetSuite))
        defer { targetDefaults.removePersistentDomain(forName: targetSuite) }
        let target = SettingsStore(defaults: targetDefaults)

        XCTAssertTrue(target.importPreferencesJSON(exported))
        XCTAssertEqual(target.preferences.accent, .sunset)
        XCTAssertEqual(target.preferences.panelWidth, 600, accuracy: 0.001)
        XCTAssertFalse(target.preferences.hideInFullscreen)
        XCTAssertFalse(target.preferences.gesturesEnabled)
        XCTAssertTrue(target.preferences.hasCompletedOnboarding)

        XCTAssertFalse(target.importPreferencesJSON(Data("not valid json".utf8)))
    }

    func testOptimisticPlayPauseAndTrackGapGracePolicy() {
        let service = NowPlayingService(events: EventCenter())
        let sample = NowPlaying(
            source: .spotify,
            title: "Starboy",
            artist: "The Weeknd",
            album: "Starboy",
            isPlaying: true,
            duration: 230,
            position: 45,
            artwork: nil
        )
        service.seedForPreview(sample)

        service.playPause()
        XCTAssertEqual(service.nowPlaying?.isPlaying, false)
        service.playPause()
        XCTAssertEqual(service.nowPlaying?.isPlaying, true)

        // Track-change gap policy: hold only when previously playing and source app is still running.
        XCTAssertTrue(NowPlayingService.shouldHoldThroughGap(
            previous: sample,
            next: nil,
            sourceStillRunning: true
        ))
        XCTAssertFalse(NowPlayingService.shouldHoldThroughGap(
            previous: sample,
            next: nil,
            sourceStillRunning: false
        ))
        var paused = sample
        paused.isPlaying = false
        XCTAssertFalse(NowPlayingService.shouldHoldThroughGap(
            previous: paused,
            next: nil,
            sourceStillRunning: true
        ))
    }

    func testPixelAlignmentSnapsToBackingScale() {
        let rect = CGRect(x: 100.3, y: 200.7, width: 520.2, height: 300.6)
        let retina = NotchWindowController.pixelAligned(rect, scale: 2.0)
        XCTAssertEqual(retina.minX, 100.5, accuracy: 0.0001)
        XCTAssertEqual(retina.minY, 200.5, accuracy: 0.0001)
        XCTAssertEqual(retina.maxX, 620.5, accuracy: 0.0001)
        XCTAssertEqual(retina.maxY, 501.5, accuracy: 0.0001)

        let standard = NotchWindowController.pixelAligned(rect, scale: 1.0)
        XCTAssertEqual(standard.minX, 100.0, accuracy: 0.0001)
        XCTAssertEqual(standard.minY, 201.0, accuracy: 0.0001)
    }
}
