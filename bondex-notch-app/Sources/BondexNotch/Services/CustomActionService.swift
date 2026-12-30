import AppKit
import Foundation

struct CustomActionFeedback: Equatable {
    let message: String
    let isError: Bool
}

/// Executes user-created actions without evaluating shell text.
/// Applications are opened through Launch Services, and Apple Shortcuts receives
/// the exact saved name as a Process argument rather than an interpolated command.
@MainActor
final class CustomActionService: ObservableObject {
    typealias ApplicationOpener = @MainActor (
        _ bundleIdentifier: String?, _ path: String
    ) -> Bool
    typealias ShortcutRunner = @MainActor (_ name: String) -> Bool
    typealias URLOpener = @MainActor (_ url: URL) -> Bool

    @Published private(set) var feedback: CustomActionFeedback?

    private let openApplication: ApplicationOpener
    private let runShortcut: ShortcutRunner
    private let openURL: URLOpener
    private var clearWorkItem: DispatchWorkItem?

    init(
        openApplication: @escaping ApplicationOpener = CustomActionService.openApplication,
        runShortcut: @escaping ShortcutRunner = CustomActionService.runShortcut,
        openURL: @escaping URLOpener = { NSWorkspace.shared.open($0) }
    ) {
        self.openApplication = openApplication
        self.runShortcut = runShortcut
        self.openURL = openURL
    }

    func perform(
        _ action: CustomAction,
        toggleWidget: (NotchTab) -> Bool?,
        toggleKeepAwake: (() -> Bool)? = nil
    ) {
        let result: CustomActionFeedback
        switch action.target {
        case let .application(bundleIdentifier, path):
            result = openApplication(bundleIdentifier, path)
                ? .init(message: "Opened \(action.title)", isError: false)
                : .init(message: "Couldn’t open \(action.title)", isError: true)

        case let .appleShortcut(name):
            result = runShortcut(name)
                ? .init(message: "Running \(action.title)", isError: false)
                : .init(message: "Couldn’t run \(action.title)", isError: true)

        case let .toggleWidget(tab):
            if let enabled = toggleWidget(tab) {
                result = .init(
                    message: "\(tab.title) \(enabled ? "enabled" : "disabled")",
                    isError: false
                )
            } else {
                result = .init(message: "\(tab.title) can’t be toggled", isError: true)
            }

        case let .openURL(raw):
            if let url = Self.validatedWebURL(from: raw), openURL(url) {
                result = .init(message: "Opened \(action.title)", isError: false)
            } else {
                result = .init(message: "Couldn’t open \(action.title)", isError: true)
            }

        case .keepAwake:
            if let toggleKeepAwake {
                let active = toggleKeepAwake()
                result = .init(
                    message: active ? "Keep Awake on" : "Keep Awake off",
                    isError: false
                )
            } else {
                result = .init(message: "Keep Awake unavailable", isError: true)
            }
        }
        show(result)
    }

    /// Validates a user-entered website address, permitting only `http` and
    /// `https` URLs with a non-empty host. Adds `https://` when omitted.
    nonisolated static func validatedWebURL(from raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains(where: \.isWhitespace) else { return nil }
        let candidate = trimmed.contains("://") ? trimmed : "https://\(trimmed)"
        guard let components = URLComponents(string: candidate),
              let scheme = components.scheme?.lowercased(),
              scheme == "https" || scheme == "http",
              let host = components.host, !host.isEmpty,
              host.contains(".") || host == "localhost"
        else { return nil }
        return components.url
    }

    nonisolated static func displayHost(for raw: String) -> String? {
        guard let host = validatedWebURL(from: raw)?.host else { return nil }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    func seedFeedbackForPreview(_ feedback: CustomActionFeedback?) {
        clearWorkItem?.cancel()
        self.feedback = feedback
    }

    private func show(_ feedback: CustomActionFeedback) {
        clearWorkItem?.cancel()
        self.feedback = feedback
        let work = DispatchWorkItem { [weak self] in self?.feedback = nil }
        clearWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2, execute: work)
    }

    nonisolated static func shortcutArguments(for name: String) -> [String] {
        ["run", name]
    }

    private static func runShortcut(_ name: String) -> Bool {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return false
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
        process.arguments = shortcutArguments(for: name)
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            return true
        } catch {
            return false
        }
    }

    private static func openApplication(
        bundleIdentifier: String?, path: String
    ) -> Bool {
        let workspace = NSWorkspace.shared
        if let bundleIdentifier,
           let url = workspace.urlForApplication(withBundleIdentifier: bundleIdentifier) {
            return workspace.open(url)
        }
        guard let url = fallbackApplicationURL(for: path) else { return false }
        return workspace.open(url)
    }

    /// Persisted preferences are not a trust boundary. Revalidate the picker
    /// result before using it as a fallback so a modified blob cannot turn an
    /// “open app” tile into an arbitrary document opener.
    nonisolated static func fallbackApplicationURL(for path: String) -> URL? {
        guard !path.isEmpty else { return nil }
        let url = URL(fileURLWithPath: path).standardizedFileURL
        guard url.pathExtension.lowercased() == "app", Bundle(url: url) != nil else {
            return nil
        }
        return url
    }
}
