import CoreAudio
import XCTest
@testable import BondexNotch

@MainActor
final class AudioRoutingServiceTests: XCTestCase {

    func testSymbolNameMatchesDeviceKindAndTransport() {
        XCTAssertEqual(
            AudioOutputDevice.symbolName(
                forName: "AirPods Pro",
                transportType: kAudioDeviceTransportTypeBluetooth
            ),
            "airpodspro"
        )
        XCTAssertEqual(
            AudioOutputDevice.symbolName(
                forName: "AirPods Max",
                transportType: kAudioDeviceTransportTypeBluetooth
            ),
            "airpodsmax"
        )
        XCTAssertEqual(
            AudioOutputDevice.symbolName(
                forName: "Sony WH-1000XM5",
                transportType: kAudioDeviceTransportTypeBluetooth
            ),
            "headphones"
        )
        XCTAssertEqual(
            AudioOutputDevice.symbolName(
                forName: "Living Room",
                transportType: kAudioDeviceTransportTypeAirPlay
            ),
            "airplayaudio"
        )
        XCTAssertEqual(
            AudioOutputDevice.symbolName(
                forName: "Studio Display",
                transportType: kAudioDeviceTransportTypeDisplayPort
            ),
            "display"
        )
        XCTAssertEqual(
            AudioOutputDevice.symbolName(
                forName: "MacBook Pro Speakers",
                transportType: kAudioDeviceTransportTypeBuiltIn
            ),
            "laptopcomputer"
        )
        XCTAssertEqual(
            AudioOutputDevice.symbolName(
                forName: "Focusrite Scarlett",
                transportType: kAudioDeviceTransportTypeUSB
            ),
            "hifispeaker.fill"
        )
    }

    func testSortedDevicesPlacesDefaultFirstThenAlphabetical() {
        let devices = [
            AudioOutputDevice(
                id: 3, uid: "c", name: "Studio Display",
                transportType: kAudioDeviceTransportTypeDisplayPort,
                isDefault: false, supportsVolume: false
            ),
            AudioOutputDevice(
                id: 1, uid: "a", name: "AirPods Pro",
                transportType: kAudioDeviceTransportTypeBluetooth,
                isDefault: false, supportsVolume: true
            ),
            AudioOutputDevice(
                id: 2, uid: "b", name: "MacBook Pro Speakers",
                transportType: kAudioDeviceTransportTypeBuiltIn,
                isDefault: true, supportsVolume: true
            )
        ]

        let sorted = AudioRoutingService.sortedDevices(devices)
        XCTAssertEqual(sorted.map(\.name), [
            "MacBook Pro Speakers",
            "AirPods Pro",
            "Studio Display"
        ])
    }

    func testSelectDeviceVolumeClampingAndMuteToggle() async throws {
        let box = AudioMockState()
        let service = AudioRoutingService(
            readSnapshot: { box.snapshot() },
            selectDevice: { id in box.select(id) },
            setVolume: { level in box.setVolume(level) },
            setMute: { muted in box.setMute(muted) }
        )

        service.start()
        try await Task.sleep(nanoseconds: 100_000_000)

        XCTAssertEqual(service.currentDevice?.id, 10)
        XCTAssertEqual(service.volume, 0.5, accuracy: 0.001)
        XCTAssertFalse(service.isMuted)

        XCTAssertTrue(service.selectDevice(20))
        XCTAssertEqual(service.currentDevice?.id, 20)

        service.toggleMute()
        XCTAssertTrue(service.isMuted)

        // Raising volume while muted unmutes and clamps to [0, 1].
        service.setVolume(1.4)
        XCTAssertEqual(service.volume, 1.0, accuracy: 0.001)
        XCTAssertFalse(service.isMuted)

        service.setVolume(-0.3)
        XCTAssertEqual(service.volume, 0.0, accuracy: 0.001)

        try await Task.sleep(nanoseconds: 100_000_000)
        service.stop()
        XCTAssertEqual(box.selectedDeviceID, 20)
    }
}

private final class AudioMockState: @unchecked Sendable {
    private let lock = NSLock()
    var selectedDeviceID: UInt32 = 10
    var volume: Double = 0.5
    var isMuted = false

    func snapshot() -> AudioOutputSnapshot {
        lock.lock()
        defer { lock.unlock() }
        return AudioOutputSnapshot(
            devices: [
                AudioOutputDevice(
                    id: 10, uid: "built-in", name: "MacBook Pro Speakers",
                    transportType: kAudioDeviceTransportTypeBuiltIn,
                    isDefault: selectedDeviceID == 10, supportsVolume: true
                ),
                AudioOutputDevice(
                    id: 20, uid: "airpods", name: "AirPods Pro",
                    transportType: kAudioDeviceTransportTypeBluetooth,
                    isDefault: selectedDeviceID == 20, supportsVolume: true
                )
            ],
            defaultDeviceID: selectedDeviceID,
            volume: volume,
            isMuted: isMuted,
            canSetVolume: true,
            canSetMute: true
        )
    }

    func select(_ id: UInt32) -> Bool {
        lock.lock()
        selectedDeviceID = id
        lock.unlock()
        return true
    }

    func setVolume(_ value: Double) -> Bool {
        lock.lock()
        volume = min(max(value, 0), 1)
        lock.unlock()
        return true
    }

    func setMute(_ muted: Bool) -> Bool {
        lock.lock()
        isMuted = muted
        lock.unlock()
        return true
    }
}
