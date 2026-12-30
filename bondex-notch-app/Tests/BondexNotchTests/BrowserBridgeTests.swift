import Foundation
import XCTest
@testable import BondexNotch

final class BrowserBridgeTests: XCTestCase {

    // MARK: - #1 CoreAudio + JS-free fallback

    func testAudibleTrackSelectsActiveMediaTabAndExtractsYouTubeArtwork() {
        let windows: [BrowserMediaReader.WindowInventory] = [
            .init(
                index: 1,
                activeTab: 2,
                urls: [
                    "https://github.com/RithyBondeth/Bondex-Notch",
                    "https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=12"
                ],
                titles: [
                    "Bondex-Notch",
                    "(2) Never Gonna Give You Up - YouTube"
                ]
            )
        ]

        let track = BrowserMediaReader.audibleTrack(from: windows, in: .dia)
        XCTAssertEqual(track?.source, .dia)
        XCTAssertEqual(track?.title, "Never Gonna Give You Up")
        XCTAssertEqual(track?.artist, "YouTube")
        XCTAssertEqual(track?.isPlaying, true)
        XCTAssertEqual(track?.supportsTransport, false)
        XCTAssertEqual(
            track?.artworkURL?.absoluteString,
            "https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg"
        )
    }

    func testAudibleTrackFallsBackToBackgroundSoleMediaTab() {
        let windows: [BrowserMediaReader.WindowInventory] = [
            .init(
                index: 1,
                activeTab: 1,
                urls: [
                    "https://docs.swift.org/swift-book/",
                    "https://music.youtube.com/watch?v=abcdefghijk"
                ],
                titles: [
                    "Swift Documentation",
                    "Midnight City - YouTube"
                ]
            )
        ]

        let track = BrowserMediaReader.audibleTrack(from: windows, in: .chrome)
        XCTAssertEqual(track?.title, "Midnight City")
        XCTAssertEqual(track?.artist, "YouTube Music")
        XCTAssertEqual(
            track?.artworkURL?.absoluteString,
            "https://i.ytimg.com/vi/abcdefghijk/hqdefault.jpg"
        )
    }

    func testFallbackArtworkSupportsShortsLiveAndYoutuBeLinks() throws {
        XCTAssertEqual(
            BrowserMediaReader.fallbackArtworkURL(
                for: try XCTUnwrap(URL(string: "https://youtu.be/12345678901"))
            )?.absoluteString,
            "https://i.ytimg.com/vi/12345678901/hqdefault.jpg"
        )
        XCTAssertEqual(
            BrowserMediaReader.fallbackArtworkURL(
                for: try XCTUnwrap(URL(string: "https://www.youtube.com/shorts/AbCdEfGhIjK"))
            )?.absoluteString,
            "https://i.ytimg.com/vi/AbCdEfGhIjK/hqdefault.jpg"
        )
        XCTAssertNil(
            BrowserMediaReader.fallbackArtworkURL(
                for: try XCTUnwrap(URL(string: "https://www.youtube.com/watch?v=too-short"))
            )
        )
        XCTAssertNil(
            BrowserMediaReader.fallbackArtworkURL(
                for: try XCTUnwrap(URL(string: "https://example.com/watch?v=12345678901"))
            )
        )
    }

    func testAudioHelperMappingResolvesSafariAndSingleArcCoreBrowser() {
        XCTAssertEqual(
            BrowserAudioMonitor.mappedBrowserBundleID(
                forHelperBundleID: "com.apple.WebKit.GPU",
                runningBundleIDs: ["com.apple.safari"]
            ),
            MediaApp.safari.bundleIdentifier
        )
        XCTAssertEqual(
            BrowserAudioMonitor.mappedBrowserBundleID(
                forHelperBundleID: "company.thebrowser.browser.helper",
                runningBundleIDs: ["company.thebrowser.dia"]
            ),
            MediaApp.dia.bundleIdentifier
        )
        // Ambiguous when both Dia and Arc run simultaneously — leave resolution to PID path.
        XCTAssertNil(
            BrowserAudioMonitor.mappedBrowserBundleID(
                forHelperBundleID: "company.thebrowser.browser.helper",
                runningBundleIDs: ["company.thebrowser.dia", "company.thebrowser.browser"]
            )
        )
    }

    // MARK: - #2 Native Messaging protocol & IPC

    func testNativeMessagingFrameRoundTripAndValidation() throws {
        let payload = Data(#"{"type":"state","track":{"title":"Test"}}"#.utf8)
        let frame = try XCTUnwrap(BrowserBridgeCommand.encodeFrame(payload))
        XCTAssertEqual(frame.count, 4 + payload.count)

        let decoded = try XCTUnwrap(BrowserBridgeCommand.decodeFrame(from: frame))
        XCTAssertEqual(decoded.payload, payload)
        XCTAssertEqual(decoded.consumed, frame.count)

        // Truncated or empty frames must return nil cleanly.
        XCTAssertNil(BrowserBridgeCommand.encodeFrame(Data()))
        XCTAssertNil(BrowserBridgeCommand.decodeFrame(from: frame.prefix(frame.count - 1)))
        XCTAssertNil(BrowserBridgeCommand.decodeFrame(from: Data([0, 0, 0, 0])))
    }

    func testExtensionMediaServiceReadsStatePrioritizesPlayingAndWritesCommands() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("bondex-ext-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let statesDir = BrowserExtensionMediaService.statesDirectory(root: root)
        try FileManager.default.createDirectory(at: statesDir, withIntermediateDirectories: true)

        let now = Date()
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601

        let pausedState = BrowserBridgeState(
            sessionID: "bridge-100",
            pid: getpid(),
            browserBundleID: MediaApp.chrome.bundleIdentifier,
            browserName: "Chrome",
            track: BrowserBridgeTrack(
                title: "Paused Video - YouTube",
                artist: "Artist A",
                album: "",
                isPlaying: false,
                duration: 240,
                position: 30,
                artworkURL: "https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg",
                pageURL: "https://youtube.com/watch?v=dQw4w9WgXcQ",
                tabID: 1,
                sampledAt: now
            ),
            updatedAt: now
        )
        let playingState = BrowserBridgeState(
            sessionID: "bridge-200",
            pid: getpid(),
            browserBundleID: MediaApp.dia.bundleIdentifier,
            browserName: "Dia",
            track: BrowserBridgeTrack(
                title: "Blinding Lights - YouTube",
                artist: "The Weeknd",
                album: "After Hours",
                isPlaying: true,
                duration: 200,
                position: 45,
                artworkURL: "https://i.ytimg.com/vi/4NRXx6U8ABQ/hqdefault.jpg",
                pageURL: "https://youtube.com/watch?v=4NRXx6U8ABQ",
                tabID: 2,
                sampledAt: now
            ),
            updatedAt: now
        )

        try encoder.encode(pausedState)
            .write(to: statesDir.appendingPathComponent("bridge-100.json"))
        try encoder.encode(playingState)
            .write(to: statesDir.appendingPathComponent("bridge-200.json"))

        let service = BrowserExtensionMediaService(root: root)
        let snapshot = service.refresh(now: now)

        XCTAssertEqual(
            snapshot.connectedBundleIDs,
            [MediaApp.chrome.bundleIdentifier.lowercased(), MediaApp.dia.bundleIdentifier.lowercased()]
        )
        XCTAssertEqual(snapshot.activeSessionID, "bridge-200")
        XCTAssertEqual(snapshot.activeTrack?.source, .dia)
        XCTAssertEqual(snapshot.activeTrack?.title, "Blinding Lights")
        XCTAssertEqual(snapshot.activeTrack?.artist, "The Weeknd")
        XCTAssertEqual(snapshot.activeTrack?.supportsTransport, true)
        XCTAssertEqual(snapshot.activeTrack?.isPlaying, true)

        // Dispatch seek command back to Dia's bridge session.
        XCTAssertTrue(service.seek(to: 92.5, on: MediaApp.dia.bundleIdentifier))
        let cmdURL = BrowserExtensionMediaService.commandsDirectory(root: root)
            .appendingPathComponent("bridge-200.json")
        let cmdData = try Data(contentsOf: cmdURL)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let command = try decoder.decode(BrowserBridgeCommandPayload.self, from: cmdData)
        XCTAssertEqual(command.action, .seek)
        XCTAssertEqual(command.position ?? -1, 92.5, accuracy: 0.001)
    }

    func testExtensionSetupInstallsDetectsStaleAndUninstallsCleanly() throws {
        let home = FileManager.default.temporaryDirectory
            .appendingPathComponent("bondex-home-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: home) }

        let diaTarget = try XCTUnwrap(BrowserExtensionSetup.targets.first { $0.id == "dia" })
        let firefoxTarget = try XCTUnwrap(BrowserExtensionSetup.targets.first { $0.id == "firefox" })

        XCTAssertEqual(
            BrowserExtensionSetup.status(binaryPath: "/Applications/Bondex Notch.app/Contents/MacOS/BondexNotch", home: home),
            .notInstalled
        )

        let installedCount = try BrowserExtensionSetup.install(
            binaryPath: "/Applications/Bondex Notch.app/Contents/MacOS/BondexNotch",
            home: home,
            targets: [diaTarget, firefoxTarget]
        )
        XCTAssertEqual(installedCount, 2)
        XCTAssertEqual(
            BrowserExtensionSetup.status(binaryPath: "/Applications/Bondex Notch.app/Contents/MacOS/BondexNotch", home: home),
            .installed(browserCount: 2)
        )

        // Verify Chromium vs Firefox manifest fields.
        let diaManifest = try XCTUnwrap(
            try JSONSerialization.jsonObject(with: Data(contentsOf: diaTarget.manifestURL(home: home))) as? [String: Any]
        )
        XCTAssertEqual(diaManifest["name"] as? String, BrowserExtensionSetup.hostName)
        XCTAssertEqual(
            diaManifest["allowed_origins"] as? [String],
            ["chrome-extension://\(BrowserExtensionSetup.chromiumExtensionID)/"]
        )

        let ffManifest = try XCTUnwrap(
            try JSONSerialization.jsonObject(with: Data(contentsOf: firefoxTarget.manifestURL(home: home))) as? [String: Any]
        )
        XCTAssertEqual(
            ffManifest["allowed_extensions"] as? [String],
            [BrowserExtensionSetup.firefoxExtensionID]
        )

        // Moving the app binary is detected as stale.
        XCTAssertEqual(
            BrowserExtensionSetup.status(binaryPath: "/Users/dev/Bondex Notch.app/Contents/MacOS/BondexNotch", home: home),
            .staleBinary(browserCount: 2)
        )

        // Uninstall removes Bondex manifests and wrapper cleanly.
        try BrowserExtensionSetup.uninstall(home: home)
        XCTAssertEqual(
            BrowserExtensionSetup.status(binaryPath: "/Applications/Bondex Notch.app/Contents/MacOS/BondexNotch", home: home),
            .notInstalled
        )
        XCTAssertFalse(FileManager.default.fileExists(atPath: BrowserExtensionSetup.wrapperURL(home: home).path))
    }

    func testBundledExtensionManifestsParseAndMatchExpectedIDs() throws {
        let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)
        let extDir = [
            cwd.appendingPathComponent("Resources/BrowserExtension"),
            cwd.appendingPathComponent("bondex-notch-app/Resources/BrowserExtension")
        ].first { FileManager.default.fileExists(atPath: $0.appendingPathComponent("manifest.json").path) }

        let dir = try XCTUnwrap(extDir, "Expected Resources/BrowserExtension in repository")
        let chromiumData = try Data(contentsOf: dir.appendingPathComponent("manifest.json"))
        let chromium = try XCTUnwrap(try JSONSerialization.jsonObject(with: chromiumData) as? [String: Any])
        XCTAssertEqual(chromium["manifest_version"] as? Int, 3)
        XCTAssertNotNil(chromium["key"] as? String)
        XCTAssertEqual(chromium["permissions"] as? [String], ["nativeMessaging", "tabs"])

        let firefoxData = try Data(contentsOf: dir.appendingPathComponent("manifest.firefox.json"))
        let firefox = try XCTUnwrap(try JSONSerialization.jsonObject(with: firefoxData) as? [String: Any])
        let gecko = ((firefox["browser_specific_settings"] as? [String: Any])?["gecko"] as? [String: Any])
        XCTAssertEqual(gecko?["id"] as? String, BrowserExtensionSetup.firefoxExtensionID)
    }
}
