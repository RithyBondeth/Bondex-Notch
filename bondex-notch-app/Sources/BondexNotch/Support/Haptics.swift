import AppKit

/// Subtle Force Touch trackpad feedback for tactile milestones (switching tabs,
/// pinning the panel, muting the microphone, slider endpoints, and gestures).
///
/// Safe no-op on Macs without a Force Touch trackpad, when disabled in
/// Settings › Appearance, or during offscreen preview rendering.
@MainActor
enum Haptics {

    /// Synchronized with `SettingsStore.preferences.hapticsEnabled`.
    static var isEnabled = true

    /// Suppresses haptics during offscreen rendering and automated runs.
    static var isSuppressed = false

    static func alignment() {
        perform(.alignment)
    }

    static func levelChange() {
        perform(.levelChange)
    }

    static func tap() {
        perform(.generic)
    }

    private static func perform(_ pattern: NSHapticFeedbackManager.FeedbackPattern) {
        guard isEnabled, !isSuppressed else { return }
        NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .default)
    }
}
