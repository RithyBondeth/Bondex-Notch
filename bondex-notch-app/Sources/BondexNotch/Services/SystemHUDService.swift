import AppKit
import AudioToolbox
import CoreGraphics
import CoreAudio
import IOKit.graphics
import IOKit.hidsystem

/// Watches the Mac's hardware-control keys and CoreAudio output properties and
/// turns changes into compact notch feedback. It observes rather than consumes
/// events, so macOS remains the authority that actually changes volume and
/// brightness.
@MainActor
final class SystemHUDService: ObservableObject {

    @Published private(set) var displayBrightness: Double?
    @Published private(set) var canControlDisplayBrightness = false

    var onPresentation: ((SystemHUDPresentation) -> Void)?

    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var flagsGlobalMonitor: Any?
    private var flagsLocalMonitor: Any?
    /// Used only as a fallback if CoreAudio refuses to register a listener.
    private var fallbackPollTimer: Timer?
    private let audioQueue = DispatchQueue(
        label: "com.bondex.notch.system-hud.audio",
        qos: .utility
    )
    private var defaultOutputListener: AudioObjectPropertyListenerBlock?
    private var observedOutputDevice: AudioDeviceID = 0
    private var devicePropertyListeners: [(
        address: AudioObjectPropertyAddress,
        block: AudioObjectPropertyListenerBlock
    )] = []
    private var volumeKeyWorkItem: DispatchWorkItem?
    private var brightnessSettleWorkItem: DispatchWorkItem?
    private var lastBrightnessKeyAt: Date?
    private var isStarted = false
    private var generation = 0

    private var lastVolume = 0.5
    private var lastMuted = false
    private var lastDisplayBrightness = 0.5
    private var lastKeyboardBrightness = 0.5
    private var lastCapsLockOn = false
    private var observedVolume: (level: Double, isMuted: Bool)?
    private var previousBattery: SystemSnapshot?

    /// True while event-driven CoreAudio property listeners are installed.
    var usesEventDrivenAudio: Bool { defaultOutputListener != nil }

    func start() {
        guard !isStarted else { return }
        isStarted = true
        generation &+= 1
        lastCapsLockOn = NSEvent.modifierFlags.contains(.capsLock)

        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .systemDefined) {
            [weak self] event in
            onMainActor { self?.handle(event) }
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .systemDefined) {
            [weak self] event in
            self?.handle(event)
            return event
        }
        flagsGlobalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) {
            [weak self] event in
            onMainActor { self?.handleFlagsChanged(event) }
        }
        flagsLocalMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) {
            [weak self] event in
            self?.handleFlagsChanged(event)
            return event
        }

        // Baseline read once at start, off the main thread. Brightness is never
        // polled on a timer — ambient light shifts would only waste wakeups,
        // and brightness feedback is triggered strictly by brightness keys.
        let currentGeneration = generation
        audioQueue.async { [weak self] in
            let volume = Self.readVolume()
            let brightness = Self.readDisplayBrightness()
            let writable = brightness != nil && Self.canWriteDisplayBrightness()
            onMainActor {
                guard let self, self.isStarted, self.generation == currentGeneration else { return }
                if let volume {
                    self.observedVolume = volume
                    self.lastVolume = volume.level
                    self.lastMuted = volume.isMuted
                }
                if let brightness {
                    self.lastDisplayBrightness = brightness
                    self.displayBrightness = brightness
                    self.canControlDisplayBrightness = writable
                }
            }
        }

        // Global media-key monitors may be withheld without Input Monitoring,
        // and Control Center / external keyboards also change output volume.
        // CoreAudio property listeners report those transitions immediately
        // with zero background polling wakeups.
        if !installAudioListeners() {
            let timer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
                onMainActor { self?.pollVolumeFallback() }
            }
            timer.tolerance = 0.25
            RunLoop.main.add(timer, forMode: .common)
            fallbackPollTimer = timer
        }
    }

    func stop() {
        guard isStarted || globalMonitor != nil || localMonitor != nil else { return }
        isStarted = false
        generation &+= 1
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        if let flagsGlobalMonitor { NSEvent.removeMonitor(flagsGlobalMonitor) }
        if let flagsLocalMonitor { NSEvent.removeMonitor(flagsLocalMonitor) }
        globalMonitor = nil
        localMonitor = nil
        flagsGlobalMonitor = nil
        flagsLocalMonitor = nil
        removeAudioListeners()
        fallbackPollTimer?.invalidate()
        fallbackPollTimer = nil
        volumeKeyWorkItem?.cancel()
        volumeKeyWorkItem = nil
        brightnessSettleWorkItem?.cancel()
        brightnessSettleWorkItem = nil
        lastBrightnessKeyAt = nil
        observedVolume = nil
        previousBattery = nil
    }

    /// Reads the current built-in display brightness once (e.g. when the
    /// System tab opens) so the inline slider reflects any ambient-light shift.
    func refreshDisplayBrightness() {
        let currentGeneration = generation
        audioQueue.async { [weak self] in
            let brightness = Self.readDisplayBrightness()
            let writable = brightness != nil && Self.canWriteDisplayBrightness()
            onMainActor {
                guard let self, self.generation == currentGeneration else { return }
                if let brightness {
                    self.lastDisplayBrightness = brightness
                    self.displayBrightness = brightness
                    self.canControlDisplayBrightness = writable
                }
            }
        }
    }

    /// Sets the built-in display brightness from the interactive System tab slider.
    func setDisplayBrightness(_ value: Double) {
        let clamped = Self.clamp(value)
        lastDisplayBrightness = clamped
        displayBrightness = clamped
        audioQueue.async {
            _ = Self.writeDisplayBrightness(clamped)
        }
    }

    func seedDisplayBrightnessForPreview(_ value: Double) {
        displayBrightness = Self.clamp(value)
        lastDisplayBrightness = Self.clamp(value)
        canControlDisplayBrightness = true
    }

    // MARK: CoreAudio listeners

    private func installAudioListeners() -> Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            onMainActor { self?.defaultOutputDeviceChanged() }
        }
        let status = AudioObjectAddPropertyListenerBlock(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            audioQueue,
            block
        )
        guard status == noErr else { return false }
        defaultOutputListener = block
        attachOutputDeviceListeners(announceBaseline: false)
        return true
    }

    private func removeAudioListeners() {
        detachOutputDeviceListeners()
        if let block = defaultOutputListener {
            var address = AudioObjectPropertyAddress(
                mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            _ = AudioObjectRemovePropertyListenerBlock(
                AudioObjectID(kAudioObjectSystemObject),
                &address,
                audioQueue,
                block
            )
            defaultOutputListener = nil
        }
    }

    private func defaultOutputDeviceChanged() {
        guard isStarted else { return }
        detachOutputDeviceListeners()
        attachOutputDeviceListeners(announceBaseline: false)
    }

    private func attachOutputDeviceListeners(announceBaseline: Bool) {
        guard let device = Self.defaultOutputDeviceID() else { return }
        observedOutputDevice = device

        let selectors: [AudioObjectPropertySelector] = [
            kAudioDevicePropertyVolumeScalar,
            kAudioDevicePropertyMute,
            kAudioHardwareServiceDeviceProperty_VirtualMainVolume
        ]
        for selector in selectors {
            var address = AudioObjectPropertyAddress(
                mSelector: selector,
                mScope: kAudioObjectPropertyScopeOutput,
                mElement: kAudioObjectPropertyElementWildcard
            )
            let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
                self?.readVolumeFromAudioQueue(announceChanges: true)
            }
            if AudioObjectAddPropertyListenerBlock(device, &address, audioQueue, block) == noErr {
                devicePropertyListeners.append((address, block))
            }
        }
        readVolumeFromAudioQueue(announceChanges: announceBaseline)
    }

    private func detachOutputDeviceListeners() {
        guard observedOutputDevice != 0 else {
            devicePropertyListeners.removeAll()
            return
        }
        let device = observedOutputDevice
        for entry in devicePropertyListeners {
            var address = entry.address
            _ = AudioObjectRemovePropertyListenerBlock(device, &address, audioQueue, entry.block)
        }
        devicePropertyListeners.removeAll()
        observedOutputDevice = 0
    }

    private nonisolated func readVolumeFromAudioQueue(announceChanges: Bool) {
        let volume = Self.readVolume()
        onMainActor { [weak self] in
            guard let self, self.isStarted, let volume else { return }
            self.applyObservedVolume(volume, announceChanges: announceChanges)
        }
    }

    private func pollVolumeFallback() {
        let currentGeneration = generation
        audioQueue.async { [weak self] in
            let volume = Self.readVolume()
            onMainActor {
                guard let self, self.isStarted, self.generation == currentGeneration,
                      let volume else { return }
                self.applyObservedVolume(volume, announceChanges: true)
            }
        }
    }

    private func applyObservedVolume(
        _ volume: (level: Double, isMuted: Bool),
        announceChanges: Bool
    ) {
        if announceChanges, let previous = observedVolume,
           abs(volume.level - previous.level) >= 0.005 || volume.isMuted != previous.isMuted {
            present(.init(
                kind: .volume,
                level: volume.level,
                isMuted: volume.isMuted
            ))
        }
        observedVolume = volume
        lastVolume = volume.level
        lastMuted = volume.isMuted
    }

    /// Called by the power-source monitor. The first sample establishes a
    /// baseline; subsequent power-source transitions deserve feedback, ordinary
    /// one-percent discharge steps do not.
    func updateBattery(_ snapshot: SystemSnapshot) {
        defer { previousBattery = snapshot }
        guard let previous = previousBattery,
              let level = snapshot.batteryLevel,
              previous.batteryLevel != nil else { return }

        guard snapshot.isPluggedIn != previous.isPluggedIn
                || snapshot.isCharging != previous.isCharging else { return }

        let detail: String
        if snapshot.isCharging {
            detail = "Charging"
        } else if snapshot.isPluggedIn {
            detail = level >= 0.99 ? "Charged" : "Plugged in"
        } else {
            detail = "On battery"
        }
        present(.init(
            kind: .battery,
            level: level,
            isActive: snapshot.isCharging || snapshot.isPluggedIn,
            detail: detail
        ))
    }

    private func handleFlagsChanged(_ event: NSEvent) {
        let isCapsLock = event.modifierFlags.contains(.capsLock)
        guard isCapsLock != lastCapsLockOn else { return }
        lastCapsLockOn = isCapsLock
        present(.init(
            kind: .capsLock,
            isActive: isCapsLock,
            detail: isCapsLock ? "On" : "Off"
        ))
    }

    private func handle(_ event: NSEvent) {
        // 8 is NX_SUBTYPE_AUX_CONTROL_BUTTONS. The lower word contains the key
        // state; 0xA is key down (including key-repeat), 0xB is key up.
        guard event.subtype.rawValue == 8 else { return }
        let data = event.data1
        let keyType = Int32((data & 0xFFFF_0000) >> 16)
        let keyState = Int((data & 0x0000_FF00) >> 8)
        guard keyState == 0xA else { return }

        switch keyType {
        case NX_KEYTYPE_SOUND_UP:
            showVolume(fallbackDelta: 1.0 / 16.0)
        case NX_KEYTYPE_SOUND_DOWN:
            showVolume(fallbackDelta: -1.0 / 16.0)
        case NX_KEYTYPE_MUTE:
            showVolume(fallbackDelta: 0)
        case NX_KEYTYPE_BRIGHTNESS_UP:
            showDisplayBrightness(delta: 1.0 / 16.0)
        case NX_KEYTYPE_BRIGHTNESS_DOWN:
            showDisplayBrightness(delta: -1.0 / 16.0)
        case NX_KEYTYPE_ILLUMINATION_UP:
            lastKeyboardBrightness = Self.clamp(lastKeyboardBrightness + 1.0 / 16.0)
            present(.init(kind: .keyboardBrightness, level: lastKeyboardBrightness))
        case NX_KEYTYPE_ILLUMINATION_DOWN:
            lastKeyboardBrightness = Self.clamp(lastKeyboardBrightness - 1.0 / 16.0)
            present(.init(kind: .keyboardBrightness, level: lastKeyboardBrightness))
        default:
            break
        }
    }

    private func showVolume(fallbackDelta: Double) {
        // The system handles the same event alongside us. Read just after it has
        // applied the change so the percentage matches Sound settings exactly,
        // and still show feedback when pressing Volume Up at 100% or Down at 0%.
        volumeKeyWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.isStarted else { return }
            let state = Self.readVolume()
            let level = state?.level ?? Self.clamp(self.lastVolume + fallbackDelta)
            let muted: Bool
            if let state {
                muted = state.isMuted
            } else if fallbackDelta == 0 {
                muted = !self.lastMuted
            } else {
                muted = false
            }
            self.lastVolume = level
            self.lastMuted = muted
            self.observedVolume = (level, muted)
            self.present(.init(
                kind: .volume,
                level: level,
                isMuted: muted
            ))
        }
        volumeKeyWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.045, execute: work)
    }

    /// macOS animates a brightness-key step over a couple of hundred
    /// milliseconds, so a read straight after the key lands mid-fade. The HUD
    /// shows where the step is heading at once, then settles on the value the
    /// system actually reached.
    private func showDisplayBrightness(delta: Double) {
        let now = Date()
        // Re-read the real brightness on the first tap of a sequence so any
        // ambient-light drift since the last key press is reflected accurately,
        // without polling brightness in the background.
        if lastBrightnessKeyAt == nil || now.timeIntervalSince(lastBrightnessKeyAt!) > 0.6,
           let live = Self.readDisplayBrightness() {
            lastDisplayBrightness = live
        }
        lastBrightnessKeyAt = now

        let predicted = Self.clamp(lastDisplayBrightness + delta)
        lastDisplayBrightness = predicted
        displayBrightness = predicted
        present(.init(kind: .brightness, level: predicted))

        brightnessSettleWorkItem?.cancel()
        let currentGeneration = generation
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.isStarted else { return }
            self.audioQueue.async { [weak self] in
                guard let level = Self.readDisplayBrightness() else { return }
                onMainActor {
                    guard let self, self.isStarted, self.generation == currentGeneration else { return }
                    self.lastDisplayBrightness = level
                    self.displayBrightness = level
                    self.present(.init(kind: .brightness, level: level))
                }
            }
        }
        brightnessSettleWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.32, execute: work)
    }

    func present(_ presentation: SystemHUDPresentation) {
        onPresentation?(presentation)
    }

    nonisolated static func clamp(_ value: Double) -> Double { min(max(value, 0), 1) }

    // MARK: Current system values

    private nonisolated static func defaultOutputDeviceID() -> AudioDeviceID? {
        var device = AudioDeviceID(0)
        var deviceSize = UInt32(MemoryLayout<AudioDeviceID>.size)
        var defaultAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject), &defaultAddress,
            0, nil, &deviceSize, &device
        ) == noErr, device != 0 else { return nil }
        return device
    }

    private nonisolated static func readVolume() -> (level: Double, isMuted: Bool)? {
        guard let device = defaultOutputDeviceID() else { return nil }
        let level = readScalar(device: device, selector: kAudioDevicePropertyVolumeScalar)
            ?? readScalar(
                device: device,
                selector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume
            )
        guard let level else { return nil }
        return (Double(level), readMute(device: device))
    }

    private nonisolated static func readMute(device: AudioDeviceID) -> Bool {
        func value(element: AudioObjectPropertyElement) -> UInt32? {
            var address = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyMute,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: element
            )
            guard AudioObjectHasProperty(device, &address) else { return nil }
            var result = UInt32(0)
            var size = UInt32(MemoryLayout<UInt32>.size)
            guard AudioObjectGetPropertyData(
                device, &address, 0, nil, &size, &result
            ) == noErr else { return nil }
            return result
        }

        return (value(element: kAudioObjectPropertyElementMain)
                ?? value(element: 1)
                ?? value(element: 2)
                ?? 0) != 0
    }

    /// Some aggregate/Bluetooth outputs expose volume only per channel, while
    /// built-in speakers expose a main element. Try both and average stereo.
    private nonisolated static func readScalar(
        device: AudioDeviceID,
        selector: AudioObjectPropertySelector
    ) -> Float32? {
        func value(element: AudioObjectPropertyElement) -> Float32? {
            var address = AudioObjectPropertyAddress(
                mSelector: selector,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: element
            )
            guard AudioObjectHasProperty(device, &address) else { return nil }
            var result = Float32(0)
            var size = UInt32(MemoryLayout<Float32>.size)
            guard AudioObjectGetPropertyData(
                device, &address, 0, nil, &size, &result
            ) == noErr else { return nil }
            return result
        }

        if let main = value(element: kAudioObjectPropertyElementMain) { return main }
        let channels = [value(element: 1), value(element: 2)].compactMap { $0 }
        guard !channels.isEmpty else { return nil }
        return channels.reduce(0, +) / Float32(channels.count)
    }

    /// The built-in display's brightness, as the Displays slider shows it.
    ///
    /// Apple silicon Macs have no `IODisplayConnect` service at all — the read
    /// below found nothing on every one of them, so the HUD invented a level
    /// from a 50% starting guess and showed it as fact. The values IORegistry
    /// does publish there are not the slider (`brightness` stays at 50%,
    /// `rawBrightness` is the panel's drive level), and there is no public API
    /// for it. `DisplayServicesGetBrightness` is what the system uses; it is
    /// looked up at run time and only ever read, and if it is missing the
    /// public path is still tried.
    private nonisolated static func readDisplayBrightness() -> Double? {
        readBuiltInDisplayBrightness() ?? readDisplayConnectBrightness()
    }

    private typealias BrightnessReader = @convention(c) (
        CGDirectDisplayID, UnsafeMutablePointer<Float>
    ) -> Int32

    private typealias BrightnessWriter = @convention(c) (
        CGDirectDisplayID, Float
    ) -> Int32

    private nonisolated static let displayServicesBrightness: BrightnessReader? = {
        guard let handle = dlopen(
            "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices",
            RTLD_LAZY
        ), let symbol = dlsym(handle, "DisplayServicesGetBrightness") else { return nil }
        return unsafeBitCast(symbol, to: BrightnessReader.self)
    }()

    private nonisolated static let displayServicesSetBrightness: BrightnessWriter? = {
        guard let handle = dlopen(
            "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices",
            RTLD_LAZY
        ), let symbol = dlsym(handle, "DisplayServicesSetBrightness") else { return nil }
        return unsafeBitCast(symbol, to: BrightnessWriter.self)
    }()

    private nonisolated static func canWriteDisplayBrightness() -> Bool {
        if displayServicesSetBrightness != nil {
            var displays = [CGDirectDisplayID](repeating: 0, count: 16)
            var count: UInt32 = 0
            if CGGetOnlineDisplayList(UInt32(displays.count), &displays, &count) == .success,
               displays.prefix(Int(count)).contains(where: { CGDisplayIsBuiltin($0) != 0 }) {
                return true
            }
        }
        return readDisplayConnectBrightness() != nil
    }

    private nonisolated static func writeDisplayBrightness(_ value: Double) -> Bool {
        let clamped = Float(clamp(value))
        if let write = displayServicesSetBrightness {
            var displays = [CGDirectDisplayID](repeating: 0, count: 16)
            var count: UInt32 = 0
            if CGGetOnlineDisplayList(UInt32(displays.count), &displays, &count) == .success {
                for display in displays.prefix(Int(count)) where CGDisplayIsBuiltin(display) != 0 {
                    if write(display, clamped) == 0 { return true }
                }
            }
        }
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(
            kIOMainPortDefault,
            IOServiceMatching("IODisplayConnect"),
            &iterator
        ) == KERN_SUCCESS else { return false }
        defer { IOObjectRelease(iterator) }

        while true {
            let service = IOIteratorNext(iterator)
            guard service != 0 else { break }
            defer { IOObjectRelease(service) }
            if IODisplaySetFloatParameter(
                service, 0, kIODisplayBrightnessKey as CFString, clamped
            ) == KERN_SUCCESS {
                return true
            }
        }
        return false
    }

    private nonisolated static func readBuiltInDisplayBrightness() -> Double? {
        guard let read = displayServicesBrightness else { return nil }
        var displays = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(UInt32(displays.count), &displays, &count) == .success else {
            return nil
        }
        for display in displays.prefix(Int(count)) where CGDisplayIsBuiltin(display) != 0 {
            var value: Float = 0
            if read(display, &value) == 0, value.isFinite {
                return clamp(Double(value))
            }
        }
        return nil
    }

    /// Intel Macs and displays that still expose the classic parameter.
    private nonisolated static func readDisplayConnectBrightness() -> Double? {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(
            kIOMainPortDefault,
            IOServiceMatching("IODisplayConnect"),
            &iterator
        ) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(iterator) }

        while true {
            let service = IOIteratorNext(iterator)
            guard service != 0 else { break }
            defer { IOObjectRelease(service) }

            var value: Float = 0
            if IODisplayGetFloatParameter(
                service, 0, kIODisplayBrightnessKey as CFString, &value
            ) == KERN_SUCCESS {
                return clamp(Double(value))
            }
        }
        return nil
    }
}
