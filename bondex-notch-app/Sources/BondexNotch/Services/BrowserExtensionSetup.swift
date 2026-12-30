import AppKit
import Foundation

/// Installs and maintains Native Messaging host manifests for the Bondex
/// Companion Browser Extension across installed Chromium browsers (Dia, Chrome,
/// Arc, Brave, Edge, Vivaldi, Opera, Chromium) and Firefox.
///
/// Mirrors `AgentHookSetup`: one click installs or updates the wrapper script
/// and per-browser manifests without touching any other host entries, and
/// removal deletes only Bondex's own manifest file.
enum BrowserExtensionSetup {

    static let hostName = "com.bondex.notch.media"
    /// Deterministic extension ID derived from the public key embedded in
    /// `Resources/BrowserExtension/manifest.json`.
    static let chromiumExtensionID = "lhabdoifcffjdcfpobedokglmnpmbfhh"
    static let firefoxExtensionID = "media-bridge@bondex-notch.app"

    enum BrowserFamily: Equatable, Sendable {
        case chromium
        case firefox
    }

    struct Target: Identifiable, Equatable, Sendable {
        let id: String
        let displayName: String
        let bundleIdentifier: String?
        let family: BrowserFamily
        /// Path relative to `~/Library/Application Support`.
        let hostsRelativePath: String
        /// Optional parent data directory relative to `~/Library/Application Support`
        /// used to detect whether the browser has been used on this Mac.
        let dataRelativePath: String
        /// Always write this fallback location so Chromium forks sharing the
        /// standard path also discover the host automatically.
        var alwaysInstall = false

        func hostsDirectory(home: URL) -> URL {
            home.appendingPathComponent("Library/Application Support", isDirectory: true)
                .appendingPathComponent(hostsRelativePath, isDirectory: true)
        }

        func manifestURL(home: URL) -> URL {
            hostsDirectory(home: home)
                .appendingPathComponent("\(BrowserExtensionSetup.hostName).json")
        }

        func dataDirectory(home: URL) -> URL {
            home.appendingPathComponent("Library/Application Support", isDirectory: true)
                .appendingPathComponent(dataRelativePath, isDirectory: true)
        }
    }

    enum Status: Equatable, Sendable {
        case notInstalled
        case installed(browserCount: Int)
        case staleBinary(browserCount: Int)
    }

    static let targets: [Target] = [
        Target(
            id: "dia",
            displayName: "Dia",
            bundleIdentifier: MediaApp.dia.bundleIdentifier,
            family: .chromium,
            hostsRelativePath: "Dia/User Data/NativeMessagingHosts",
            dataRelativePath: "Dia/User Data"
        ),
        Target(
            id: "chrome",
            displayName: "Chrome",
            bundleIdentifier: MediaApp.chrome.bundleIdentifier,
            family: .chromium,
            hostsRelativePath: "Google/Chrome/NativeMessagingHosts",
            dataRelativePath: "Google/Chrome"
        ),
        Target(
            id: "arc",
            displayName: "Arc",
            bundleIdentifier: MediaApp.arc.bundleIdentifier,
            family: .chromium,
            hostsRelativePath: "Arc/User Data/NativeMessagingHosts",
            dataRelativePath: "Arc/User Data"
        ),
        Target(
            id: "brave",
            displayName: "Brave",
            bundleIdentifier: MediaApp.brave.bundleIdentifier,
            family: .chromium,
            hostsRelativePath: "BraveSoftware/Brave-Browser/NativeMessagingHosts",
            dataRelativePath: "BraveSoftware/Brave-Browser"
        ),
        Target(
            id: "edge",
            displayName: "Edge",
            bundleIdentifier: MediaApp.edge.bundleIdentifier,
            family: .chromium,
            hostsRelativePath: "Microsoft Edge/NativeMessagingHosts",
            dataRelativePath: "Microsoft Edge"
        ),
        Target(
            id: "vivaldi",
            displayName: "Vivaldi",
            bundleIdentifier: MediaApp.vivaldi.bundleIdentifier,
            family: .chromium,
            hostsRelativePath: "Vivaldi/NativeMessagingHosts",
            dataRelativePath: "Vivaldi"
        ),
        Target(
            id: "opera",
            displayName: "Opera",
            bundleIdentifier: MediaApp.opera.bundleIdentifier,
            family: .chromium,
            hostsRelativePath: "com.operasoftware.Opera/NativeMessagingHosts",
            dataRelativePath: "com.operasoftware.Opera"
        ),
        Target(
            id: "chromium",
            displayName: "Chromium",
            bundleIdentifier: MediaApp.chromium.bundleIdentifier,
            family: .chromium,
            hostsRelativePath: "Chromium/NativeMessagingHosts",
            dataRelativePath: "Chromium",
            alwaysInstall: true
        ),
        Target(
            id: "firefox",
            displayName: "Firefox",
            bundleIdentifier: MediaApp.firefox.bundleIdentifier,
            family: .firefox,
            hostsRelativePath: "Mozilla/NativeMessagingHosts",
            dataRelativePath: "Firefox"
        )
    ]

    static func wrapperURL(
        home: URL = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
    ) -> URL {
        home.appendingPathComponent(".bondex-notch/bin/bondex-browser-bridge")
    }

    static var currentBinaryPath: String {
        Bundle.main.executableURL?.path ?? CommandLine.arguments.first ?? "BondexNotch"
    }

    /// Locates the bundled `BrowserExtension` folder inside `Bondex Notch.app`,
    /// falling back to the local checkout when launched from SwiftPM.
    static func extensionFolderURL() -> URL? {
        if let bundled = Bundle.main.resourceURL?
            .appendingPathComponent("BrowserExtension", isDirectory: true),
           FileManager.default.fileExists(atPath: bundled.appendingPathComponent("manifest.json").path) {
            return bundled
        }
        let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)
        for candidate in [
            cwd.appendingPathComponent("Resources/BrowserExtension", isDirectory: true),
            cwd.appendingPathComponent("bondex-notch-app/Resources/BrowserExtension", isDirectory: true)
        ] {
            if FileManager.default.fileExists(atPath: candidate.appendingPathComponent("manifest.json").path) {
                return candidate
            }
        }
        return nil
    }

    static func detectedTargets(
        home: URL = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true),
        fileManager: FileManager = .default,
        isAppInstalled: (String) -> Bool = {
            NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) != nil
        }
    ) -> [Target] {
        targets.filter { target in
            if target.alwaysInstall { return true }
            if fileManager.fileExists(atPath: target.dataDirectory(home: home).path) {
                return true
            }
            if let bundleID = target.bundleIdentifier, isAppInstalled(bundleID) {
                return true
            }
            return false
        }
    }

    static func status(
        binaryPath: String = currentBinaryPath,
        home: URL = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true),
        fileManager: FileManager = .default
    ) -> Status {
        let installedManifests = targets.filter {
            fileManager.fileExists(atPath: $0.manifestURL(home: home).path)
        }
        guard !installedManifests.isEmpty else { return .notInstalled }

        let wrapper = wrapperURL(home: home)
        guard let script = try? String(contentsOf: wrapper, encoding: .utf8),
              script == wrapperScript(binaryPath: binaryPath)
        else {
            return .staleBinary(browserCount: installedManifests.count)
        }
        return .installed(browserCount: installedManifests.count)
    }

    @discardableResult
    static func install(
        binaryPath: String = currentBinaryPath,
        home: URL = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true),
        fileManager: FileManager = .default,
        targets overrideTargets: [Target]? = nil
    ) throws -> Int {
        let wrapper = wrapperURL(home: home)
        try fileManager.createDirectory(
            at: wrapper.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let script = wrapperScript(binaryPath: binaryPath)
        try script.write(to: wrapper, atomically: true, encoding: .utf8)
        try fileManager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: wrapper.path)

        let chosen = overrideTargets ?? detectedTargets(home: home, fileManager: fileManager)
        var count = 0
        for target in chosen {
            let dir = target.hostsDirectory(home: home)
            try fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
            let manifestData = try manifestData(for: target.family, wrapperPath: wrapper.path)
            try manifestData.write(to: target.manifestURL(home: home), options: .atomic)
            count += 1
        }
        return count
    }

    static func uninstall(
        home: URL = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true),
        fileManager: FileManager = .default
    ) throws {
        for target in targets {
            let url = target.manifestURL(home: home)
            if fileManager.fileExists(atPath: url.path) {
                try fileManager.removeItem(at: url)
            }
        }
        let wrapper = wrapperURL(home: home)
        if fileManager.fileExists(atPath: wrapper.path) {
            try fileManager.removeItem(at: wrapper)
        }
    }

    static func wrapperScript(binaryPath: String) -> String {
        let escaped = binaryPath.replacingOccurrences(of: "'", with: "'\\''")
        return """
        #!/bin/sh
        exec '\(escaped)' --browser-bridge "$@"
        """
    }

    static func manifestData(for family: BrowserFamily, wrapperPath: String) throws -> Data {
        var object: [String: Any] = [
            "name": hostName,
            "description": "Bondex Notch browser media bridge",
            "path": wrapperPath,
            "type": "stdio"
        ]
        switch family {
        case .chromium:
            object["allowed_origins"] = ["chrome-extension://\(chromiumExtensionID)/"]
        case .firefox:
            object["allowed_extensions"] = [firefoxExtensionID]
        }
        return try JSONSerialization.data(
            withJSONObject: object,
            options: [.prettyPrinted, .sortedKeys]
        )
    }
}
