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
}
