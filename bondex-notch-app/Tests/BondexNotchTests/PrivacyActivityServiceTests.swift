import XCTest
@testable import BondexNotch

@MainActor
final class PrivacyActivityServiceTests: XCTestCase {

    func testRefreshReportsEachDeviceAndCombinedActivity() {
        var microphone = false
        var camera = false
        let service = PrivacyActivityService(
            readMicrophoneActivity: { microphone },
            readCameraActivity: { camera }
        )

        service.refresh()
        XCTAssertEqual(service.state, PrivacyActivityState())

        microphone = true
        service.refresh()
        XCTAssertEqual(
            service.state,
            PrivacyActivityState(microphoneActive: true, cameraActive: false)
        )
        XCTAssertEqual(service.state.label, "Microphone")

        camera = true
        service.refresh()
        XCTAssertEqual(
            service.state,
            PrivacyActivityState(microphoneActive: true, cameraActive: true)
        )
        XCTAssertEqual(service.state.label, "Camera & Microphone")

        microphone = false
        service.refresh()
        XCTAssertEqual(
            service.state,
            PrivacyActivityState(microphoneActive: false, cameraActive: true)
        )
        XCTAssertEqual(service.state.label, "Camera")
    }

    func testStopClearsActivityImmediately() {
        let service = PrivacyActivityService(
            readMicrophoneActivity: { true },
            readCameraActivity: { true }
        )

        service.refresh()
        XCTAssertTrue(service.state.isActive)

        service.stop()
        XCTAssertEqual(service.state, PrivacyActivityState())
        XCTAssertEqual(service.state.accessibilityValue, "Camera and microphone inactive")
    }

    func testPassiveSystemDaemonsAndOutputTapsDoNotTriggerMicrophoneIndicator() {
        // Passive Hey Siri (`corespeechd`) and Now Playing waveform visualizer
        // (`MediaRemoteUIService`) report input running while no mic hardware runs.
        XCTAssertFalse(PrivacyActivityService.evaluateMicrophoneActivity(
            anyInputDeviceRunning: false,
            capturingProcessBundleIDs: ["com.apple.CoreSpeech", "com.apple.MediaRemoteUIService"]
        ))

        // Even when a duplex Bluetooth/USB headset is active for music playback,
        // passive system daemons alone must not light the orange microphone badge.
        XCTAssertFalse(PrivacyActivityService.evaluateMicrophoneActivity(
            anyInputDeviceRunning: true,
            capturingProcessBundleIDs: ["com.apple.CoreSpeech", "com.apple.MediaRemoteUIService"]
        ))

        // CoreAudio output taps on a regular app with no running input device stay off.
        XCTAssertFalse(PrivacyActivityService.evaluateMicrophoneActivity(
            anyInputDeviceRunning: false,
            capturingProcessBundleIDs: ["us.zoom.xos"]
        ))
    }

    func testRealAppOrCLIRecorderWithRunningInputDeviceTriggersMicrophoneIndicator() {
        XCTAssertTrue(PrivacyActivityService.evaluateMicrophoneActivity(
            anyInputDeviceRunning: true,
            capturingProcessBundleIDs: ["com.apple.CoreSpeech", "us.zoom.xos"]
        ))

        // Command-line tools without a bundle ID still trigger when mic hardware runs.
        XCTAssertTrue(PrivacyActivityService.evaluateMicrophoneActivity(
            anyInputDeviceRunning: true,
            capturingProcessBundleIDs: [""]
        ))

        // Fallback when CoreAudio does not expose the process list.
        XCTAssertTrue(PrivacyActivityService.evaluateMicrophoneActivity(
            anyInputDeviceRunning: true,
            capturingProcessBundleIDs: nil
        ))
        XCTAssertFalse(PrivacyActivityService.evaluateMicrophoneActivity(
            anyInputDeviceRunning: false,
            capturingProcessBundleIDs: nil
        ))
    }
}
