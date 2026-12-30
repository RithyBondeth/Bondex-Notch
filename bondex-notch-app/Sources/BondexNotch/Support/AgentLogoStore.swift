import AppKit
import Foundation

/// Loads and caches the bundled high-resolution official logos / mascots for
/// known AI coding agents (`Resources/AgentLogos/<id>.png`).
///
/// Falls back cleanly to `AgentMarks` vector geometry for unknown/custom
/// agents or when running a bare SwiftPM test binary outside an `.app` bundle.
@MainActor
enum AgentLogoStore {

    private static var imageCache: [String: NSImage] = [:]
    private static var missingCache: Set<String> = []

    static func hasLogo(for kind: AgentKind) -> Bool {
        image(for: kind) != nil
    }

    static func image(for kind: AgentKind) -> NSImage? {
        let key = kind.id
        if let cached = imageCache[key] { return cached }
        if missingCache.contains(key) { return nil }

        guard let url = logoURL(for: key),
              let loaded = NSImage(contentsOf: url) else {
            missingCache.insert(key)
            return nil
        }
        imageCache[key] = loaded
        return loaded
    }

    static func cgImage(for kind: AgentKind) -> CGImage? {
        guard let img = image(for: kind) else { return nil }
        return img.cgImage(forProposedRect: nil, context: nil, hints: nil)
    }

    private static func logoURL(for id: String) -> URL? {
        let filename = "\(id).png"
        let fm = FileManager.default

        if let resourceURL = Bundle.main.resourceURL {
            let bundled = resourceURL
                .appendingPathComponent("AgentLogos", isDirectory: true)
                .appendingPathComponent(filename)
            if fm.fileExists(atPath: bundled.path) {
                return bundled
            }
        }

        // Source-tree fallback for bare `swift run` / `swift test` invocations.
        let sourceURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // Support
            .deletingLastPathComponent() // BondexNotch
            .deletingLastPathComponent() // Sources
            .deletingLastPathComponent() // bondex-notch-app
            .appendingPathComponent("Resources/AgentLogos", isDirectory: true)
            .appendingPathComponent(filename)
        if fm.fileExists(atPath: sourceURL.path) {
            return sourceURL
        }
        return nil
    }
}
