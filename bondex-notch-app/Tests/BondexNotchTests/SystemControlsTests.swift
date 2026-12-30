import XCTest
@testable import BondexNotch

@MainActor
final class SystemControlsTests: XCTestCase {

    // MARK: - BluetoothAccessory & BluetoothService

    func testBluetoothSymbolMapping() {
        XCTAssertEqual(BluetoothAccessory.symbolName(forName: "Benx's AirPods Pro", isAudio: true), "airpodspro")
        XCTAssertEqual(BluetoothAccessory.symbolName(forName: "AirPods Max", isAudio: true), "airpodsmax")
        XCTAssertEqual(BluetoothAccessory.symbolName(forName: "AirPods", isAudio: true), "airpods")
        XCTAssertEqual(BluetoothAccessory.symbolName(forName: "Sony WH-1000XM5", isAudio: true), "headphones")
        XCTAssertEqual(BluetoothAccessory.symbolName(forName: "EMBERTON III", isAudio: true), "hifispeaker.fill")
        XCTAssertEqual(BluetoothAccessory.symbolName(forName: "Magic Keyboard", isAudio: false), "keyboard")
        XCTAssertEqual(BluetoothAccessory.symbolName(forName: "MX Master 3S", isAudio: false), "computermouse")
        XCTAssertEqual(BluetoothAccessory.symbolName(forName: "Magic Trackpad", isAudio: false), "rectangle.and.hand.point.up.left")
        XCTAssertEqual(BluetoothAccessory.symbolName(forName: "Xbox Wireless Controller", isAudio: false), "gamecontroller.fill")
        XCTAssertEqual(BluetoothAccessory.symbolName(forName: "DAC", isAudio: true), "headphones")
        XCTAssertEqual(BluetoothAccessory.symbolName(forName: "Unknown Device", isAudio: false), "dot.radiowaves.left.and.right")
    }

    func testBluetoothSortedDevicesOrdersConnectedThenAudioThenAlphabetical() {
        let devices = [
            BluetoothAccessory(id: "4", name: "Zebra Mouse", isConnected: false, isAudio: false, systemImage: "computermouse"),
            BluetoothAccessory(id: "3", name: "EMBERTON III", isConnected: false, isAudio: true, systemImage: "hifispeaker.fill"),
            BluetoothAccessory(id: "2", name: "Magic Keyboard", isConnected: true, isAudio: false, systemImage: "keyboard"),
            BluetoothAccessory(id: "1", name: "AirPods Pro", isConnected: true, isAudio: true, systemImage: "airpodspro")
        ]

        let sorted = BluetoothService.sortedDevices(devices)
        XCTAssertEqual(sorted.map(\.id), ["1", "2", "3", "4"])
    }

    func testBluetoothToggleConnectionUpdatesStateAndFiresCallback() async throws {
        let state = BluetoothMockState()
        let service = BluetoothService(
            readSnapshot: { state.snapshot() },
            setConnected: { id, connect in state.setConnected(id, connect) }
        )

        var transitions: [(String, Bool)] = []
        service.onConnectionChange = { device, connected in
            transitions.append((device.id, connected))
        }

        service.start()
        try await Task.sleep(nanoseconds: 120_000_000)

        XCTAssertTrue(service.isPoweredOn)
        XCTAssertEqual(service.connectedDevices.map(\.id), ["airpods"])
        XCTAssertTrue(transitions.isEmpty)

        // Connect a disconnected speaker
        let speaker = try XCTUnwrap(service.devices.first(where: { $0.id == "speaker" }))
        service.toggleConnection(for: speaker)
        try await Task.sleep(nanoseconds: 120_000_000)

        XCTAssertTrue(service.connectedDevices.contains(where: { $0.id == "speaker" }))
        XCTAssertEqual(transitions.count, 1)
        XCTAssertEqual(transitions.first?.0, "speaker")
        XCTAssertEqual(transitions.first?.1, true)

        // Disconnect the speaker again
        let connectedSpeaker = try XCTUnwrap(service.devices.first(where: { $0.id == "speaker" }))
        service.toggleConnection(for: connectedSpeaker)
        try await Task.sleep(nanoseconds: 120_000_000)

        XCTAssertFalse(service.connectedDevices.contains(where: { $0.id == "speaker" }))
        XCTAssertEqual(transitions.count, 2)
        XCTAssertEqual(transitions.last?.0, "speaker")
        XCTAssertEqual(transitions.last?.1, false)

        service.stop()
    }

    // MARK: - FocusModeService

    func testFocusAssertionParsingActiveAndInactive() throws {
        let activeJSON = Data("""
        {
          "data": [{
            "storeAssertionRecords": [{
              "assertionDetails": {
                "assertionDetailsModeIdentifier": "com.apple.donotdisturb.mode.default"
              }
            }]
          }]
        }
        """.utf8)
        let active = try XCTUnwrap(FocusModeService.parseAssertions(activeJSON))
        XCTAssertTrue(active.isActive)
        XCTAssertEqual(active.modeName, "Do Not Disturb")

        let workJSON = Data("""
        {
          "data": [{
            "storeAssertionRecords": [{
              "assertionDetails": {
                "assertionDetailsModeIdentifier": "com.apple.focus.work"
              }
            }]
          }]
        }
        """.utf8)
        let work = try XCTUnwrap(FocusModeService.parseAssertions(workJSON))
        XCTAssertTrue(work.isActive)
        XCTAssertEqual(work.modeName, "Work")

        let inactiveJSON = Data("""
        {
          "data": [{
            "storeAssertionRecords": []
          }]
        }
        """.utf8)
        let inactive = try XCTUnwrap(FocusModeService.parseAssertions(inactiveJSON))
        XCTAssertFalse(inactive.isActive)
        XCTAssertNil(inactive.modeName)

        XCTAssertNil(FocusModeService.parseAssertions(Data("not json".utf8)))
    }

    func testFocusDisplayNameAndShortcutMatching() {
        XCTAssertEqual(FocusModeService.displayName(forModeIdentifier: nil), "Do Not Disturb")
        XCTAssertEqual(FocusModeService.displayName(forModeIdentifier: "com.apple.sleep.sleep-mode"), "Sleep")
        XCTAssertEqual(FocusModeService.displayName(forModeIdentifier: "com.apple.focus.gaming"), "Gaming")
        XCTAssertEqual(FocusModeService.displayName(forModeIdentifier: "com.custom.deepfocus"), "Deepfocus")

        XCTAssertEqual(
            FocusModeService.matchingShortcutName(in: ["Morning Routine", "toggle do not disturb", "Toggle Focus"]),
            "toggle do not disturb"
        )
        XCTAssertEqual(
            FocusModeService.matchingShortcutName(in: ["Toggle Focus"]),
            "Toggle Focus"
        )
        XCTAssertNil(FocusModeService.matchingShortcutName(in: ["Open Mail", "Export PDF"]))
    }

    func testFocusApplyStateOnlyAnnouncesTransitions() {
        let service = FocusModeService()
        var events: [(Bool, String?)] = []
        service.onStateChange = { active, name in
            events.append((active, name))
        }

        service.applyState(active: true, modeName: "Work", announce: false)
        XCTAssertTrue(service.isDoNotDisturbActive)
        XCTAssertEqual(service.activeModeName, "Work")
        XCTAssertTrue(events.isEmpty)

        // Repeating the exact same state does not fire.
        service.applyState(active: true, modeName: "Work", announce: true)
        XCTAssertTrue(events.isEmpty)

        // Turning off announces.
        service.applyState(active: false, modeName: nil, announce: true)
        XCTAssertFalse(service.isDoNotDisturbActive)
        XCTAssertNil(service.activeModeName)
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events.first?.0, false)

        // Turning on announces.
        service.applyState(active: true, modeName: nil, announce: true)
        XCTAssertEqual(service.activeModeName, "Do Not Disturb")
        XCTAssertEqual(events.count, 2)
        XCTAssertEqual(events.last?.0, true)
        XCTAssertEqual(events.last?.1, "Do Not Disturb")
    }

    // MARK: - SystemHUDPresentation & Power Transitions

    func testSystemHUDShowsLevelRailMatchesKind() {
        XCTAssertTrue(SystemHUDPresentation(kind: .volume, level: 0.5).showsLevelRail)
        XCTAssertTrue(SystemHUDPresentation(kind: .brightness, level: 0.5).showsLevelRail)
        XCTAssertTrue(SystemHUDPresentation(kind: .keyboardBrightness, level: 0.5).showsLevelRail)
        XCTAssertTrue(SystemHUDPresentation(kind: .battery, level: 0.8).showsLevelRail)

        XCTAssertFalse(SystemHUDPresentation(kind: .bluetooth, isActive: true).showsLevelRail)
        XCTAssertFalse(SystemHUDPresentation(kind: .focusMode, isActive: true).showsLevelRail)
        XCTAssertFalse(SystemHUDPresentation(kind: .capsLock, isActive: true).showsLevelRail)
        XCTAssertFalse(SystemHUDPresentation(kind: .keepAwake, isActive: true).showsLevelRail)
    }

    func testSystemHUDBatteryPowerTransitionsEmitExpectedDetails() {
        let service = SystemHUDService()
        var received: [SystemHUDPresentation] = []
        service.onPresentation = { received.append($0) }

        // First sample establishes baseline without showing a HUD.
        service.updateBattery(SystemSnapshot(batteryLevel: 0.72, isCharging: false, isPluggedIn: false))
        XCTAssertTrue(received.isEmpty)

        // Normal 1% discharge does not spam the HUD.
        service.updateBattery(SystemSnapshot(batteryLevel: 0.71, isCharging: false, isPluggedIn: false))
        XCTAssertTrue(received.isEmpty)

        // Plugging in and charging emits Charging HUD.
        service.updateBattery(SystemSnapshot(batteryLevel: 0.71, isCharging: true, isPluggedIn: true))
        XCTAssertEqual(received.count, 1)
        XCTAssertEqual(received.last?.kind, .battery)
        XCTAssertEqual(received.last?.isActive, true)
        XCTAssertEqual(received.last?.detail, "Charging")

        // Reaching 100% plugged in emits Charged HUD.
        service.updateBattery(SystemSnapshot(batteryLevel: 1.0, isCharging: false, isPluggedIn: true))
        XCTAssertEqual(received.count, 2)
        XCTAssertEqual(received.last?.isActive, true)
        XCTAssertEqual(received.last?.detail, "Charged")

        // Unplugging emits On battery HUD.
        service.updateBattery(SystemSnapshot(batteryLevel: 0.99, isCharging: false, isPluggedIn: false))
        XCTAssertEqual(received.count, 3)
        XCTAssertEqual(received.last?.isActive, false)
        XCTAssertEqual(received.last?.detail, "On battery")
    }
}

private final class BluetoothMockState: @unchecked Sendable {
    private let lock = NSLock()
    private var connected: Set<String> = ["airpods"]

    func snapshot() -> BluetoothSnapshot {
        lock.lock()
        let active = connected
        lock.unlock()
        return BluetoothSnapshot(
            isPoweredOn: true,
            devices: [
                BluetoothAccessory(
                    id: "airpods",
                    name: "AirPods Pro",
                    isConnected: active.contains("airpods"),
                    isAudio: true,
                    systemImage: "airpodspro"
                ),
                BluetoothAccessory(
                    id: "speaker",
                    name: "EMBERTON III",
                    isConnected: active.contains("speaker"),
                    isAudio: true,
                    systemImage: "hifispeaker.fill"
                )
            ]
        )
    }

    func setConnected(_ id: String, _ connect: Bool) -> Bool {
        lock.lock()
        if connect {
            connected.insert(id)
        } else {
            connected.remove(id)
        }
        lock.unlock()
        return true
    }
}
