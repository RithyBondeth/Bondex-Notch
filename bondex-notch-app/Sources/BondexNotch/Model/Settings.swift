import Combine
import Foundation
import ServiceManagement
import SwiftUI

/// User preferences, persisted to `UserDefaults` as a single JSON blob.
///
/// One blob keeps migrations trivial and means a service only has to observe a
/// single publisher to react to any preference change.
struct Preferences: Codable, Equatable {
    var themeStyle: Theme.Style = .obsidian
    var themeDecorationsEnabled = true
    var buddySkinOverride: Theme.BuddySkinPreference = .matchTheme
    var accent: Theme.Accent = .graphite
    var customAccentHex = "6EA8FF"
    var panelStyle: Theme.PanelStyle = .gradient
    var notchSilhouette: NotchSilhouette = .attached
    var panelWidth: Double = 520
    var panelOpacity: Double = 1
    var bottomCornerRadius: Double = Double(Theme.bottomRadius)
    var flareRadius: Double = Double(Theme.flareRadius)
    var cameraFitWidthOffset: Double = 0
    var cameraFitHeightOffset: Double = 0
    var rimStrength: Double = 1
    var shadowStrength: Double = 1
    var motionSpeed: Motion.Speed = .standard
    /// Subtle Force Touch trackpad feedback on tab switches, pinning, mute,
    /// slider detents, and gesture triggers.
    var hapticsEnabled = true

    // Which tabs a new install starts with. Twelve tabs at once is more than
    // most people need, so new installs begin with the everyday set — Home,
    // Agents, Capture, Music, System (metrics + hardware controls, polled only
    // while open), Clipboard, and the Shelf, whose tab is where a file dragged
    // onto the notch lands — and the rest are one toggle away in Settings ›
    // Widgets. Existing installs keep what they chose: stored values override
    // these defaults (see `SettingsStore.decode`).
    var musicWidgetEnabled = true
    var systemWidgetEnabled = true
    /// Show compact notch feedback when a hardware control changes.
    var systemHUDEnabled = true
    /// Show a persistent compact indicator while a camera or microphone is active.
    var privacyIndicatorsEnabled = true
    /// How long transient hardware feedback remains visible.
    var systemHUDDuration = 1.65
    /// Keep a compact copy of the System tab's gauges on Home.
    var showSystemSummaryOnHome = false
    var fileActivityEnabled = false
    var activityFeedEnabled = false
    var clipboardHistoryEnabled = true
    /// Automatically clears macOS's system pasteboard after a delay or on
    /// sleep/lock while keeping Bondex's in-memory session history.
    var clipboardAutoClear: ClipboardAutoClear = .off
    /// Automatically strips tracking query parameters (`utm_*`, `fbclid`, etc.)
    /// when web links are copied.
    var autoCleanCopiedURLs = false
    var quickCaptureEnabled = true
    /// User-triggered only. Capture text remains on device when the system
    /// Apple Intelligence model is available.
    var appleIntelligenceCaptureEnabled = true
    var customShortcutsEnabled = false
    var customActions: [CustomAction] = []
    var shelfEnabled = true
    /// Show a mark beside the notch while a coding agent is working.
    var agentActivityEnabled = true
    /// A macOS notification when an agent has been waiting on you, unanswered,
    /// for a little while.
    var notifyWhenAgentNeedsYou = true
    /// A macOS notification when a long agent run finishes.
    var notifyWhenAgentRunFinishes = true
    /// The Agents tab: plan limits, spend and trends read from local agent logs.
    var agentUsageEnabled = true
    var agentUsageRange: UsageRange = .today
    /// Last Antigravity plan tier auto-detected from local sign-in logs so it
    /// survives log rotation and cache clears.
    var antigravityDetectedPlan: String? = nil
    var customLiveActivitiesEnabled = false
    var focusTimerEnabled = true
    var defaultFocusMinutes = 25
    var upcomingMeetingsEnabled = false
    /// Calendar identifiers excluded from upcoming meetings and today's agenda.
    var excludedCalendarIDs: [String] = []
    /// The wellness buddy: a plant that wilts through long unbroken stretches
    /// at the Mac, with water and break goals. Off until chosen, like the other
    /// widgets outside the everyday set.
    var buddyEnabled = false
    /// Minutes of unbroken work before the buddy asks for a break.
    var buddyBreakMinutes = 50
    var buddyWaterGoal = 8
    var buddyBreakGoal = 6
    /// Let the buddy show beside the notch when a break is due.
    var buddyNudgesInNotch = true
    /// Compact peeks may be visible while screen sharing; titles are private by default.
    var showMeetingTitlesInPeek = false
    /// Order of the tabs in the expanded panel. Unknown or missing tabs are
    /// repaired by `SettingsStore` so upgrades never strand a new widget.
    var widgetOrder: [NotchTab] = NotchTab.allCases

    var smartProfileMode: SmartProfileMode = .off
    var selectedProfileID: UUID? = UUID(
        uuidString: "99C206C1-D819-4DA3-97F4-87C8FDE7A101"
    )
    var notchProfiles: [NotchProfile] = NotchProfile.defaults

    /// Expand when the pointer rests on the notch, versus requiring a click.
    var expandOnHover = true
    /// Automatically hide the notch and suppress hover reveals while a
    /// full-screen Space, movie, or game covers the display.
    var hideInFullscreen = true
    /// Temporarily conceal the notch while Mission Control or Exposé overview
    /// is open so Space titles stay unobstructed (remains visible during file drags).
    var hideInMissionControl = true
    /// Trackpad gestures on the notch (swipe up to close, swipe sideways to
    /// switch tabs or skip tracks). Scrolling down never opens the overlay.
    var gesturesEnabled = true
    /// How long the pointer has to dwell on the notch before it opens.
    ///
    /// Without this the panel fires open every time the pointer crosses the top
    /// of the screen on its way to the menu bar, which is the single biggest
    /// source of "it feels twitchy".
    var hoverDelay: Double = 0.18
    /// Grace period before the panel closes after the pointer leaves.
    var closeDelay: Double = 0.3
    /// Show a compact "peek" (album art + waveform) beside the notch while media plays.
    var peekWhilePlaying = true
    /// Read media out of browser tabs as well as Music and Spotify. This is what
    /// makes YouTube and other web players show up.
    var browserMediaEnabled = true

    /// A permission-free registered chord, not a global key logger.
    var globalHotKeyEnabled = true
    var globalShortcut: HotKey = .controlOptionSpace
    var quickCaptureHotKeyEnabled = true
    var quickCaptureShortcut: HotKey = .controlOptionC
    var commandPaletteHotKeyEnabled = true
    var commandPaletteShortcut: HotKey = .controlOptionP
    var announceImportantUpdates = true

    var downloadsFolderBookmark: Data?
    var launchAtLogin = false
    /// The welcome screen has been seen. Until it has, nothing that raises a
    /// macOS permission prompt is started, so the first prompt someone sees
    /// follows the screen that explains it.
    var hasCompletedOnboarding = false
    /// Which display the notch lives on. Replaces the old
    /// `showNotchOnExternalDisplays` switch; see `SettingsStore.decode`.
    var notchDisplay: NotchDisplay = .followPointer
}

/// Visual silhouette of the notch on displays without a hardware camera cutout.
enum NotchSilhouette: String, CaseIterable, Codable, Identifiable {
    /// Flush with the top edge of the display with sculpted concave fillets.
    case attached
    /// Floats cleanly below the top edge as a Dynamic Island capsule on
    /// external or non-notched displays (always stays attached on notched Macs).
    case floatingIsland

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .attached: return "Attached cutout"
        case .floatingIsland: return "Floating island"
        }
    }

    var detail: String {
        switch self {
        case .attached:
            return "Hangs flush from the top bezel with continuous concave fillets."
        case .floatingIsland:
            return "Floats below the top edge as a sculpted capsule on displays without a camera notch."
        }
    }
}

/// Where the notch panel appears when there is more than one display.
enum NotchDisplay: String, CaseIterable, Codable, Identifiable {
    /// The display the pointer is on — the one you are working on.
    case followPointer
    /// The built-in display, or the main display while the lid is closed.
    case builtIn
    /// The built-in display, and nowhere while the lid is closed.
    case builtInOnly

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .followPointer: return "The display you're using"
        case .builtIn: return "The built-in display"
        case .builtInOnly: return "The built-in display only"
        }
    }

    var detail: String {
        switch self {
        case .followPointer:
            return """
            Moves to whichever display the pointer settles on, so agent clocks, \
            volume feedback and Quick Capture are where you are looking. Aim at \
            the top centre of another display and it moves at once.
            """
        case .builtIn:
            return "Stays on your Mac's display, and moves to the main display while the lid is closed."
        case .builtInOnly:
            return "Stays on your Mac's display, and is hidden while the lid is closed."
        }
    }
}

@MainActor
final class SettingsStore: ObservableObject {
    private nonisolated static let defaultsKey = "com.bondex.notch.preferences"

    /// The preferences as stored, for command-line paths that run without the
    /// app's store.
    nonisolated static func storedPreferences(in defaults: UserDefaults = .standard) -> Preferences {
        defaults.data(forKey: defaultsKey).flatMap(decode) ?? Preferences()
    }

    @Published var preferences: Preferences {
        didSet {
            guard preferences != oldValue else { return }
            Haptics.isEnabled = preferences.hapticsEnabled
            persist()
            if preferences.launchAtLogin != oldValue.launchAtLogin, !isRevertingLoginItem {
                applyLaunchAtLogin(preferences.launchAtLogin)
            }
            preferencesSubject.send(preferences)
        }
    }

    /// Surfaced in Settings when macOS refuses to register the login item
    /// (common for ad-hoc signed local builds).
    @Published var launchAtLoginError: String?
    @Published private(set) var activeProfile: NotchProfile? {
        didSet {
            guard activeProfile != oldValue else { return }
            activeProfileSubject.send(activeProfile)
        }
    }

    /// Emits after `preferences` has been stored.
    ///
    /// `$preferences` fires from `willSet`, so a subscriber that reads the store
    /// again — directly, or through `isTabEnabled`, `activeProfile`-aware
    /// helpers, or another service — sees the *previous* value. That made every
    /// toggle apply one change late: turning a widget on started nothing, and
    /// turning it off again started it. Subscribers that react to a change by
    /// consulting the store must use this instead.
    var preferencesDidChange: AnyPublisher<Preferences, Never> {
        preferencesSubject.eraseToAnyPublisher()
    }

    /// The `activeProfile` counterpart of `preferencesDidChange`.
    var activeProfileDidChange: AnyPublisher<NotchProfile?, Never> {
        activeProfileSubject.eraseToAnyPublisher()
    }

    private let preferencesSubject = PassthroughSubject<Preferences, Never>()
    private let activeProfileSubject = PassthroughSubject<NotchProfile?, Never>()

    private let defaults: UserDefaults
    /// Guards the write-back that undoes a failed login-item registration, so
    /// the revert does not re-enter `applyLaunchAtLogin` and clear the error.
    private var isRevertingLoginItem = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let loadedPreferences = defaults.data(forKey: Self.defaultsKey)
            .flatMap(Self.decode) ?? Preferences()
        preferences = loadedPreferences
        Haptics.isEnabled = loadedPreferences.hapticsEnabled
    }

    /// Decodes a stored blob, tolerating one written by a different version.
    ///
    /// `Preferences` is persisted as a single JSON object, and the synthesized
    /// decoder treats *any* missing key as an error — so shipping one new
    /// preference would throw on every existing install and silently reset every
    /// setting the user had chosen. Merging the stored values over a freshly
    /// encoded default gives new fields their default and keeps everything the
    /// user actually set, in both directions: fields that go away are ignored
    /// rather than fatal.
    nonisolated static func decode(_ data: Data) -> Preferences? {
        guard let stored = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let defaultData = try? JSONEncoder().encode(Preferences()),
              var merged = try? JSONSerialization.jsonObject(with: defaultData) as? [String: Any]
        else {
            return try? JSONDecoder().decode(Preferences.self, from: data)
        }

        merged.merge(stored) { _, stored in stored }
        // Anyone with saved preferences was using Bondex before the welcome
        // screen existed; it is for new installs, not for an update.
        if stored["hasCompletedOnboarding"] == nil {
            merged["hasCompletedOnboarding"] = true
        }
        // `showNotchOnExternalDisplays: false` meant "only ever on the built-in
        // display"; carry that over rather than letting the new default move
        // someone's notch. `true` meant they wanted it on external displays
        // too, which following the pointer delivers.
        if stored["notchDisplay"] == nil, stored["showNotchOnExternalDisplays"] as? Bool == false {
            merged["notchDisplay"] = NotchDisplay.builtInOnly.rawValue
        }
        guard let mergedData = try? JSONSerialization.data(withJSONObject: merged) else {
            return nil
        }
        return try? JSONDecoder().decode(Preferences.self, from: mergedData)
    }

    var effectiveThemeStyle: Theme.Style {
        activeProfile?.themeStyle ?? preferences.themeStyle
    }

    var effectiveAccent: Theme.Accent {
        activeProfile?.accent ?? preferences.accent
    }

    var effectiveAccentColor: Color {
        if let activeProfile {
            if activeProfile.accent == .custom {
                return (activeProfile.themeStyle ?? preferences.themeStyle).defaultAccentColor
            }
            return activeProfile.accent.color
        }
        guard preferences.accent == .custom else { return preferences.accent.color }
        return Color(hexRGB: preferences.customAccentHex) ?? preferences.themeStyle.defaultAccentColor
    }

    var effectiveTheme: Theme.Resolved {
        Theme.Resolved(
            style: effectiveThemeStyle,
            accent: effectiveAccentColor,
            decorationsEnabled: preferences.themeDecorationsEnabled
        )
    }

    var effectiveBuddySkin: Theme.BuddySkin {
        preferences.buddySkinOverride.resolved(for: effectiveThemeStyle)
    }

    /// Applies a curated Theme Style preset cohesively in one step while
    /// preserving the user's freedom to tweak any individual slider afterward.
    func applyThemeStyle(_ style: Theme.Style) {
        preferences.themeStyle = style
        preferences.accent = style.defaultAccent
        preferences.customAccentHex = style.defaultAccentHex
        preferences.panelStyle = style.defaultPanelStyle
        preferences.bottomCornerRadius = style.defaultBottomCornerRadius
        preferences.flareRadius = style.defaultFlareRadius
        preferences.motionSpeed = style.defaultMotionSpeed
    }

    var orderedTabs: [NotchTab] {
        if let activeProfile { return activeProfile.orderedTabs }
        return standardOrderedTabs
    }

    /// The order used when no profile is active — what Settings › Widgets
    /// edits, whatever profile happens to be in force.
    var standardOrderedTabs: [NotchTab] {
        var seen = Set<NotchTab>()
        var result = preferences.widgetOrder.filter { seen.insert($0).inserted }

        // Insert tabs introduced by a newer release beside their canonical
        // neighbour instead of dumping them at the end of a user's saved order,
        // while preserving every move the user already made among existing tabs.
        for tab in NotchTab.allCases where !seen.contains(tab) {
            let canonical = NotchTab.allCases
            let tabIndex = canonical.firstIndex(of: tab)!
            let predecessor = canonical[..<tabIndex].reversed().first { result.contains($0) }
            if let predecessor, let index = result.firstIndex(of: predecessor) {
                result.insert(tab, at: index + 1)
            } else {
                result.insert(tab, at: 0)
            }
            seen.insert(tab)
        }
        return result
    }

    var effectivePanelWidth: Double {
        activeProfile?.panelWidth ?? preferences.panelWidth
    }

    var effectivePanelStyle: Theme.PanelStyle {
        activeProfile?.panelStyle ?? preferences.panelStyle
    }

    func isTabEnabled(_ tab: NotchTab) -> Bool {
        if let activeProfile {
            return tab == .home || activeProfile.enabledTabs.contains(tab)
        }
        switch tab {
        case .home: return true
        case .agents: return preferences.agentUsageEnabled
        case .capture: return preferences.quickCaptureEnabled
        case .shortcuts: return preferences.customShortcutsEnabled
        case .music: return preferences.musicWidgetEnabled
        case .system: return preferences.systemWidgetEnabled
        case .buddy: return preferences.buddyEnabled
        case .live: return preferences.customLiveActivitiesEnabled
        case .files: return preferences.fileActivityEnabled
        case .activity: return preferences.activityFeedEnabled
        case .clipboard: return preferences.clipboardHistoryEnabled
        case .shelf: return preferences.shelfEnabled
        }
    }

    func setActiveProfile(_ profile: NotchProfile?) {
        guard activeProfile != profile else { return }
        activeProfile = profile
    }

    func resetAppearance() {
        let defaults = Preferences()
        preferences.themeStyle = defaults.themeStyle
        preferences.themeDecorationsEnabled = defaults.themeDecorationsEnabled
        preferences.buddySkinOverride = defaults.buddySkinOverride
        preferences.accent = defaults.accent
        preferences.customAccentHex = defaults.customAccentHex
        preferences.panelStyle = defaults.panelStyle
        preferences.notchSilhouette = defaults.notchSilhouette
        preferences.panelWidth = defaults.panelWidth
        preferences.panelOpacity = defaults.panelOpacity
        preferences.bottomCornerRadius = defaults.bottomCornerRadius
        preferences.flareRadius = defaults.flareRadius
        preferences.cameraFitWidthOffset = defaults.cameraFitWidthOffset
        preferences.cameraFitHeightOffset = defaults.cameraFitHeightOffset
        preferences.rimStrength = defaults.rimStrength
        preferences.shadowStrength = defaults.shadowStrength
        preferences.motionSpeed = defaults.motionSpeed
        preferences.hapticsEnabled = defaults.hapticsEnabled
    }

    /// Exports current preferences as pretty-printed JSON suitable for backup,
    /// syncing between Macs, or keeping in dotfiles.
    func exportPreferencesJSON() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(preferences)
    }

    /// Validates and imports a preferences JSON backup, merging missing fields
    /// safely with defaults so backups from older or newer versions always work.
    @discardableResult
    func importPreferencesJSON(_ data: Data) -> Bool {
        guard var decoded = Self.decode(data) else { return false }
        // Importing a backup implies the user has configured Bondex already.
        decoded.hasCompletedOnboarding = true
        preferences = decoded
        return true
    }

    var motion: Motion.Speed { preferences.motionSpeed }

    private func persist() {
        guard let data = try? JSONEncoder().encode(preferences) else { return }
        defaults.set(data, forKey: Self.defaultsKey)
    }

    private func applyLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchAtLoginError = nil
        } catch {
            Log.app.error("Launch at login toggle failed: \(error.localizedDescription)")
            launchAtLoginError = error.localizedDescription
            // Reflect reality: the switch should not claim success.
            if enabled {
                isRevertingLoginItem = true
                preferences.launchAtLogin = false
                isRevertingLoginItem = false
            }
        }
    }
}
