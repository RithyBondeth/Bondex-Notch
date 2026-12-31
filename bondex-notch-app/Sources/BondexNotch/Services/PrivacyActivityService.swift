import CoreAudio
import CoreMediaIO
import Foundation

struct PrivacyActivityState: Equatable, Sendable {
    var microphoneActive = false
    var cameraActive = false

    var isActive: Bool { microphoneActive || cameraActive }

    var label: String {
        switch (microphoneActive, cameraActive) {
        case (true, true): return "Camera & Microphone"
        case (true, false): return "Microphone"
        case (false, true): return "Camera"
        case (false, false): return "Privacy"
        }
    }

    var accessibilityValue: String {
        isActive ? "\(label) active" : "Camera and microphone inactive"
    }
}

/// Observes whether any audio-input or video-capture device is running.
/// CoreAudio and CoreMediaIO expose device activity without opening a stream,
/// so this never records content or asks for microphone/camera permission.
///
/// Production monitoring is driven by CoreAudio and CoreMediaIO property
/// listeners on a utility queue rather than sub-second main-thread polling,
/// backed by a slow coalesced safety-net check for drivers that omit events.
@MainActor
final class PrivacyActivityService: ObservableObject {
    @Published private(set) var state = PrivacyActivityState()

    typealias ActivityReader = () -> Bool

    private let readMicrophoneActivity: ActivityReader
    private let readCameraActivity: ActivityReader
    private let usesSystemReaders: Bool
    private let monitor = PrivacyHardwareMonitor()
    private var timer: Timer?
    private var isRunning = false
    private var generation = 0

    convenience init() {
        self.init(
            readMicrophoneActivity: PrivacyActivityService.isMicrophoneActive,
            readCameraActivity: PrivacyActivityService.isCameraActive,
            usesSystemReaders: true
        )
    }

    init(
        readMicrophoneActivity: @escaping ActivityReader,
        readCameraActivity: @escaping ActivityReader
    ) {
        self.readMicrophoneActivity = readMicrophoneActivity
        self.readCameraActivity = readCameraActivity
        self.usesSystemReaders = false
    }

    private init(
        readMicrophoneActivity: @escaping ActivityReader,
        readCameraActivity: @escaping ActivityReader,
        usesSystemReaders: Bool
    ) {
        self.readMicrophoneActivity = readMicrophoneActivity
        self.readCameraActivity = readCameraActivity
        self.usesSystemReaders = usesSystemReaders
    }

    func start(interval: TimeInterval = 5.0) {
        guard !isRunning else { return }
        isRunning = true
        generation &+= 1
        let currentGeneration = generation

        if usesSystemReaders {
            monitor.start { [weak self] next in
                onMainActor {
                    guard let self, self.isRunning, self.generation == currentGeneration else {
                        return
                    }
                    if next != self.state { self.state = next }
                }
            }
            // Low-frequency coalesced safety net in case a third-party virtual
            // camera or audio driver does not emit property notifications.
            let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
                onMainActor { self?.monitor.scheduleRead() }
            }
            timer.tolerance = min(interval * 0.3, 1.5)
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        } else {
            refresh()
            let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
                onMainActor { self?.refresh() }
            }
            timer.tolerance = interval * 0.2
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        }
    }

    func stop() {
        isRunning = false
        generation &+= 1
        timer?.invalidate()
        timer = nil
        if usesSystemReaders {
            monitor.stop()
        }
        state = PrivacyActivityState()
    }

    func refresh() {
        let next = PrivacyActivityState(
            microphoneActive: readMicrophoneActivity(),
            cameraActive: readCameraActivity()
        )
        if next != state { state = next }
    }

    func seedForPreview(_ state: PrivacyActivityState) {
        self.state = state
    }

    // MARK: Device activity

    /// macOS system daemons that report `kAudioProcessPropertyIsRunningInput`
    /// for passive voice-trigger DSP ("Hey Siri") or Control Center playback
    /// visualizers / output taps rather than active user microphone recording.
    /// When Siri actually listens for a request, `com.apple.Siri` or
    /// `com.apple.assistantd` captures input separately.
    nonisolated private static let ignoredMicrophoneSystemBundleIDs: Set<String> = [
        "com.apple.CoreSpeech",
        "com.apple.MediaRemoteUIService",
        "com.apple.controlcenter",
        "com.apple.mediaremoted",
        "com.apple.audiomxd",
        "com.apple.systemstatusd"
    ]

    /// Whether any process is genuinely capturing audio from a running
    /// microphone input device.
    ///
    /// Both signals are required together:
    /// 1. At least one input-capable CoreAudio device must actually be running
    ///    (`DeviceIsRunningSomewhere != 0`). This prevents CoreAudio output
    ///    process taps (such as `MediaRemoteUIService` Now Playing waveforms)
    ///    and passive low-power Hey-Siri DSP (`corespeechd`) from lighting the
    ///    orange microphone badge when no microphone hardware is running.
    /// 2. When the CoreAudio process list is readable, at least one non-ignored
    ///    client process must report `kAudioProcessPropertyIsRunningInput != 0`.
    ///    This prevents duplex Bluetooth/USB headsets (AirPods playing music)
    ///    from triggering the microphone badge on playback alone, even while
    ///    passive system daemons stay registered.
    nonisolated static func isMicrophoneActive() -> Bool {
        let inputDeviceRunning = isAnyInputAudioDeviceRunning()
        guard inputDeviceRunning else { return false }
        return evaluateMicrophoneActivity(
            anyInputDeviceRunning: inputDeviceRunning,
            capturingProcessBundleIDs: capturingInputProcessBundleIDs()
        )
    }

    nonisolated static func evaluateMicrophoneActivity(
        anyInputDeviceRunning: Bool,
        capturingProcessBundleIDs: [String]?
    ) -> Bool {
        guard anyInputDeviceRunning else { return false }
        guard let capturingProcessBundleIDs else { return true }
        return capturingProcessBundleIDs.contains { !isIgnoredMicrophoneSystemProcess(bundleID: $0) }
    }

    nonisolated static func isIgnoredMicrophoneSystemProcess(bundleID: String) -> Bool {
        ignoredMicrophoneSystemBundleIDs.contains(bundleID)
    }

    nonisolated static func isAnyInputAudioDeviceRunning() -> Bool {
        audioDeviceIDs().contains { device in
            guard audioDeviceHasInput(device) else { return false }
            var address = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyDeviceIsRunningSomewhere,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            var running: UInt32 = 0
            var size = UInt32(MemoryLayout<UInt32>.size)
            let status = AudioObjectGetPropertyData(
                device, &address, 0, nil, &size, &running
            )
            return status == noErr && running != 0
        }
    }

    /// Bundle identifiers of all CoreAudio client processes currently reporting
    /// `kAudioProcessPropertyIsRunningInput != 0` (`""` when a process has no
    /// bundle ID, such as a CLI recorder), or `nil` when CoreAudio will not
    /// list its client processes.
    nonisolated static func capturingInputProcessBundleIDs() -> [String]? {
        guard let processes = audioProcessObjectIDs() else { return nil }
        var capturing: [String] = []
        for process in processes {
            var inputAddress = AudioObjectPropertyAddress(
                mSelector: kAudioProcessPropertyIsRunningInput,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            var running: UInt32 = 0
            var valueSize = UInt32(MemoryLayout<UInt32>.size)
            guard AudioObjectGetPropertyData(
                process, &inputAddress, 0, nil, &valueSize, &running
            ) == noErr, running != 0 else { continue }
            capturing.append(audioProcessBundleID(process) ?? "")
        }
        return capturing
    }

    nonisolated static func audioProcessBundleID(_ process: AudioObjectID) -> String? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioProcessPropertyBundleID,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var unmanaged: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(
            process, &address, 0, nil, &size, &unmanaged
        ) == noErr, let cfString = unmanaged?.takeRetainedValue() else {
            return nil
        }
        return cfString as String
    }

    nonisolated static func audioProcessObjectIDs() -> [AudioObjectID]? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyProcessObjectList,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(
            AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size
        ) == noErr else { return nil }
        guard size > 0 else { return [] }

        var processes = [AudioObjectID](
            repeating: 0,
            count: Int(size) / MemoryLayout<AudioObjectID>.size
        )
        guard AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &processes
        ) == noErr else { return nil }
        return processes
    }

    nonisolated static func audioDeviceIDs() -> [AudioDeviceID] {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(
            AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size
        ) == noErr, size > 0 else { return [] }

        let count = Int(size) / MemoryLayout<AudioDeviceID>.size
        var devices = [AudioDeviceID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &devices
        ) == noErr else { return [] }
        return devices
    }

    nonisolated static func audioDeviceHasInput(_ device: AudioDeviceID) -> Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreams,
            mScope: kAudioDevicePropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        return AudioObjectGetPropertyDataSize(device, &address, 0, nil, &size) == noErr
            && size >= MemoryLayout<AudioStreamID>.size
    }

    nonisolated static func isCameraActive() -> Bool {
        cameraDeviceIDs().contains { device in
            var address = CMIOObjectPropertyAddress(
                mSelector: UInt32(kCMIODevicePropertyDeviceIsRunningSomewhere),
                mScope: UInt32(kCMIOObjectPropertyScopeGlobal),
                mElement: UInt32(kCMIOObjectPropertyElementMain)
            )
            var running: UInt32 = 0
            let size = UInt32(MemoryLayout<UInt32>.size)
            var used: UInt32 = 0
            let status = CMIOObjectGetPropertyData(
                device, &address, 0, nil, size, &used, &running
            )
            return status == noErr && used == size && running != 0
        }
    }

    nonisolated static func cameraDeviceIDs() -> [CMIODeviceID] {
        var address = CMIOObjectPropertyAddress(
            mSelector: UInt32(kCMIOHardwarePropertyDevices),
            mScope: UInt32(kCMIOObjectPropertyScopeGlobal),
            mElement: UInt32(kCMIOObjectPropertyElementMain)
        )
        var size: UInt32 = 0
        guard CMIOObjectGetPropertyDataSize(
            CMIOObjectID(kCMIOObjectSystemObject), &address, 0, nil, &size
        ) == noErr, size > 0 else { return [] }

        let count = Int(size) / MemoryLayout<CMIODeviceID>.size
        var devices = [CMIODeviceID](repeating: 0, count: count)
        var used: UInt32 = 0
        guard CMIOObjectGetPropertyData(
            CMIOObjectID(kCMIOObjectSystemObject), &address, 0, nil, size, &used, &devices
        ) == noErr else { return [] }
        return Array(devices.prefix(Int(used) / MemoryLayout<CMIODeviceID>.size))
    }
}

// MARK: - Hardware listener monitor

/// Owns CoreAudio and CoreMediaIO property listeners on a private serial queue
/// so device and process state changes arrive asynchronously off the main thread.
private final class PrivacyHardwareMonitor: @unchecked Sendable {

    private let queue = DispatchQueue(label: "com.bondex.notch.privacy", qos: .utility)
    private var isActive = false
    private var onUpdate: (@Sendable (PrivacyActivityState) -> Void)?
    private var pendingRead: DispatchWorkItem?

    private var audioSystemListeners: [(
        address: AudioObjectPropertyAddress,
        block: AudioObjectPropertyListenerBlock
    )] = []
    private var audioProcessListeners: [AudioObjectID: AudioObjectPropertyListenerBlock] = [:]
    private var audioInputDeviceListeners: [AudioDeviceID: AudioObjectPropertyListenerBlock] = [:]
    private var cameraListListener: CMIOObjectPropertyListenerBlock?
    private var cameraDeviceListeners: [CMIODeviceID: CMIOObjectPropertyListenerBlock] = [:]

    func start(onUpdate: @escaping @Sendable (PrivacyActivityState) -> Void) {
        queue.async { [weak self] in
            guard let self else { return }
            self.teardownLocked()
            self.isActive = true
            self.onUpdate = onUpdate
            self.installListenersLocked()
            self.emitCurrentStateLocked()
        }
    }

    func stop() {
        queue.async { [weak self] in
            self?.teardownLocked()
        }
    }

    func scheduleRead() {
        queue.async { [weak self] in
            self?.coalesceReadLocked()
        }
    }

    // MARK: Listeners (queue-confined)

    private func installListenersLocked() {
        let processListAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyProcessObjectList,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        addAudioSystemListener(address: processListAddress) { [weak self] in
            self?.syncAudioProcessListenersLocked()
            self?.coalesceReadLocked()
        }

        let devicesAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        addAudioSystemListener(address: devicesAddress) { [weak self] in
            self?.syncAudioInputDeviceListenersLocked()
            self?.coalesceReadLocked()
        }

        var cameraListAddress = CMIOObjectPropertyAddress(
            mSelector: UInt32(kCMIOHardwarePropertyDevices),
            mScope: UInt32(kCMIOObjectPropertyScopeGlobal),
            mElement: UInt32(kCMIOObjectPropertyElementMain)
        )
        let cameraBlock: CMIOObjectPropertyListenerBlock = { [weak self] _, _ in
            self?.syncCameraDeviceListenersLocked()
            self?.coalesceReadLocked()
        }
        if CMIOObjectAddPropertyListenerBlock(
            CMIOObjectID(kCMIOObjectSystemObject),
            &cameraListAddress,
            queue,
            cameraBlock
        ) == noErr {
            cameraListListener = cameraBlock
        }

        syncAudioProcessListenersLocked()
        syncAudioInputDeviceListenersLocked()
        syncCameraDeviceListenersLocked()
    }

    private func addAudioSystemListener(
        address: AudioObjectPropertyAddress,
        handler: @escaping () -> Void
    ) {
        var mutableAddress = address
        let block: AudioObjectPropertyListenerBlock = { _, _ in handler() }
        if AudioObjectAddPropertyListenerBlock(
            AudioObjectID(kAudioObjectSystemObject),
            &mutableAddress,
            queue,
            block
        ) == noErr {
            audioSystemListeners.append((address, block))
        }
    }

    private func syncAudioProcessListenersLocked() {
        guard isActive else { return }
        let current = Set(PrivacyActivityService.audioProcessObjectIDs() ?? [])
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioProcessPropertyIsRunningInput,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        for (process, block) in audioProcessListeners where !current.contains(process) {
            _ = AudioObjectRemovePropertyListenerBlock(process, &address, queue, block)
            audioProcessListeners.removeValue(forKey: process)
        }
        for process in current where audioProcessListeners[process] == nil {
            let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
                self?.coalesceReadLocked()
            }
            if AudioObjectAddPropertyListenerBlock(process, &address, queue, block) == noErr {
                audioProcessListeners[process] = block
            }
        }
    }

    private func syncAudioInputDeviceListenersLocked() {
        guard isActive else { return }
        let current = Set(
            PrivacyActivityService.audioDeviceIDs().filter(PrivacyActivityService.audioDeviceHasInput)
        )
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDeviceIsRunningSomewhere,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        for (device, block) in audioInputDeviceListeners where !current.contains(device) {
            _ = AudioObjectRemovePropertyListenerBlock(device, &address, queue, block)
            audioInputDeviceListeners.removeValue(forKey: device)
        }
        for device in current where audioInputDeviceListeners[device] == nil {
            let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
                self?.coalesceReadLocked()
            }
            if AudioObjectAddPropertyListenerBlock(device, &address, queue, block) == noErr {
                audioInputDeviceListeners[device] = block
            }
        }
    }

    private func syncCameraDeviceListenersLocked() {
        guard isActive else { return }
        let current = Set(PrivacyActivityService.cameraDeviceIDs())
        var address = CMIOObjectPropertyAddress(
            mSelector: UInt32(kCMIODevicePropertyDeviceIsRunningSomewhere),
            mScope: UInt32(kCMIOObjectPropertyScopeGlobal),
            mElement: UInt32(kCMIOObjectPropertyElementMain)
        )

        for (device, block) in cameraDeviceListeners where !current.contains(device) {
            _ = CMIOObjectRemovePropertyListenerBlock(device, &address, queue, block)
            cameraDeviceListeners.removeValue(forKey: device)
        }
        for device in current where cameraDeviceListeners[device] == nil {
            let block: CMIOObjectPropertyListenerBlock = { [weak self] _, _ in
                self?.coalesceReadLocked()
            }
            if CMIOObjectAddPropertyListenerBlock(device, &address, queue, block) == noErr {
                cameraDeviceListeners[device] = block
            }
        }
    }

    private func coalesceReadLocked() {
        guard isActive else { return }
        pendingRead?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.emitCurrentStateLocked()
        }
        pendingRead = work
        queue.asyncAfter(deadline: .now() + 0.05, execute: work)
    }

    private func emitCurrentStateLocked() {
        guard isActive, let onUpdate else { return }
        let state = PrivacyActivityState(
            microphoneActive: PrivacyActivityService.isMicrophoneActive(),
            cameraActive: PrivacyActivityService.isCameraActive()
        )
        onUpdate(state)
    }

    private func teardownLocked() {
        isActive = false
        onUpdate = nil
        pendingRead?.cancel()
        pendingRead = nil

        for entry in audioSystemListeners {
            var address = entry.address
            _ = AudioObjectRemovePropertyListenerBlock(
                AudioObjectID(kAudioObjectSystemObject),
                &address,
                queue,
                entry.block
            )
        }
        audioSystemListeners.removeAll()

        var processAddress = AudioObjectPropertyAddress(
            mSelector: kAudioProcessPropertyIsRunningInput,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        for (process, block) in audioProcessListeners {
            _ = AudioObjectRemovePropertyListenerBlock(process, &processAddress, queue, block)
        }
        audioProcessListeners.removeAll()

        var audioDeviceAddress = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDeviceIsRunningSomewhere,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        for (device, block) in audioInputDeviceListeners {
            _ = AudioObjectRemovePropertyListenerBlock(device, &audioDeviceAddress, queue, block)
        }
        audioInputDeviceListeners.removeAll()

        if let block = cameraListListener {
            var address = CMIOObjectPropertyAddress(
                mSelector: UInt32(kCMIOHardwarePropertyDevices),
                mScope: UInt32(kCMIOObjectPropertyScopeGlobal),
                mElement: UInt32(kCMIOObjectPropertyElementMain)
            )
            _ = CMIOObjectRemovePropertyListenerBlock(
                CMIOObjectID(kCMIOObjectSystemObject),
                &address,
                queue,
                block
            )
            cameraListListener = nil
        }

        var cameraAddress = CMIOObjectPropertyAddress(
            mSelector: UInt32(kCMIODevicePropertyDeviceIsRunningSomewhere),
            mScope: UInt32(kCMIOObjectPropertyScopeGlobal),
            mElement: UInt32(kCMIOObjectPropertyElementMain)
        )
        for (device, block) in cameraDeviceListeners {
            _ = CMIOObjectRemovePropertyListenerBlock(device, &cameraAddress, queue, block)
        }
        cameraDeviceListeners.removeAll()
    }
}
