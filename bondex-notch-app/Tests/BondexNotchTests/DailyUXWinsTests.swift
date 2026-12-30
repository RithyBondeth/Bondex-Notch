import AppKit
import CoreAudio
import UniformTypeIdentifiers
import XCTest
@testable import BondexNotch

// MARK: - Microphone Mute & Input Switcher

@MainActor
final class MicrophoneRoutingTests: XCTestCase {

    func testInputDeviceSymbolMapping() {
        XCTAssertEqual(
            AudioInputDevice.symbolName(
                forName: "AirPods Pro",
                transportType: kAudioDeviceTransportTypeBluetooth
            ),
            "airpodspro"
        )
        XCTAssertEqual(
            AudioInputDevice.symbolName(
                forName: "Rithy's iPhone Microphone",
                transportType: kAudioDeviceTransportTypeBuiltIn
            ),
            "iphone"
        )
        XCTAssertEqual(
            AudioInputDevice.symbolName(
                forName: "Shure MV7",
                transportType: kAudioDeviceTransportTypeUSB
            ),
            "music.mic"
        )
        XCTAssertEqual(
            AudioInputDevice.symbolName(
                forName: "MacBook Pro Microphone",
                transportType: kAudioDeviceTransportTypeBuiltIn
            ),
            "laptopcomputer"
        )
    }

    func testSortedInputDevicesPlacesDefaultFirstThenAlphabetical() {
        let devices = [
            AudioInputDevice(
                id: 3, uid: "usb", name: "Shure MV7",
                transportType: kAudioDeviceTransportTypeUSB,
                isDefault: false, supportsVolume: true, supportsMute: true
            ),
            AudioInputDevice(
                id: 1, uid: "airpods", name: "AirPods Pro",
                transportType: kAudioDeviceTransportTypeBluetooth,
                isDefault: false, supportsVolume: true, supportsMute: false
            ),
            AudioInputDevice(
                id: 2, uid: "builtin", name: "MacBook Pro Mic",
                transportType: kAudioDeviceTransportTypeBuiltIn,
                isDefault: true, supportsVolume: true, supportsMute: true
            )
        ]

        let sorted = AudioRoutingService.sortedInputDevices(devices)
        XCTAssertEqual(sorted.map(\.name), ["MacBook Pro Mic", "AirPods Pro", "Shure MV7"])
    }

    func testMicMuteSavesAndRestoresVolumeAndFiresCallback() async throws {
        let state = InputAudioMockState()
        let service = AudioRoutingService(
            readSnapshot: { .empty },
            selectDevice: { _ in false },
            setVolume: { _ in false },
            setMute: { _ in false },
            readInputSnapshot: { state.snapshot() },
            selectInputDevice: { id in state.select(id) },
            setInputVolume: { level in state.setVolume(level) },
            setInputMute: { muted in state.setMute(muted) }
        )

        var notifications: [(Bool, String?)] = []
        service.onMicMuteChanged = { muted, name in
            notifications.append((muted, name))
        }

        service.start()
        try await Task.sleep(nanoseconds: 100_000_000)

        XCTAssertEqual(service.currentInputDevice?.id, 100)
        XCTAssertEqual(service.inputVolume, 0.72, accuracy: 0.001)
        XCTAssertFalse(service.isMicMuted)

        // Mute saves the prior 72% level, drops gain to 0, and notifies.
        XCTAssertTrue(service.toggleInputMute())
        XCTAssertTrue(service.isMicMuted)
        XCTAssertEqual(service.inputVolume, 0.0, accuracy: 0.001)
        XCTAssertEqual(notifications.count, 1)
        XCTAssertEqual(notifications.last?.0, true)
        XCTAssertEqual(notifications.last?.1, "MacBook Pro Mic")

        try await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertTrue(service.micMuteConfirmed)

        // Unmute restores the exact prior 72% input volume.
        XCTAssertFalse(service.toggleInputMute())
        XCTAssertFalse(service.isMicMuted)
        XCTAssertEqual(service.inputVolume, 0.72, accuracy: 0.001)
        XCTAssertEqual(notifications.count, 2)
        XCTAssertEqual(notifications.last?.0, false)

        // Raising volume directly while muted also unmutes cleanly.
        _ = service.setInputMuted(true)
        service.setInputVolume(0.85)
        XCTAssertFalse(service.isMicMuted)
        XCTAssertEqual(service.inputVolume, 0.85, accuracy: 0.001)

        // Switching input device updates default immediately.
        XCTAssertTrue(service.selectInputDevice(200))
        XCTAssertEqual(service.currentInputDevice?.id, 200)

        service.stop()
    }
}

private final class InputAudioMockState: @unchecked Sendable {
    private let lock = NSLock()
    var selectedID: UInt32 = 100
    var volume: Double = 0.72
    var isMuted = false

    func snapshot() -> AudioInputSnapshot {
        lock.lock()
        defer { lock.unlock() }
        return AudioInputSnapshot(
            devices: [
                AudioInputDevice(
                    id: 100, uid: "builtin-mic", name: "MacBook Pro Mic",
                    transportType: kAudioDeviceTransportTypeBuiltIn,
                    isDefault: selectedID == 100, supportsVolume: true, supportsMute: true
                ),
                AudioInputDevice(
                    id: 200, uid: "usb-mic", name: "Shure MV7",
                    transportType: kAudioDeviceTransportTypeUSB,
                    isDefault: selectedID == 200, supportsVolume: true, supportsMute: true
                )
            ],
            defaultDeviceID: selectedID,
            volume: volume,
            isMuted: isMuted,
            canSetVolume: true,
            canSetMute: true,
            muteConfirmed: true
        )
    }

    func select(_ id: UInt32) -> Bool {
        lock.lock()
        selectedID = id
        lock.unlock()
        return true
    }

    func setVolume(_ level: Double) -> Bool {
        lock.lock()
        volume = min(max(level, 0), 1)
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

// MARK: - Pre-Meeting Camera Mirror

@MainActor
final class CameraMirrorTests: XCTestCase {

    private var suite: String!
    private var defaults: UserDefaults!

    override func setUp() async throws {
        suite = "com.bondex.notch.tests.camera-mirror.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suite)
    }

    func testCameraMirrorCyclesDevicesAndDismissesOnCollapseOrLock() throws {
        let env = AppEnvironment(
            screen: try XCTUnwrap(NSScreen.main),
            defaults: defaults
        )
        env.activatesServices = false
        env.cameraMirror.seedForPreview(presented: false)

        env.notch.expand()
        env.cameraMirror.present()
        XCTAssertTrue(env.cameraMirror.isPresented)
        XCTAssertTrue(env.cameraMirror.isRunning)
        XCTAssertEqual(env.cameraMirror.selectedCameraID, "facetime")

        env.cameraMirror.cycleCamera()
        XCTAssertEqual(env.cameraMirror.selectedCameraID, "iphone")
        env.cameraMirror.cycleCamera()
        XCTAssertEqual(env.cameraMirror.selectedCameraID, "facetime")

        // Collapsing the notch dismisses the mirror automatically.
        env.notch.collapse()
        XCTAssertFalse(env.cameraMirror.isPresented)
        XCTAssertFalse(env.cameraMirror.isRunning)

        // Screen lock also immediately turns off the mirror.
        env.notch.expand()
        env.cameraMirror.present()
        XCTAssertTrue(env.cameraMirror.isPresented)
        env.setScreenLocked(true)
        XCTAssertFalse(env.cameraMirror.isPresented)
    }
}

// MARK: - Clipboard Power-Ups

@MainActor
final class ClipboardPowerUpsTests: XCTestCase {

    private var pasteboard: NSPasteboard!

    override func setUp() async throws {
        pasteboard = NSPasteboard(name: .init("BondexClipboardPower-\(UUID().uuidString)"))
        pasteboard.clearContents()
    }

    override func tearDown() async throws {
        pasteboard.releaseGlobally()
    }

    func testURLCleanerStripsTrackingParamsAndKeepsMeaningfulParams() {
        let dirty = "https://www.youtube.com/watch?v=dQw4w9WgXcQ&si=abcdef&utm_source=twitter&utm_medium=social&t=42"
        XCTAssertEqual(
            ClipboardURLCleaner.clean(dirty),
            "https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=42"
        )

        let onlyTracking = "https://example.com/article?fbclid=12345&gclid=999&utm_campaign=launch"
        XCTAssertEqual(
            ClipboardURLCleaner.clean(onlyTracking),
            "https://example.com/article"
        )

        // Already-clean URLs and non-URLs return nil.
        XCTAssertNil(ClipboardURLCleaner.clean("https://example.com/article?page=2"))
        XCTAssertNil(ClipboardURLCleaner.clean("just some plain text"))
        XCTAssertNil(ClipboardURLCleaner.clean("file:///tmp/test.txt?utm_source=x"))
    }

    func testNormalizePlainTextRemovesInvisibleFormattingCharacters() {
        let formatted = "\u{FEFF}Hello\u{00A0}world\u{200B}\u{2028}Line two\u{2029}Para two"
        XCTAssertEqual(
            ClipboardURLCleaner.normalizePlainText(formatted),
            "Hello world\nLine two\n\nPara two"
        )
    }

    private func writeText(_ value: String) {
        pasteboard.clearContents()
        pasteboard.setString(value, forType: .string)
    }

    func testCopyCleanURLAndAutoCleanUpdatePasteboardAndHistory() throws {
        let service = ClipboardHistoryService(pasteboard: pasteboard)
        let dirty = "https://bondeth.dev/notch?utm_source=github&ref_src=x&tab=docs"
        writeText(dirty)
        service.captureIfChanged()

        let item = try XCTUnwrap(service.items.first)
        XCTAssertEqual(item.cleanedURL, "https://bondeth.dev/notch?tab=docs")

        let cleaned = service.copyCleanURL(item)
        XCTAssertEqual(cleaned, "https://bondeth.dev/notch?tab=docs")
        XCTAssertEqual(pasteboard.string(forType: .string), "https://bondeth.dev/notch?tab=docs")
        XCTAssertNil(service.items.first?.cleanedURL)

        // With auto-clean enabled, newly copied dirty links are sanitized immediately.
        service.autoCleanCopiedURLs = true
        writeText("https://example.com/post?fbclid=xyz987")
        service.captureIfChanged()

        XCTAssertEqual(pasteboard.string(forType: .string), "https://example.com/post")
        XCTAssertEqual(service.items.first?.title, "https://example.com/post")
    }

    func testClearSystemPasteboardAndSleepLockAutoClearKeepHistoryIntact() {
        let service = ClipboardHistoryService(pasteboard: pasteboard)
        service.autoClearPolicy = .onSleepOrLock

        writeText("Confidential token draft")
        service.captureIfChanged()
        XCTAssertEqual(service.items.count, 1)
        XCTAssertEqual(pasteboard.string(forType: .string), "Confidential token draft")

        service.handleSleepOrLock()
        XCTAssertNil(pasteboard.string(forType: .string))
        XCTAssertEqual(service.items.count, 1, "Saved session history stays intact after system clipboard auto-clear")
    }

    func testCopyPlainTextWritesNormalizedString() throws {
        let service = ClipboardHistoryService(pasteboard: pasteboard)
        writeText("Hello\u{00A0}Bondex\u{200B}")
        service.captureIfChanged()

        let item = try XCTUnwrap(service.items.first)
        XCTAssertTrue(service.copyPlainText(item))
        XCTAssertEqual(pasteboard.string(forType: .string), "Hello Bondex")
    }
}

// MARK: - Shelf Links & Text Drops

@MainActor
final class ShelfLinksAndTextTests: XCTestCase {

    private var suite: String!
    private var defaults: UserDefaults!

    override func setUp() async throws {
        suite = "com.bondex.notch.tests.shelf-rich.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suite)
    }

    func testResolvePayloadsHandlesWebLinksAndPlainText() async throws {
        let service = ShelfService(events: EventCenter())
        let linkURL = try XCTUnwrap(URL(string: "https://github.com/RithyBondeth/Bondex-Notch"))
        let urlProvider = NSItemProvider(object: linkURL as NSURL)
        let textProvider = NSItemProvider(object: "Deploy after Friday review" as NSString)
        let linkInTextProvider = NSItemProvider(object: "https://apple.com/macos" as NSString)

        let payloads = await service.resolvePayloads(providers: [urlProvider, textProvider, linkInTextProvider])
        XCTAssertEqual(payloads, [
            .link(linkURL),
            .text("Deploy after Friday review"),
            .link(URL(string: "https://apple.com/macos")!)
        ])
    }

    func testLinksAndTextDeduplicatePersistAndCopyCleanly() throws {
        let service = ShelfService(events: EventCenter(), defaults: defaults)
        let dirtyLink = try XCTUnwrap(URL(string: "https://example.com/launch?utm_source=demo&id=7"))

        XCTAssertTrue(service.add(link: dirtyLink))
        XCTAssertFalse(service.add(link: dirtyLink), "Duplicate link should be ignored")
        XCTAssertTrue(service.add(text: "Quick standup note"))
        XCTAssertFalse(service.add(text: "   "), "Whitespace-only text should be ignored")
        XCTAssertFalse(service.add(link: URL(string: "javascript:alert(1)")!), "Non-http links should be rejected")

        let pasteboard = NSPasteboard(name: .init("BondexShelfRichPB-\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }

        let linkItem = try XCTUnwrap(service.items.first(where: \.isLink))
        XCTAssertEqual(linkItem.name, "example.com")
        XCTAssertEqual(service.copyCleanLink(linkItem, pasteboard: pasteboard), "https://example.com/launch?id=7")
        XCTAssertEqual(pasteboard.string(forType: .string), "https://example.com/launch?id=7")

        let textItem = try XCTUnwrap(service.items.first(where: \.isText))
        service.copyContent(textItem, pasteboard: pasteboard)
        XCTAssertEqual(pasteboard.string(forType: .string), "Quick standup note")

        // Relaunch restores both link and text items.
        let restored = ShelfService(events: EventCenter(), defaults: defaults)
        XCTAssertEqual(restored.items.count, 2)
        XCTAssertTrue(restored.items.contains(where: { $0.linkURL == dirtyLink }))
        XCTAssertTrue(restored.items.contains(where: { $0.textContent == "Quick standup note" }))
    }
}
