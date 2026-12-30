import AudioToolbox
import CoreAudio
import Foundation

struct AudioOutputDevice: Identifiable, Equatable, Sendable {
    let id: UInt32
    let uid: String
    let name: String
    let transportType: UInt32
    var isDefault: Bool
    var supportsVolume: Bool

    var systemImage: String {
        Self.symbolName(forName: name, transportType: transportType)
    }

    static func symbolName(forName name: String, transportType: UInt32) -> String {
        let lower = name.lowercased()
        if lower.contains("airpods max") { return "airpodsmax" }
        if lower.contains("airpods pro") { return "airpodspro" }
        if lower.contains("airpods") { return "airpods" }
        if lower.contains("homepod") { return "homepod.fill" }
        if lower.contains("headphone") || lower.contains("headset") || lower.contains("earbud") {
            return "headphones"
        }

        switch transportType {
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE:
            return "headphones"
        case kAudioDeviceTransportTypeAirPlay:
            return "airplayaudio"
        case kAudioDeviceTransportTypeHDMI, kAudioDeviceTransportTypeDisplayPort:
            return "display"
        case kAudioDeviceTransportTypeBuiltIn:
            return "laptopcomputer"
        case kAudioDeviceTransportTypeUSB,
             kAudioDeviceTransportTypeFireWire,
             kAudioDeviceTransportTypeThunderbolt:
            return "hifispeaker.fill"
        default:
            return "speaker.wave.2.fill"
        }
    }
}

struct AudioOutputSnapshot: Equatable, Sendable {
    var devices: [AudioOutputDevice] = []
    var defaultDeviceID: UInt32?
    var volume: Double = 0.5
    var isMuted = false
    var canSetVolume = false
    var canSetMute = false

    var currentDevice: AudioOutputDevice? {
        guard let defaultDeviceID else { return devices.first(where: \.isDefault) ?? devices.first }
        return devices.first(where: { $0.id == defaultDeviceID }) ?? devices.first
    }

    static let empty = AudioOutputSnapshot()
}

struct AudioInputDevice: Identifiable, Equatable, Sendable {
    let id: UInt32
    let uid: String
    let name: String
    let transportType: UInt32
    var isDefault: Bool
    var supportsVolume: Bool
    var supportsMute: Bool

    var systemImage: String {
        Self.symbolName(forName: name, transportType: transportType)
    }

    static func symbolName(forName name: String, transportType: UInt32) -> String {
        let lower = name.lowercased()
        if lower.contains("airpods max") { return "airpodsmax" }
        if lower.contains("airpods pro") { return "airpodspro" }
        if lower.contains("airpods") { return "airpods" }
        if lower.contains("iphone") { return "iphone" }
        if lower.contains("headphone") || lower.contains("headset") { return "headphones" }

        switch transportType {
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE:
            return "headphones"
        case kAudioDeviceTransportTypeBuiltIn:
            return "laptopcomputer"
        case kAudioDeviceTransportTypeUSB,
             kAudioDeviceTransportTypeFireWire,
             kAudioDeviceTransportTypeThunderbolt:
            return "music.mic"
        default:
            return "mic.fill"
        }
    }
}

struct AudioInputSnapshot: Equatable, Sendable {
    var devices: [AudioInputDevice] = []
    var defaultDeviceID: UInt32?
    var volume: Double = 0.75
    var isMuted = false
    var canSetVolume = false
    var canSetMute = false
    var muteConfirmed = true

    var currentDevice: AudioInputDevice? {
        guard let defaultDeviceID else { return devices.first(where: \.isDefault) ?? devices.first }
        return devices.first(where: { $0.id == defaultDeviceID }) ?? devices.first
    }

    static let empty = AudioInputSnapshot()
}

/// Lists macOS audio output and input devices, switches defaults, and controls
/// system output volume/mute as well as microphone input gain and hardware mute
/// via public CoreAudio APIs.
///
/// Uses CoreAudio property listeners on a utility queue (no polling timers) and
/// is started only while the expanded panel is showing an audio-capable surface.
@MainActor
final class AudioRoutingService: ObservableObject {

    typealias SnapshotReader = @Sendable () -> AudioOutputSnapshot
    typealias DeviceSelector = @Sendable (UInt32) -> Bool
    typealias VolumeSetter = @Sendable (Double) -> Bool
    typealias MuteSetter = @Sendable (Bool) -> Bool
    typealias InputSnapshotReader = @Sendable () -> AudioInputSnapshot

    @Published private(set) var snapshot: AudioOutputSnapshot = .empty
    @Published private(set) var inputSnapshot: AudioInputSnapshot = .empty

    /// Fired whenever microphone mute state changes via an explicit user action
    /// so the notch can display immediate hardware HUD feedback.
    var onMicMuteChanged: ((Bool, String?) -> Void)?

    private let queue = DispatchQueue(
        label: "com.bondex.notch.audio-routing",
        qos: .utility
    )
    private let readSnapshot: SnapshotReader
    private let performSelectDevice: DeviceSelector
    private let performSetVolume: VolumeSetter
    private let performSetMute: MuteSetter
    private let readInputSnapshot: InputSnapshotReader
    private let performSelectInputDevice: DeviceSelector
    private let performSetInputVolume: VolumeSetter
    private let performSetInputMute: MuteSetter
    private let usesSystemListeners: Bool

    private var isStarted = false
    private var isPreview = false
    private var generation = 0
    /// Saved non-zero input level per device UID before muting, so unmuting
    /// restores the exact prior gain level.
    private var savedInputVolumeBeforeMute: [String: Double] = [:]
    private var systemListeners: [(
        address: AudioObjectPropertyAddress,
        block: AudioObjectPropertyListenerBlock
    )] = []
    private var observedDeviceID: AudioDeviceID = 0
    private var deviceListeners: [(
        address: AudioObjectPropertyAddress,
        block: AudioObjectPropertyListenerBlock
    )] = []
    private var observedInputDeviceID: AudioDeviceID = 0
    private var inputDeviceListeners: [(
        address: AudioObjectPropertyAddress,
        block: AudioObjectPropertyListenerBlock
    )] = []

    var devices: [AudioOutputDevice] { snapshot.devices }
    var currentDevice: AudioOutputDevice? { snapshot.currentDevice }
    var volume: Double { snapshot.volume }
    var isMuted: Bool { snapshot.isMuted }
    var canSetVolume: Bool { snapshot.canSetVolume }
    var canSetMute: Bool { snapshot.canSetMute }

    var inputDevices: [AudioInputDevice] { inputSnapshot.devices }
    var currentInputDevice: AudioInputDevice? { inputSnapshot.currentDevice }
    var inputVolume: Double { inputSnapshot.volume }
    var isMicMuted: Bool { inputSnapshot.isMuted }
    var canSetInputVolume: Bool { inputSnapshot.canSetVolume }
    var canSetInputMute: Bool { inputSnapshot.canSetMute }
    var micMuteConfirmed: Bool { inputSnapshot.muteConfirmed }

    convenience init() {
        self.init(
            readSnapshot: AudioRoutingService.readSystemSnapshot,
            selectDevice: AudioRoutingService.setSystemDefaultOutputDevice,
            setVolume: AudioRoutingService.setSystemOutputVolume,
            setMute: AudioRoutingService.setSystemOutputMute,
            readInputSnapshot: AudioRoutingService.readSystemInputSnapshot,
            selectInputDevice: AudioRoutingService.setSystemDefaultInputDevice,
            setInputVolume: AudioRoutingService.setSystemInputVolume,
            setInputMute: AudioRoutingService.setSystemInputMute,
            usesSystemListeners: true
        )
    }

    init(
        readSnapshot: @escaping SnapshotReader,
        selectDevice: @escaping DeviceSelector,
        setVolume: @escaping VolumeSetter,
        setMute: @escaping MuteSetter,
        readInputSnapshot: @escaping InputSnapshotReader = { .empty },
        selectInputDevice: @escaping DeviceSelector = { _ in false },
        setInputVolume: @escaping VolumeSetter = { _ in false },
        setInputMute: @escaping MuteSetter = { _ in false },
        usesSystemListeners: Bool = false
    ) {
        self.readSnapshot = readSnapshot
        self.performSelectDevice = selectDevice
        self.performSetVolume = setVolume
        self.performSetMute = setMute
        self.readInputSnapshot = readInputSnapshot
        self.performSelectInputDevice = selectInputDevice
        self.performSetInputVolume = setInputVolume
        self.performSetInputMute = setInputMute
        self.usesSystemListeners = usesSystemListeners
    }

    func start() {
        guard !isStarted, !isPreview else { return }
        isStarted = true
        generation &+= 1
        if usesSystemListeners {
            installSystemListeners()
        }
        refresh()
    }

    func stop() {
        guard isStarted else { return }
        isStarted = false
        generation &+= 1
        removeListeners()
    }

    func refresh() {
        guard !isPreview else { return }
        let currentGeneration = generation
        let reader = readSnapshot
        let inputReader = readInputSnapshot
        queue.async { [weak self] in
            let next = reader()
            let nextInput = inputReader()
            onMainActor {
                guard let self, !self.isPreview, self.generation == currentGeneration else { return }
                self.apply(next)
                self.applyInput(nextInput)
            }
        }
    }

    /// Reads the current input device state once (e.g. before toggling mic mute
    /// from the menu bar when the expanded panel is closed).
    func refreshInputOnce() {
        guard !isPreview else { return }
        let inputReader = readInputSnapshot
        queue.async { [weak self] in
            let nextInput = inputReader()
            onMainActor {
                guard let self, !self.isPreview else { return }
                self.applyInput(nextInput)
            }
        }
    }

    @discardableResult
    func selectDevice(_ id: UInt32) -> Bool {
        guard !isPreview else {
            var updated = snapshot
            updated.defaultDeviceID = id
            updated.devices = updated.devices.map {
                var device = $0
                device.isDefault = ($0.id == id)
                return device
            }
            snapshot = updated
            return true
        }
        let ok = performSelectDevice(id)
        if ok {
            var updated = snapshot
            updated.defaultDeviceID = id
            updated.devices = updated.devices.map {
                var device = $0
                device.isDefault = ($0.id == id)
                return device
            }
            snapshot = updated
            refresh()
        }
        return ok
    }

    func setVolume(_ level: Double) {
        let clamped = min(max(level, 0), 1)
        var updated = snapshot
        updated.volume = clamped
        if clamped > 0.001, updated.isMuted {
            updated.isMuted = false
        }
        snapshot = updated

        guard !isPreview else { return }
        let setter = performSetVolume
        let muteSetter = performSetMute
        let shouldUnmute = clamped > 0.001
        queue.async { [weak self] in
            if shouldUnmute { _ = muteSetter(false) }
            _ = setter(clamped)
            onMainActor { self?.refresh() }
        }
    }

    func toggleMute() {
        let targetMuted = !snapshot.isMuted
        var updated = snapshot
        updated.isMuted = targetMuted
        snapshot = updated

        guard !isPreview else { return }
        let muteSetter = performSetMute
        queue.async { [weak self] in
            _ = muteSetter(targetMuted)
            onMainActor { self?.refresh() }
        }
    }

    @discardableResult
    func selectInputDevice(_ id: UInt32) -> Bool {
        guard !isPreview else {
            var updated = inputSnapshot
            updated.defaultDeviceID = id
            updated.devices = updated.devices.map {
                var device = $0
                device.isDefault = ($0.id == id)
                return device
            }
            inputSnapshot = updated
            return true
        }
        let ok = performSelectInputDevice(id)
        if ok {
            var updated = inputSnapshot
            updated.defaultDeviceID = id
            updated.devices = updated.devices.map {
                var device = $0
                device.isDefault = ($0.id == id)
                return device
            }
            inputSnapshot = updated
            refresh()
        }
        return ok
    }

    func setInputVolume(_ level: Double) {
        let clamped = min(max(level, 0), 1)
        var updated = inputSnapshot
        updated.volume = clamped
        if clamped > 0.001, updated.isMuted {
            updated.isMuted = false
            updated.muteConfirmed = true
        }
        if clamped > 0.001, let uid = updated.currentDevice?.uid {
            savedInputVolumeBeforeMute[uid] = clamped
        }
        inputSnapshot = updated

        guard !isPreview else { return }
        let setter = performSetInputVolume
        let muteSetter = performSetInputMute
        let shouldUnmute = clamped > 0.001
        queue.async { [weak self] in
            if shouldUnmute { _ = muteSetter(false) }
            _ = setter(clamped)
            onMainActor { self?.refresh() }
        }
    }

    @discardableResult
    func toggleInputMute() -> Bool {
        setInputMuted(!inputSnapshot.isMuted)
    }

    @discardableResult
    func setInputMuted(_ muted: Bool) -> Bool {
        var updated = inputSnapshot
        let uid = updated.currentDevice?.uid
        let deviceName = updated.currentDevice?.name

        let targetVolume: Double?
        if muted {
            if updated.volume > 0.01, let uid {
                savedInputVolumeBeforeMute[uid] = updated.volume
            }
            updated.isMuted = true
            targetVolume = updated.canSetVolume ? 0.0 : nil
            if updated.canSetVolume { updated.volume = 0.0 }
        } else {
            updated.isMuted = false
            let restored = uid.flatMap { savedInputVolumeBeforeMute[$0] }
                ?? (updated.volume <= 0.01 ? 0.75 : updated.volume)
            targetVolume = updated.canSetVolume ? restored : nil
            if updated.canSetVolume { updated.volume = restored }
        }
        inputSnapshot = updated
        onMicMuteChanged?(muted, deviceName)

        guard !isPreview else { return muted }
        let muteSetter = performSetInputMute
        let volumeSetter = performSetInputVolume
        let inputReader = readInputSnapshot
        queue.async { [weak self] in
            let muteApplied = muteSetter(muted)
            var volumeApplied = false
            if let targetVolume {
                volumeApplied = volumeSetter(targetVolume)
            }
            var verified = inputReader()
            if muted {
                verified.muteConfirmed = muteApplied || volumeApplied || verified.isMuted || verified.volume <= 0.005
                if verified.muteConfirmed { verified.isMuted = true }
            } else {
                verified.muteConfirmed = true
            }
            onMainActor {
                guard let self, !self.isPreview else { return }
                self.applyInput(verified)
            }
        }
        return muted
    }

    func seedForPreview(_ snapshot: AudioOutputSnapshot) {
        stop()
        isPreview = true
        self.snapshot = snapshot
    }

    func seedInputForPreview(_ snapshot: AudioInputSnapshot) {
        stop()
        isPreview = true
        self.inputSnapshot = snapshot
    }

    // MARK: Listeners

    private func apply(_ next: AudioOutputSnapshot) {
        if next != snapshot {
            snapshot = next
        }
        if isStarted, usesSystemListeners,
           let deviceID = next.defaultDeviceID,
           deviceID != observedDeviceID {
            reattachDeviceListeners(for: deviceID)
        }
    }

    private func applyInput(_ next: AudioInputSnapshot) {
        if next != inputSnapshot {
            inputSnapshot = next
        }
        if isStarted, usesSystemListeners,
           let deviceID = next.defaultDeviceID,
           deviceID != observedInputDeviceID {
            reattachInputDeviceListeners(for: deviceID)
        }
    }

    private func installSystemListeners() {
        let selectors: [AudioObjectPropertySelector] = [
            kAudioHardwarePropertyDevices,
            kAudioHardwarePropertyDefaultOutputDevice,
            kAudioHardwarePropertyDefaultInputDevice
        ]
        for selector in selectors {
            var address = AudioObjectPropertyAddress(
                mSelector: selector,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
                onMainActor { self?.refresh() }
            }
            if AudioObjectAddPropertyListenerBlock(
                AudioObjectID(kAudioObjectSystemObject),
                &address,
                queue,
                block
            ) == noErr {
                systemListeners.append((address, block))
            }
        }
    }

    private func reattachDeviceListeners(for deviceID: AudioDeviceID) {
        detachDeviceListeners()
        guard deviceID != 0 else { return }
        observedDeviceID = deviceID
        let selectors: [AudioObjectPropertySelector] = [
            kAudioDevicePropertyVolumeScalar,
            kAudioDevicePropertyMute,
            kAudioHardwareServiceDeviceProperty_VirtualMainVolume
        ]
        for selector in selectors {
            var address = AudioObjectPropertyAddress(
                mSelector: selector,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: kAudioObjectPropertyElementWildcard
            )
            let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
                onMainActor { self?.refresh() }
            }
            if AudioObjectAddPropertyListenerBlock(deviceID, &address, queue, block) == noErr {
                deviceListeners.append((address, block))
            }
        }
    }

    private func detachDeviceListeners() {
        guard observedDeviceID != 0 else {
            deviceListeners.removeAll()
            return
        }
        let device = observedDeviceID
        for entry in deviceListeners {
            var address = entry.address
            _ = AudioObjectRemovePropertyListenerBlock(device, &address, queue, entry.block)
        }
        deviceListeners.removeAll()
        observedDeviceID = 0
    }

    private func reattachInputDeviceListeners(for deviceID: AudioDeviceID) {
        detachInputDeviceListeners()
        guard deviceID != 0 else { return }
        observedInputDeviceID = deviceID
        let selectors: [AudioObjectPropertySelector] = [
            kAudioDevicePropertyVolumeScalar,
            kAudioDevicePropertyMute,
            kAudioHardwareServiceDeviceProperty_VirtualMainVolume
        ]
        for selector in selectors {
            var address = AudioObjectPropertyAddress(
                mSelector: selector,
                mScope: kAudioDevicePropertyScopeInput,
                mElement: kAudioObjectPropertyElementWildcard
            )
            let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
                onMainActor { self?.refresh() }
            }
            if AudioObjectAddPropertyListenerBlock(deviceID, &address, queue, block) == noErr {
                inputDeviceListeners.append((address, block))
            }
        }
    }

    private func detachInputDeviceListeners() {
        guard observedInputDeviceID != 0 else {
            inputDeviceListeners.removeAll()
            return
        }
        let device = observedInputDeviceID
        for entry in inputDeviceListeners {
            var address = entry.address
            _ = AudioObjectRemovePropertyListenerBlock(device, &address, queue, entry.block)
        }
        inputDeviceListeners.removeAll()
        observedInputDeviceID = 0
    }

    private func removeListeners() {
        detachDeviceListeners()
        detachInputDeviceListeners()
        for entry in systemListeners {
            var address = entry.address
            _ = AudioObjectRemovePropertyListenerBlock(
                AudioObjectID(kAudioObjectSystemObject),
                &address,
                queue,
                entry.block
            )
        }
        systemListeners.removeAll()
    }

    // MARK: CoreAudio Queries

    nonisolated static func sortedDevices(_ devices: [AudioOutputDevice]) -> [AudioOutputDevice] {
        devices.sorted { lhs, rhs in
            if lhs.isDefault != rhs.isDefault { return lhs.isDefault }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    nonisolated static func sortedInputDevices(_ devices: [AudioInputDevice]) -> [AudioInputDevice] {
        devices.sorted { lhs, rhs in
            if lhs.isDefault != rhs.isDefault { return lhs.isDefault }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    private nonisolated static func readSystemInputSnapshot() -> AudioInputSnapshot {
        let defaultID = defaultInputDeviceID()
        let allIDs = allAudioDeviceIDs()
        var inputs: [AudioInputDevice] = []
        for id in allIDs {
            guard channelCount(for: id, scope: kAudioDevicePropertyScopeInput) > 0,
                  let name = stringProperty(device: id, selector: kAudioObjectPropertyName),
                  !name.isEmpty
            else { continue }
            let uid = stringProperty(device: id, selector: kAudioDevicePropertyDeviceUID) ?? "\(id)"
            let transport = uint32Property(device: id, selector: kAudioDevicePropertyTransportType) ?? 0
            inputs.append(AudioInputDevice(
                id: id,
                uid: uid,
                name: name,
                transportType: transport,
                isDefault: id == defaultID,
                supportsVolume: deviceSupportsVolumeControl(id, scope: kAudioDevicePropertyScopeInput),
                supportsMute: deviceSupportsMuteControl(id, scope: kAudioDevicePropertyScopeInput)
            ))
        }

        let sorted = sortedInputDevices(inputs)
        let activeID = defaultID ?? sorted.first?.id
        let volume = activeID.flatMap { readVolume(device: $0, scope: kAudioDevicePropertyScopeInput) } ?? 0.75
        let hardwareMuted = activeID.map { readMute(device: $0, scope: kAudioDevicePropertyScopeInput) } ?? false
        let canSetVolume = activeID.map { deviceSupportsVolumeControl($0, scope: kAudioDevicePropertyScopeInput) } ?? false
        let canSetMute = activeID.map { deviceSupportsMuteControl($0, scope: kAudioDevicePropertyScopeInput) } ?? false
        let effectiveMuted = hardwareMuted || (canSetVolume && volume <= 0.005)

        return AudioInputSnapshot(
            devices: sorted,
            defaultDeviceID: activeID,
            volume: volume,
            isMuted: effectiveMuted,
            canSetVolume: canSetVolume,
            canSetMute: canSetMute,
            muteConfirmed: true
        )
    }

    private nonisolated static func setSystemDefaultInputDevice(_ id: UInt32) -> Bool {
        var deviceID = AudioDeviceID(id)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultInputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        return AudioObjectSetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            UInt32(MemoryLayout<AudioDeviceID>.size),
            &deviceID
        ) == noErr
    }

    private nonisolated static func setSystemInputVolume(_ level: Double) -> Bool {
        guard let device = defaultInputDeviceID() else { return false }
        var scalar = Float32(min(max(level, 0), 1))
        let size = UInt32(MemoryLayout<Float32>.size)

        if setProperty(
            device: device,
            selector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            scope: kAudioDevicePropertyScopeInput,
            element: kAudioObjectPropertyElementMain,
            value: &scalar,
            size: size
        ) {
            return true
        }
        if setProperty(
            device: device,
            selector: kAudioDevicePropertyVolumeScalar,
            scope: kAudioDevicePropertyScopeInput,
            element: kAudioObjectPropertyElementMain,
            value: &scalar,
            size: size
        ) {
            return true
        }
        let left = setProperty(
            device: device,
            selector: kAudioDevicePropertyVolumeScalar,
            scope: kAudioDevicePropertyScopeInput,
            element: 1,
            value: &scalar,
            size: size
        )
        let right = setProperty(
            device: device,
            selector: kAudioDevicePropertyVolumeScalar,
            scope: kAudioDevicePropertyScopeInput,
            element: 2,
            value: &scalar,
            size: size
        )
        return left || right
    }

    private nonisolated static func setSystemInputMute(_ muted: Bool) -> Bool {
        guard let device = defaultInputDeviceID() else { return false }
        var value: UInt32 = muted ? 1 : 0
        let size = UInt32(MemoryLayout<UInt32>.size)
        let main = setProperty(
            device: device,
            selector: kAudioDevicePropertyMute,
            scope: kAudioDevicePropertyScopeInput,
            element: kAudioObjectPropertyElementMain,
            value: &value,
            size: size
        )
        let left = setProperty(
            device: device,
            selector: kAudioDevicePropertyMute,
            scope: kAudioDevicePropertyScopeInput,
            element: 1,
            value: &value,
            size: size
        )
        let right = setProperty(
            device: device,
            selector: kAudioDevicePropertyMute,
            scope: kAudioDevicePropertyScopeInput,
            element: 2,
            value: &value,
            size: size
        )
        return main || left || right
    }

    private nonisolated static func defaultInputDeviceID() -> AudioDeviceID? {
        var device = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultInputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &size,
            &device
        ) == noErr, device != 0 else { return nil }
        return device
    }

    private nonisolated static func readSystemSnapshot() -> AudioOutputSnapshot {
        let defaultID = defaultOutputDeviceID()
        let allIDs = allAudioDeviceIDs()
        var outputDevices: [AudioOutputDevice] = []
        for id in allIDs {
            guard outputChannelCount(for: id) > 0,
                  let name = stringProperty(device: id, selector: kAudioObjectPropertyName),
                  !name.isEmpty
            else { continue }
            let uid = stringProperty(device: id, selector: kAudioDevicePropertyDeviceUID) ?? "\(id)"
            let transport = uint32Property(device: id, selector: kAudioDevicePropertyTransportType) ?? 0
            outputDevices.append(AudioOutputDevice(
                id: id,
                uid: uid,
                name: name,
                transportType: transport,
                isDefault: id == defaultID,
                supportsVolume: deviceSupportsVolumeControl(id)
            ))
        }

        let sorted = sortedDevices(outputDevices)
        let activeID = defaultID ?? sorted.first?.id
        let volume = activeID.flatMap { readVolume(device: $0) } ?? 0.5
        let isMuted = activeID.map { readMute(device: $0) } ?? false
        let canSetVolume = activeID.map { deviceSupportsVolumeControl($0) } ?? false
        let canSetMute = activeID.map { deviceSupportsMuteControl($0) } ?? false

        return AudioOutputSnapshot(
            devices: sorted,
            defaultDeviceID: activeID,
            volume: volume,
            isMuted: isMuted,
            canSetVolume: canSetVolume,
            canSetMute: canSetMute
        )
    }

    private nonisolated static func setSystemDefaultOutputDevice(_ id: UInt32) -> Bool {
        var deviceID = AudioDeviceID(id)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        return AudioObjectSetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            UInt32(MemoryLayout<AudioDeviceID>.size),
            &deviceID
        ) == noErr
    }

    private nonisolated static func setSystemOutputVolume(_ level: Double) -> Bool {
        guard let device = defaultOutputDeviceID() else { return false }
        var scalar = Float32(min(max(level, 0), 1))
        let size = UInt32(MemoryLayout<Float32>.size)

        if setProperty(
            device: device,
            selector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            element: kAudioObjectPropertyElementMain,
            value: &scalar,
            size: size
        ) {
            return true
        }
        if setProperty(
            device: device,
            selector: kAudioDevicePropertyVolumeScalar,
            element: kAudioObjectPropertyElementMain,
            value: &scalar,
            size: size
        ) {
            return true
        }
        let left = setProperty(
            device: device,
            selector: kAudioDevicePropertyVolumeScalar,
            element: 1,
            value: &scalar,
            size: size
        )
        let right = setProperty(
            device: device,
            selector: kAudioDevicePropertyVolumeScalar,
            element: 2,
            value: &scalar,
            size: size
        )
        return left || right
    }

    private nonisolated static func setSystemOutputMute(_ muted: Bool) -> Bool {
        guard let device = defaultOutputDeviceID() else { return false }
        var value: UInt32 = muted ? 1 : 0
        let size = UInt32(MemoryLayout<UInt32>.size)
        if setProperty(
            device: device,
            selector: kAudioDevicePropertyMute,
            element: kAudioObjectPropertyElementMain,
            value: &value,
            size: size
        ) {
            return true
        }
        let left = setProperty(
            device: device,
            selector: kAudioDevicePropertyMute,
            element: 1,
            value: &value,
            size: size
        )
        let right = setProperty(
            device: device,
            selector: kAudioDevicePropertyMute,
            element: 2,
            value: &value,
            size: size
        )
        return left || right
    }

    private nonisolated static func setProperty(
        device: AudioDeviceID,
        selector: AudioObjectPropertySelector,
        scope: AudioObjectPropertyScope = kAudioDevicePropertyScopeOutput,
        element: AudioObjectPropertyElement,
        value: UnsafeRawPointer,
        size: UInt32
    ) -> Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: scope,
            mElement: element
        )
        guard AudioObjectHasProperty(device, &address) else { return false }
        var settable = DarwinBoolean(false)
        guard AudioObjectIsPropertySettable(device, &address, &settable) == noErr,
              settable.boolValue else { return false }
        return AudioObjectSetPropertyData(device, &address, 0, nil, size, value) == noErr
    }

    private nonisolated static func defaultOutputDeviceID() -> AudioDeviceID? {
        var device = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &size,
            &device
        ) == noErr, device != 0 else { return nil }
        return device
    }

    private nonisolated static func allAudioDeviceIDs() -> [AudioDeviceID] {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &size
        ) == noErr, size > 0 else { return [] }

        let count = Int(size) / MemoryLayout<AudioDeviceID>.size
        var devices = [AudioDeviceID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &size,
            &devices
        ) == noErr else { return [] }
        return devices
    }

    private nonisolated static func outputChannelCount(for device: AudioDeviceID) -> Int {
        channelCount(for: device, scope: kAudioDevicePropertyScopeOutput)
    }

    private nonisolated static func channelCount(
        for device: AudioDeviceID,
        scope: AudioObjectPropertyScope
    ) -> Int {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreamConfiguration,
            mScope: scope,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(device, &address, 0, nil, &size) == noErr,
              size > 0 else { return 0 }

        let buffer = UnsafeMutableRawPointer.allocate(
            byteCount: Int(size),
            alignment: MemoryLayout<AudioBufferList>.alignment
        )
        defer { buffer.deallocate() }
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, buffer) == noErr else {
            return 0
        }
        let list = UnsafeMutableAudioBufferListPointer(
            buffer.assumingMemoryBound(to: AudioBufferList.self)
        )
        return list.reduce(0) { $0 + Int($1.mNumberChannels) }
    }

    private nonisolated static func stringProperty(
        device: AudioDeviceID,
        selector: AudioObjectPropertySelector
    ) -> String? {
        var address = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectHasProperty(device, &address) else { return nil }
        var unmanaged: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &unmanaged) == noErr,
              let value = unmanaged?.takeRetainedValue() as String? else { return nil }
        return value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private nonisolated static func uint32Property(
        device: AudioDeviceID,
        selector: AudioObjectPropertySelector
    ) -> UInt32? {
        var address = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectHasProperty(device, &address) else { return nil }
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value) == noErr else {
            return nil
        }
        return value
    }

    private nonisolated static func deviceSupportsVolumeControl(
        _ device: AudioDeviceID,
        scope: AudioObjectPropertyScope = kAudioDevicePropertyScopeOutput
    ) -> Bool {
        let candidates: [(AudioObjectPropertySelector, AudioObjectPropertyElement)] = [
            (kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioObjectPropertyElementMain),
            (kAudioDevicePropertyVolumeScalar, kAudioObjectPropertyElementMain),
            (kAudioDevicePropertyVolumeScalar, 1),
            (kAudioDevicePropertyVolumeScalar, 2)
        ]
        for (selector, element) in candidates {
            var address = AudioObjectPropertyAddress(
                mSelector: selector,
                mScope: scope,
                mElement: element
            )
            guard AudioObjectHasProperty(device, &address) else { continue }
            var settable = DarwinBoolean(false)
            if AudioObjectIsPropertySettable(device, &address, &settable) == noErr,
               settable.boolValue {
                return true
            }
        }
        return false
    }

    private nonisolated static func deviceSupportsMuteControl(
        _ device: AudioDeviceID,
        scope: AudioObjectPropertyScope = kAudioDevicePropertyScopeOutput
    ) -> Bool {
        for element: AudioObjectPropertyElement in [kAudioObjectPropertyElementMain, 1, 2] {
            var address = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyMute,
                mScope: scope,
                mElement: element
            )
            guard AudioObjectHasProperty(device, &address) else { continue }
            var settable = DarwinBoolean(false)
            if AudioObjectIsPropertySettable(device, &address, &settable) == noErr,
               settable.boolValue {
                return true
            }
        }
        return false
    }

    private nonisolated static func readVolume(
        device: AudioDeviceID,
        scope: AudioObjectPropertyScope = kAudioDevicePropertyScopeOutput
    ) -> Double? {
        func readScalar(selector: AudioObjectPropertySelector, element: AudioObjectPropertyElement) -> Float32? {
            var address = AudioObjectPropertyAddress(
                mSelector: selector,
                mScope: scope,
                mElement: element
            )
            guard AudioObjectHasProperty(device, &address) else { return nil }
            var result = Float32(0)
            var size = UInt32(MemoryLayout<Float32>.size)
            guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &result) == noErr else {
                return nil
            }
            return result
        }

        if let virtualMain = readScalar(
            selector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            element: kAudioObjectPropertyElementMain
        ) {
            return Double(virtualMain)
        }
        if let main = readScalar(
            selector: kAudioDevicePropertyVolumeScalar,
            element: kAudioObjectPropertyElementMain
        ) {
            return Double(main)
        }
        let channels = [
            readScalar(selector: kAudioDevicePropertyVolumeScalar, element: 1),
            readScalar(selector: kAudioDevicePropertyVolumeScalar, element: 2)
        ].compactMap { $0 }
        guard !channels.isEmpty else { return nil }
        return Double(channels.reduce(0, +) / Float32(channels.count))
    }

    private nonisolated static func readMute(
        device: AudioDeviceID,
        scope: AudioObjectPropertyScope = kAudioDevicePropertyScopeOutput
    ) -> Bool {
        for element: AudioObjectPropertyElement in [kAudioObjectPropertyElementMain, 1, 2] {
            var address = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyMute,
                mScope: scope,
                mElement: element
            )
            guard AudioObjectHasProperty(device, &address) else { continue }
            var result: UInt32 = 0
            var size = UInt32(MemoryLayout<UInt32>.size)
            if AudioObjectGetPropertyData(device, &address, 0, nil, &size, &result) == noErr {
                return result != 0
            }
        }
        return false
    }
}
