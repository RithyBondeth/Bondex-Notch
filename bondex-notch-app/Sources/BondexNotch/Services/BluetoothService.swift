import AppKit
import Foundation
import IOBluetooth

struct BluetoothAccessory: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let isConnected: Bool
    let isAudio: Bool
    let systemImage: String

    nonisolated static func symbolName(forName name: String, isAudio: Bool) -> String {
        let lower = name.lowercased()
        if lower.contains("airpods max") { return "airpodsmax" }
        if lower.contains("airpods pro") { return "airpodspro" }
        if lower.contains("airpods") { return "airpods" }
        if lower.contains("beats") || lower.contains("headphone")
            || lower.contains("headset") || lower.contains("wh-")
            || lower.contains("bose") || lower.contains("buds") {
            return "headphones"
        }
        if lower.contains("speaker") || lower.contains("emberton")
            || lower.contains("jbl") || lower.contains("sonos")
            || lower.contains("homepod") || lower.contains("marshall") {
            return "hifispeaker.fill"
        }
        if lower.contains("keyboard") { return "keyboard" }
        if lower.contains("trackpad") { return "rectangle.and.hand.point.up.left" }
        if lower.contains("mouse") || lower.contains("mx master") || lower.contains("mx anywhere") {
            return "computermouse"
        }
        if lower.contains("controller") || lower.contains("xbox")
            || lower.contains("dualsense") || lower.contains("dualshock")
            || lower.contains("gamepad") {
            return "gamecontroller.fill"
        }
        if isAudio { return "headphones" }
        return "dot.radiowaves.left.and.right"
    }
}

struct BluetoothSnapshot: Equatable, Sendable {
    var isPoweredOn = false
    var devices: [BluetoothAccessory] = []

    var connectedDevices: [BluetoothAccessory] {
        devices.filter(\.isConnected)
    }
}

/// Watches paired Bluetooth accessories via macOS's public `IOBluetooth`
/// framework, posts connect/disconnect transitions for Dynamic-Island notch
/// feedback, and lets the user connect or disconnect paired devices in one click.
@MainActor
final class BluetoothService: ObservableObject {

    @Published private(set) var isPoweredOn = false
    @Published private(set) var devices: [BluetoothAccessory] = []
    @Published private(set) var busyDeviceIDs: Set<String> = []

    /// Fired whenever a paired accessory connects or disconnects after startup.
    var onConnectionChange: ((BluetoothAccessory, Bool) -> Void)?

    typealias SnapshotReader = @Sendable () -> BluetoothSnapshot
    typealias ConnectionHandler = @Sendable (String, Bool) -> Bool

    private let readSnapshot: SnapshotReader
    private let setConnected: ConnectionHandler
    private let usesSystemObserver: Bool
    private let queue = DispatchQueue(label: "com.bondex.notch.bluetooth", qos: .utility)

    private var connectNotification: IOBluetoothUserNotification?
    private var disconnectNotifications: [String: IOBluetoothUserNotification] = [:]
    private var observerProxy: BluetoothObserverProxy?
    private var previousConnectedIDs: Set<String>?
    private var isStarted = false
    private var generation = 0

    convenience init() {
        self.init(
            readSnapshot: BluetoothService.readSystemSnapshot,
            setConnected: BluetoothService.setSystemConnection,
            usesSystemObserver: true
        )
    }

    init(
        readSnapshot: @escaping SnapshotReader,
        setConnected: @escaping ConnectionHandler
    ) {
        self.readSnapshot = readSnapshot
        self.setConnected = setConnected
        self.usesSystemObserver = false
    }

    private init(
        readSnapshot: @escaping SnapshotReader,
        setConnected: @escaping ConnectionHandler,
        usesSystemObserver: Bool
    ) {
        self.readSnapshot = readSnapshot
        self.setConnected = setConnected
        self.usesSystemObserver = usesSystemObserver
    }

    var connectedDevices: [BluetoothAccessory] {
        devices.filter(\.isConnected)
    }

    func start() {
        guard !isStarted else { return }
        isStarted = true
        generation &+= 1
        refresh(announceChanges: false)

        guard usesSystemObserver else { return }
        let proxy = BluetoothObserverProxy { [weak self] in
            onMainActor { self?.refresh(announceChanges: true) }
        }
        observerProxy = proxy
        connectNotification = IOBluetoothDevice.register(
            forConnectNotifications: proxy,
            selector: #selector(BluetoothObserverProxy.deviceConnected(_:device:))
        )
        registerDisconnectObservers()
    }

    func stop() {
        guard isStarted else { return }
        isStarted = false
        generation &+= 1
        connectNotification?.unregister()
        connectNotification = nil
        for notification in disconnectNotifications.values {
            notification.unregister()
        }
        disconnectNotifications.removeAll()
        observerProxy = nil
        previousConnectedIDs = nil
        busyDeviceIDs.removeAll()
    }

    func refresh(announceChanges: Bool = false) {
        let currentGeneration = generation
        let reader = readSnapshot
        queue.async { [weak self] in
            let snapshot = reader()
            onMainActor {
                guard let self, self.generation == currentGeneration else { return }
                self.apply(snapshot, announceChanges: announceChanges)
            }
        }
    }

    func toggleConnection(for device: BluetoothAccessory) {
        guard !busyDeviceIDs.contains(device.id) else { return }
        let targetConnected = !device.isConnected
        busyDeviceIDs.insert(device.id)
        let handler = setConnected
        let currentGeneration = generation
        let deviceID = device.id

        queue.async { [weak self] in
            let succeeded = handler(deviceID, targetConnected)
            let updatedSnapshot = self?.readSnapshot()
            onMainActor {
                guard let self else { return }
                self.busyDeviceIDs.remove(deviceID)
                guard self.generation == currentGeneration else { return }
                if let updatedSnapshot {
                    self.apply(updatedSnapshot, announceChanges: succeeded)
                } else {
                    self.refresh(announceChanges: succeeded)
                }
            }
        }
    }

    func openBluetoothSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.BluetoothSettings") {
            NSWorkspace.shared.open(url)
        }
    }

    func seedForPreview(_ snapshot: BluetoothSnapshot) {
        isPoweredOn = snapshot.isPoweredOn
        devices = Self.sortedDevices(snapshot.devices)
    }

    private func apply(_ snapshot: BluetoothSnapshot, announceChanges: Bool) {
        let sorted = Self.sortedDevices(snapshot.devices)
        let currentConnectedIDs = Set(sorted.filter(\.isConnected).map(\.id))

        if announceChanges, let previous = previousConnectedIDs {
            let newlyConnected = currentConnectedIDs.subtracting(previous)
            let newlyDisconnected = previous.subtracting(currentConnectedIDs)

            if let id = newlyConnected.first,
               let device = sorted.first(where: { $0.id == id }) {
                onConnectionChange?(device, true)
            } else if let id = newlyDisconnected.first,
                      let device = sorted.first(where: { $0.id == id })
                        ?? devices.first(where: { $0.id == id }) {
                onConnectionChange?(device, false)
            }
        }

        previousConnectedIDs = currentConnectedIDs
        isPoweredOn = snapshot.isPoweredOn
        devices = sorted

        if usesSystemObserver, isStarted {
            registerDisconnectObservers()
        }
    }

    private func registerDisconnectObservers() {
        guard let proxy = observerProxy else { return }
        let paired = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []
        var activeAddresses = Set<String>()
        for device in paired where device.isConnected() {
            guard let address = device.addressString, !address.isEmpty else { continue }
            activeAddresses.insert(address)
            if disconnectNotifications[address] == nil,
               let note = device.register(
                   forDisconnectNotification: proxy,
                   selector: #selector(BluetoothObserverProxy.deviceDisconnected(_:device:))
               ) {
                disconnectNotifications[address] = note
            }
        }
        for (address, note) in disconnectNotifications where !activeAddresses.contains(address) {
            note.unregister()
            disconnectNotifications.removeValue(forKey: address)
        }
    }

    nonisolated static func sortedDevices(_ devices: [BluetoothAccessory]) -> [BluetoothAccessory] {
        devices.sorted { lhs, rhs in
            if lhs.isConnected != rhs.isConnected { return lhs.isConnected }
            if lhs.isAudio != rhs.isAudio { return lhs.isAudio }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    // MARK: IOBluetooth System Access

    nonisolated private static func readSystemSnapshot() -> BluetoothSnapshot {
        let powered = IOBluetoothHostController.default()?.powerState == kBluetoothHCIPowerStateON
        let paired = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []
        var accessories: [BluetoothAccessory] = []
        accessories.reserveCapacity(paired.count)

        for device in paired {
            guard let address = device.addressString, !address.isEmpty else { continue }
            let rawName = device.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let name = rawName.isEmpty ? address : rawName
            let isAudio = device.isHandsFreeDevice || device.isHandsFreeAudioGateway
                || device.deviceClassMajor == UInt32(kBluetoothDeviceClassMajorAudio)
            accessories.append(BluetoothAccessory(
                id: address,
                name: name,
                isConnected: device.isConnected(),
                isAudio: isAudio,
                systemImage: BluetoothAccessory.symbolName(forName: name, isAudio: isAudio)
            ))
        }
        return BluetoothSnapshot(isPoweredOn: powered, devices: sortedDevices(accessories))
    }

    nonisolated private static func setSystemConnection(address: String, connect: Bool) -> Bool {
        guard let device = IOBluetoothDevice(addressString: address) else { return false }
        if connect {
            return device.openConnection() == kIOReturnSuccess
        } else {
            return device.closeConnection() == kIOReturnSuccess
        }
    }
}

/// Objective-C selector receiver required by `IOBluetoothDevice` registration APIs.
private final class BluetoothObserverProxy: NSObject {
    private let onEvent: @Sendable () -> Void

    init(onEvent: @escaping @Sendable () -> Void) {
        self.onEvent = onEvent
    }

    @objc func deviceConnected(_ notification: IOBluetoothUserNotification?, device: IOBluetoothDevice?) {
        onEvent()
    }

    @objc func deviceDisconnected(_ notification: IOBluetoothUserNotification?, device: IOBluetoothDevice?) {
        onEvent()
    }
}
