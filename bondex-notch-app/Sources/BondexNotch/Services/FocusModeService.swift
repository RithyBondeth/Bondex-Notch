import AppKit
import Foundation

/// Tracks macOS Do Not Disturb / Focus state through event-driven system
/// notifications (and readable local Focus assertions when permitted) and lets
/// the user toggle Focus via a matching Apple Shortcut or open Focus Settings.
@MainActor
final class FocusModeService: ObservableObject {

    @Published private(set) var isDoNotDisturbActive = false
    @Published private(set) var activeModeName: String?
    /// Discovered Apple Shortcut that toggles Do Not Disturb, if present on this Mac.
    @Published private(set) var toggleShortcutName: String?

    /// Fired whenever Focus / Do Not Disturb changes after startup.
    var onStateChange: ((Bool, String?) -> Void)?

    private var observers: [NSObjectProtocol] = []
    private let queue = DispatchQueue(label: "com.bondex.notch.focus-mode", qos: .utility)
    private var isStarted = false
    private var generation = 0

    /// Shortcut names Bondex recognizes automatically for one-click DND toggle.
    nonisolated static let recognizedShortcutNames = [
        "Toggle Do Not Disturb",
        "Do Not Disturb",
        "Toggle Focus"
    ]

    func start() {
        guard !isStarted else { return }
        isStarted = true
        generation &+= 1

        let distributed = DistributedNotificationCenter.default()
        let enabledObserver = distributed.addObserver(
            forName: Notification.Name("_NSDoNotDisturbEnabledNotification"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            onMainActor { self?.applyState(active: true, modeName: "Do Not Disturb", announce: true) }
        }
        let disabledObserver = distributed.addObserver(
            forName: Notification.Name("_NSDoNotDisturbDisabledNotification"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            onMainActor { self?.applyState(active: false, modeName: nil, announce: true) }
        }
        observers = [enabledObserver, disabledObserver]

        refreshInitialState()
    }

    func stop() {
        guard isStarted else { return }
        isStarted = false
        generation &+= 1
        let distributed = DistributedNotificationCenter.default()
        for observer in observers {
            distributed.removeObserver(observer)
        }
        observers.removeAll()
    }

    /// Toggles Do Not Disturb via a matching Apple Shortcut when available, or
    /// opens macOS Focus Settings so the user can toggle or configure Focus.
    func toggle() {
        if let shortcut = toggleShortcutName {
            let nextActive = !isDoNotDisturbActive
            applyState(
                active: nextActive,
                modeName: nextActive ? "Do Not Disturb" : nil,
                announce: true
            )
            queue.async {
                Self.runShortcut(named: shortcut)
            }
        } else {
            openFocusSettings()
        }
    }

    func openFocusSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Focus-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }

    func applyState(active: Bool, modeName: String? = nil, announce: Bool) {
        let resolvedName = active ? (modeName ?? "Do Not Disturb") : nil
        let changed = isDoNotDisturbActive != active || activeModeName != resolvedName
        isDoNotDisturbActive = active
        activeModeName = resolvedName
        if announce && changed {
            onStateChange?(active, resolvedName)
        }
    }

    func seedForPreview(active: Bool, modeName: String? = nil, shortcutName: String? = nil) {
        isDoNotDisturbActive = active
        activeModeName = active ? (modeName ?? "Do Not Disturb") : nil
        toggleShortcutName = shortcutName
    }

    private func refreshInitialState() {
        let currentGeneration = generation
        queue.async { [weak self] in
            let asserted = Self.readReadableAssertionMode()
            let shortcut = Self.discoverToggleShortcut()
            onMainActor {
                guard let self, self.isStarted, self.generation == currentGeneration else { return }
                self.toggleShortcutName = shortcut
                if let asserted {
                    self.applyState(active: asserted.isActive, modeName: asserted.modeName, announce: false)
                }
            }
        }
    }

    /// Reads macOS's local Focus assertion file only when readable by the
    /// current process; silently returns `nil` when protected by TCC.
    nonisolated static func readReadableAssertionMode(
        at url: URL = URL(fileURLWithPath: NSHomeDirectory())
            .appendingPathComponent("Library/DoNotDisturb/DB/Assertions.json")
    ) -> (isActive: Bool, modeName: String?)? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return parseAssertions(data)
    }

    nonisolated static func parseAssertions(_ data: Data) -> (isActive: Bool, modeName: String?)? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let entries = root["data"] as? [[String: Any]],
              let first = entries.first
        else { return nil }
        let records = first["storeAssertionRecords"] as? [[String: Any]] ?? []
        guard let active = records.first else {
            return (false, nil)
        }
        let details = active["assertionDetails"] as? [String: Any]
        let identifier = details?["assertionDetailsModeIdentifier"] as? String
        return (true, displayName(forModeIdentifier: identifier))
    }

    nonisolated static func displayName(forModeIdentifier identifier: String?) -> String {
        guard let identifier, !identifier.isEmpty else { return "Do Not Disturb" }
        let lower = identifier.lowercased()
        if lower.contains("default") || lower.contains("donotdisturb") { return "Do Not Disturb" }
        if lower.contains("sleep") { return "Sleep" }
        if lower.contains("work") { return "Work" }
        if lower.contains("personal") { return "Personal" }
        if lower.contains("driving") { return "Driving" }
        if lower.contains("gaming") { return "Gaming" }
        if lower.contains("reading") { return "Reading" }
        if lower.contains("mindfulness") { return "Mindfulness" }
        let last = identifier.split(separator: ".").last.map(String.init) ?? "Focus"
        return last.prefix(1).uppercased() + last.dropFirst()
    }

    nonisolated static func matchingShortcutName(in available: [String]) -> String? {
        for candidate in recognizedShortcutNames {
            if let match = available.first(where: { $0.caseInsensitiveCompare(candidate) == .orderedSame }) {
                return match
            }
        }
        return nil
    }

    nonisolated private static func discoverToggleShortcut() -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
        process.arguments = ["list"]
        let output = Pipe()
        process.standardOutput = output
        process.standardError = Pipe()
        do {
            try process.run()
            let data = output.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else { return nil }
            let names = String(decoding: data, as: UTF8.self)
                .split(whereSeparator: \.isNewline)
                .map { String($0).trimmingCharacters(in: .whitespaces) }
            return matchingShortcutName(in: names)
        } catch {
            return nil
        }
    }

    nonisolated private static func runShortcut(named name: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
        process.arguments = ["run", name]
        process.standardOutput = Pipe()
        process.standardError = Pipe()
        try? process.run()
        process.waitUntilExit()
    }
}
