import AppKit
import SwiftUI
import UniformTypeIdentifiers

enum SettingsPage: String, CaseIterable, Identifiable {
    case general
    case widgets
    case profiles
    case shortcuts
    case appearance
    case permissions

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: return "General"
        case .widgets: return "Widgets"
        case .profiles: return "Profiles"
        case .shortcuts: return "Shortcuts"
        case .appearance: return "Appearance"
        case .permissions: return "Permissions"
        }
    }

    var subtitle: String {
        switch self {
        case .general: return "Interaction, keyboard, and accessibility"
        case .widgets: return "Choose what appears in your notch"
        case .profiles: return "Adapt widgets and appearance to your context"
        case .shortcuts: return "Build your personal quick-action grid"
        case .appearance: return "Shape, colour, material, and motion"
        case .permissions: return "Review access used by integrations"
        }
    }

    var systemImage: String {
        switch self {
        case .general: return "slider.horizontal.3"
        case .widgets: return "square.grid.2x2.fill"
        case .profiles: return "person.crop.circle.badge.clock.fill"
        case .shortcuts: return "bolt.square.fill"
        case .appearance: return "paintbrush.pointed.fill"
        case .permissions: return "lock.shield.fill"
        }
    }
}

struct SettingsView: View {

    @ObservedObject var environment: AppEnvironment
    @ObservedObject private var settings: SettingsStore
    @State private var selection: SettingsPage

    init(environment: AppEnvironment, initialPage: SettingsPage = .general) {
        self.environment = environment
        self.settings = environment.settings
        self._selection = State(initialValue: initialPage)
    }

    var body: some View {
        ZStack {
            SettingsGlassBackdrop(
                accent: settings.effectiveAccentColor,
                secondary: settings.effectiveThemeStyle == .obsidian
                    ? Color.blue
                    : settings.effectiveThemeStyle.secondaryAccentColor
            )

            HStack(spacing: 0) {
                sidebar
                    .frame(width: 190)

                Rectangle()
                    .fill(Color.white.opacity(0.09))
                    .frame(width: 0.7)

                VStack(alignment: .leading, spacing: 0) {
                    pageHeader
                    pageContent
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .tint(settings.effectiveAccentColor)
        .frame(minWidth: 720, idealWidth: 800, minHeight: 520, idealHeight: 570)
        .preferredColorScheme(.dark)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                BondexLogoMark()
                .frame(width: 36, height: 36)
                .shadow(color: settings.effectiveAccentColor.opacity(0.28), radius: 10, y: 4)

                VStack(alignment: .leading, spacing: 1) {
                    Text("Bondex Notch")
                        .font(.system(size: 13, weight: .semibold))
                    Text("Settings")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 17)
            .padding(.bottom, 18)

            VStack(spacing: 5) {
                ForEach(SettingsPage.allCases) { page in
                    SettingsSidebarButton(
                        page: page,
                        isSelected: selection == page,
                        accent: settings.effectiveAccentColor
                    ) {
                        withAnimation(.easeOut(duration: 0.16)) { selection = page }
                    }
                }
            }
            .padding(.horizontal, 10)

            Spacer()

            HStack(spacing: 7) {
                Text("Free and open source")
                    .font(.system(size: 10, weight: .semibold))
                Spacer()
                Text(Bundle.main.shortVersion)
                    .font(.system(size: 9, weight: .medium).monospacedDigit())
                    .foregroundStyle(.tertiary)
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, 16)
            .padding(.vertical, 13)
        }
        .background(.ultraThinMaterial)
        .overlay(alignment: .trailing) {
            LinearGradient(
                colors: [.clear, Color.white.opacity(0.045)],
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(width: 36)
            .allowsHitTesting(false)
        }
    }

    private var pageHeader: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(selection.title)
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)
                Text(selection.subtitle)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: selection.systemImage)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(settings.effectiveAccentColor)
                .frame(width: 38, height: 38)
                .background(.thinMaterial, in: RoundedRectangle(
                    cornerRadius: 12, style: .continuous
                ))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(settings.effectiveAccentColor.opacity(0.2), lineWidth: 0.8)
                )
        }
        .padding(.horizontal, 24)
        .padding(.top, 20)
        .padding(.bottom, 13)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var pageContent: some View {
        switch selection {
        case .general:
            GeneralSettings(environment: environment, settings: settings)
        case .widgets:
            WidgetSettings(environment: environment, settings: settings)
        case .profiles:
            ProfileSettings(environment: environment)
        case .shortcuts:
            ShortcutSettings(settings: settings)
        case .appearance:
            AppearanceSettings(settings: settings)
        case .permissions:
            PermissionsSettings(environment: environment)
        }
    }
}

private struct SettingsSidebarButton: View {
    let page: SettingsPage
    let isSelected: Bool
    let accent: Color
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: page.systemImage)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(isSelected ? accent : Color.secondary)
                    .frame(width: 18)
                Text(page.title)
                    .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                Spacer()
            }
            .foregroundStyle(isSelected ? Color.primary : Color.secondary)
            .padding(.horizontal, 11)
            .frame(height: 36)
            .background {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(
                        isSelected
                            ? AnyShapeStyle(.thinMaterial)
                            : AnyShapeStyle(Color.white.opacity(hovering ? 0.055 : 0))
                    )
            }
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(
                        isSelected ? accent.opacity(0.2) : Color.clear,
                        lineWidth: 0.75
                    )
            }
            .shadow(color: isSelected ? accent.opacity(0.08) : .clear, radius: 8, y: 3)
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct SettingsGlassBackdrop: View {
    let accent: Color
    var secondary: Color = .blue

    var body: some View {
        ZStack {
            Color(red: 0.055, green: 0.06, blue: 0.075)
            RadialGradient(
                colors: [accent.opacity(0.14), accent.opacity(0.035), .clear],
                center: .topTrailing,
                startRadius: 0,
                endRadius: 430
            )
            RadialGradient(
                colors: [secondary.opacity(0.075), .clear],
                center: .bottomLeading,
                startRadius: 0,
                endRadius: 360
            )
            Rectangle().fill(.ultraThinMaterial).opacity(0.48)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

extension View {
    func modernSettingsForm() -> some View {
        self
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .background(Color.clear)
            .controlSize(.regular)
    }
}

private extension Bundle {
    var shortVersion: String {
        object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }
}

// MARK: - General

private struct GeneralSettings: View {
    @ObservedObject var environment: AppEnvironment
    @ObservedObject var settings: SettingsStore
    @ObservedObject private var hotKeys: GlobalHotKeyService
    @ObservedObject private var updates: UpdateService
    @State private var backupStatus: String?
    @State private var backupStatusIsError = false

    init(environment: AppEnvironment, settings: SettingsStore) {
        self.environment = environment
        self.settings = settings
        self.hotKeys = environment.globalHotKey
        self.updates = environment.updates
    }

    private var versionText: String {
        // A bare `swift build` binary has no Info.plist, so no version to show.
        guard let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String else {
            return "Bondex Notch"
        }
        return "Bondex Notch \(version)"
    }

    private var lastCheckText: String {
        guard let date = updates.lastCheck else { return "\(versionText) · not checked yet" }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        return "\(versionText) · checked \(formatter.localizedString(for: date, relativeTo: Date()))"
    }

    private var updatesSection: some View {
        Section("Updates") {
            if let error = updates.startError {
                Label(
                    "\(versionText) can't check for updates: \(error) Download the latest version from GitHub.",
                    systemImage: "exclamationmark.triangle.fill"
                )
                .font(.caption)
                .foregroundStyle(.orange)
                .fixedSize(horizontal: false, vertical: true)
                Button("Open Releases") {
                    NSWorkspace.shared.open(URL(string: "https://github.com/RithyBondeth/Bondex-Notch/releases/latest")!)
                }
            } else if updates.isConfigured {
                Toggle(
                    "Check for updates automatically",
                    isOn: Binding(
                        get: { updates.automaticallyChecks },
                        set: { updates.setAutomaticallyChecks($0) }
                    )
                )
                HStack {
                    Text(lastCheckText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button(updates.waitingVersion.map { "Update to \($0)…" } ?? "Check Now") {
                        updates.checkNow()
                    }
                    .disabled(!updates.canCheck)
                }
                Text("""
                Asks GitHub for the latest release about once a day. Nothing \
                about this Mac is sent, and every download is checked against \
                the key built into the app before it is installed.
                """)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("\(versionText). This copy was built from source, so it does not update itself.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func shortcutRow(
        _ title: String,
        isOn: Binding<Bool>,
        hotKey: Binding<HotKey>,
        defaultValue: HotKey,
        action: GlobalHotKeyService.Action
    ) -> some View {
        let all: [(GlobalHotKeyService.Action, String, HotKey)] = [
            (.panel, "opening the notch", settings.preferences.globalShortcut),
            (.quickCapture, "Quick Capture", settings.preferences.quickCaptureShortcut),
            (.commandPalette, "the Command Palette", settings.preferences.commandPaletteShortcut)
        ]
        return HStack(alignment: .firstTextBaseline) {
            Toggle(title, isOn: isOn)
            Spacer()
            ShortcutRecorder(
                hotKey: hotKey,
                defaultValue: defaultValue,
                others: all.filter { $0.0 != action }.map { (name: $0.1, hotKey: $0.2) },
                isUnavailable: isOn.wrappedValue && hotKeys.unavailable.contains(action),
                onRecordingChange: { environment.setShortcutsPaused($0) }
            )
            .disabled(!isOn.wrappedValue)
        }
    }

    var body: some View {
        Form {
            Section {
                Toggle("Launch at login", isOn: binding(\.launchAtLogin))
                if let error = settings.launchAtLoginError {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }

            Section("Interaction") {
                Toggle("Expand when the pointer reaches the notch", isOn: binding(\.expandOnHover))
                Toggle("Show a compact peek while media is playing", isOn: binding(\.peekWhilePlaying))
                Toggle("Hide automatically in full-screen apps", isOn: binding(\.hideInFullscreen))
                Text("""
                Conceals the notch and suppresses hover while full-screen video, games, \
                or Spaces are active. Your global shortcut still opens it anytime.
                """)
                .font(.caption)
                .foregroundStyle(.secondary)

                Toggle("Hide automatically during Mission Control", isOn: binding(\.hideInMissionControl))
                Text("""
                Steps aside while Mission Control or Exposé is open so Desktop Space names \
                stay clear, while remaining available when dragging files onto the Shelf.
                """)
                .font(.caption)
                .foregroundStyle(.secondary)

                Toggle("Trackpad and scroll gestures on the notch", isOn: binding(\.gesturesEnabled))
                Text("""
                Swipe up to close, swipe sideways on the trackpad to switch tabs or \
                skip tracks, and scroll directly over volume or brightness bars.
                """)
                .font(.caption)
                .foregroundStyle(.secondary)

                HStack {
                    Text("Hover delay")
                    Slider(value: binding(\.hoverDelay), in: 0...0.6, step: 0.02)
                    Text(String(format: "%.2fs", settings.preferences.hoverDelay))
                        .font(.caption.monospacedDigit())
                        .frame(width: 46, alignment: .trailing)
                }
                .disabled(!settings.preferences.expandOnHover)
                Text("""
                How long the pointer has to rest on the notch before it opens. \
                Raise this if the panel opens while you are on your way to the menu bar.
                """)
                .font(.caption)
                .foregroundStyle(.secondary)

                HStack {
                    Text("Close delay")
                    Slider(value: binding(\.closeDelay), in: 0...1.5, step: 0.05)
                    Text(String(format: "%.2fs", settings.preferences.closeDelay))
                        .font(.caption.monospacedDigit())
                        .frame(width: 46, alignment: .trailing)
                }
                Text("How long the panel waits after the pointer leaves before closing.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Picker("Show the notch on", selection: binding(\.notchDisplay)) {
                    ForEach(NotchDisplay.allCases) { display in
                        Text(display.displayName).tag(display)
                    }
                }
                Text(settings.preferences.notchDisplay.detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            updatesSection

            Section("Backup & portability") {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Settings JSON backup")
                            .font(.system(size: 13, weight: .medium))
                        Text("Export your widgets, appearance, profiles, and shortcuts to move to another Mac or keep in dotfiles.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Export…") { exportSettings() }
                    Button("Import…") { importSettings() }
                }
                if let backupStatus {
                    Text(backupStatus)
                        .font(.caption)
                        .foregroundStyle(backupStatusIsError ? .orange : .green)
                }
            }

            Section("Feedback & support") {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Send feedback or report an issue")
                            .font(.system(size: 13, weight: .medium))
                        Text("Email system diagnostics directly to the Bondex developer team.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Send Feedback…") {
                        sendFeedback()
                    }
                    .buttonStyle(.borderedProminent)
                }
            }

            Section("Keyboard & accessibility") {
                shortcutRow(
                    "Open the notch",
                    isOn: binding(\.globalHotKeyEnabled),
                    hotKey: binding(\.globalShortcut),
                    defaultValue: Preferences().globalShortcut,
                    action: .panel
                )
                shortcutRow(
                    "Quick Capture",
                    isOn: binding(\.quickCaptureHotKeyEnabled),
                    hotKey: binding(\.quickCaptureShortcut),
                    defaultValue: Preferences().quickCaptureShortcut,
                    action: .quickCapture
                )
                .disabled(!settings.preferences.quickCaptureEnabled)
                shortcutRow(
                    "Command Palette",
                    isOn: binding(\.commandPaletteHotKeyEnabled),
                    hotKey: binding(\.commandPaletteShortcut),
                    defaultValue: Preferences().commandPaletteShortcut,
                    action: .commandPalette
                )

                Toggle(
                    "Announce important updates with VoiceOver",
                    isOn: binding(\.announceImportantUpdates)
                )

                HStack {
                    Text("Hardware HUD duration")
                    Slider(value: binding(\.systemHUDDuration), in: 0.8...5, step: 0.1)
                    Text(String(format: "%.1fs", settings.preferences.systemHUDDuration))
                        .font(.caption.monospacedDigit())
                        .frame(width: 40, alignment: .trailing)
                }

                Text("""
                Escape closes the panel; Left/Right Arrow or ⌘[/⌘] switch tabs; ⌘, opens \
                Settings; ⌘K toggles the Command Palette; and ⌘1–⌘9 copies items on the \
                Clipboard tab.
                """)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .modernSettingsForm()
    }

    private func exportSettings() {
        let panel = NSSavePanel()
        panel.title = "Export Bondex Notch Settings"
        panel.nameFieldStringValue = "BondexNotch-Settings.json"
        panel.allowedContentTypes = [.json]
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data = try settings.exportPreferencesJSON()
            try data.write(to: url, options: .atomic)
            backupStatusIsError = false
            backupStatus = "Exported settings to \(url.lastPathComponent)."
        } catch {
            backupStatusIsError = true
            backupStatus = "Could not export settings: \(error.localizedDescription)"
        }
    }

    private func importSettings() {
        let panel = NSOpenPanel()
        panel.title = "Import Bondex Notch Settings"
        panel.allowedContentTypes = [.json]
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data = try Data(contentsOf: url)
            if settings.importPreferencesJSON(data) {
                backupStatusIsError = false
                backupStatus = "Imported settings from \(url.lastPathComponent)."
            } else {
                backupStatusIsError = true
                backupStatus = "That file is not a valid Bondex Notch settings backup."
            }
        } catch {
            backupStatusIsError = true
            backupStatus = "Could not read settings file: \(error.localizedDescription)"
        }
    }

    private func binding<T>(_ keyPath: WritableKeyPath<Preferences, T>) -> Binding<T> {
        Binding(
            get: { settings.preferences[keyPath: keyPath] },
            set: { settings.preferences[keyPath: keyPath] = $0 }
        )
    }

    private func sendFeedback() {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        let osVersion = ProcessInfo.processInfo.operatingSystemVersionString
        let hasNotch = (NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) != nil) ? "Yes" : "No"
        let subject = "Bondex Notch Feedback (v\(version))".addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        let body = """
        [Describe your feedback, feature request, or issue here]

        ---
        App Version: \(version)
        macOS: \(osVersion)
        Hardware Notch: \(hasNotch)
        """.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""

        if let url = URL(string: "mailto:support@bondeth.site?subject=\(subject)&body=\(body)") {
            NSWorkspace.shared.open(url)
        }
    }
}

// MARK: - Widgets

private struct WidgetSettings: View {
    @ObservedObject var environment: AppEnvironment
    @ObservedObject var settings: SettingsStore
    /// Observed directly so the browser hint appears the moment a poll finds a
    /// browser with JavaScript still switched off.
    @ObservedObject private var nowPlaying: NowPlayingService
    @ObservedObject private var meetings: UpcomingMeetingService

    init(environment: AppEnvironment, settings: SettingsStore) {
        self.environment = environment
        self.settings = settings
        self.nowPlaying = environment.nowPlaying
        self.meetings = environment.meetings
    }

    var body: some View {
        Form {
            if let profile = settings.activeProfile {
                // While a profile is active its own widget list and tab order
                // decide what the notch shows. Without saying so, the toggles
                // and arrows below appeared to do nothing at all.
                Section {
                    Label {
                        Text("""
                        The \(profile.displayName) profile is active, so its own widget \
                        list and tab order are in use. Changes here apply when no profile \
                        is active; edit the profile under Profiles.
                        """)
                        .font(.caption)
                    } icon: {
                        Image(systemName: profile.systemImage)
                            .foregroundStyle(settings.effectiveAccentColor)
                    }
                }
            }

            Section("Widgets") {
                Toggle("Music", isOn: binding(\.musicWidgetEnabled))
                Toggle("Agent activity", isOn: binding(\.agentActivityEnabled))
                Toggle("Agent usage dashboard", isOn: binding(\.agentUsageEnabled))
                Toggle("System", isOn: binding(\.systemWidgetEnabled))
                Toggle("Show hardware controls in notch", isOn: binding(\.systemHUDEnabled))
                Toggle("Microphone and camera privacy indicator", isOn: binding(\.privacyIndicatorsEnabled))
                Toggle("Show system summary on Home", isOn: binding(\.showSystemSummaryOnHome))
                    .disabled(!settings.preferences.systemWidgetEnabled)
                Toggle("Custom live activities", isOn: binding(\.customLiveActivitiesEnabled))
                Toggle("Focus timer", isOn: binding(\.focusTimerEnabled))
                Stepper(
                    "Default focus: \(settings.preferences.defaultFocusMinutes) minutes",
                    value: binding(\.defaultFocusMinutes),
                    in: 5...90,
                    step: 5
                )
                .disabled(!settings.preferences.focusTimerEnabled)

                Toggle("Upcoming meetings", isOn: meetingsBinding)
                Toggle(
                    "Show meeting titles in compact notch",
                    isOn: binding(\.showMeetingTitlesInPeek)
                )
                .disabled(!settings.preferences.upcomingMeetingsEnabled)
                if settings.preferences.upcomingMeetingsEnabled,
                   !meetings.availableCalendars.isEmpty {
                    let excluded = Set(settings.preferences.excludedCalendarIDs)
                    let includedCount = meetings.availableCalendars.filter { !excluded.contains($0.id) }.count
                    DisclosureGroup("Calendars (\(includedCount) of \(meetings.availableCalendars.count))") {
                        ForEach(meetings.availableCalendars) { calendar in
                            Toggle(isOn: calendarIncludedBinding(calendar.id)) {
                                HStack(spacing: 7) {
                                    Circle()
                                        .fill(calendar.colorHex.flatMap(Color.init(hexRGB:)) ?? .accentColor)
                                        .frame(width: 8, height: 8)
                                    Text(calendar.title)
                                    if !calendar.sourceTitle.isEmpty {
                                        Text(calendar.sourceTitle)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    }
                }
                Toggle("Activity feed", isOn: binding(\.activityFeedEnabled))
                Toggle("Clipboard history", isOn: binding(\.clipboardHistoryEnabled))
                Toggle("Quick Capture", isOn: binding(\.quickCaptureEnabled))
                Toggle(
                    "Enhance captures with Apple Intelligence",
                    isOn: binding(\.appleIntelligenceCaptureEnabled)
                )
                .disabled(!settings.preferences.quickCaptureEnabled)
                Text("Enhancement is always user-triggered and uses Apple's on-device model when available.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .disabled(!settings.preferences.quickCaptureEnabled)
                Toggle("Custom shortcuts", isOn: binding(\.customShortcutsEnabled))
            }

            Section {
                Toggle("Wellness buddy", isOn: binding(\.buddyEnabled))
                Group {
                    Stepper(
                        "Ask for a break after \(settings.preferences.buddyBreakMinutes) minutes",
                        value: binding(\.buddyBreakMinutes),
                        in: 20...120,
                        step: 5
                    )
                    Stepper(
                        "Water goal: \(settings.preferences.buddyWaterGoal) glasses",
                        value: binding(\.buddyWaterGoal),
                        in: 1...20
                    )
                    Stepper(
                        "Break goal: \(settings.preferences.buddyBreakGoal) breaks",
                        value: binding(\.buddyBreakGoal),
                        in: 1...16
                    )
                    Toggle("Show the buddy beside the notch when a break is due", isOn: binding(\.buddyNudgesInNotch))
                }
                .disabled(!settings.preferences.buddyEnabled)
            } header: {
                Text("Wellness Buddy")
            } footer: {
                Text("""
                A small plant that wilts the longer you work without a break, and \
                perks up when you step away for five minutes or log a glass of water. \
                Only the time since your last keystroke or click is read — never what \
                you type — and no permission is needed.
                """)
                .font(.caption)
            }

            Section("Files") {
                Toggle("File activity", isOn: binding(\.fileActivityEnabled))
                Toggle("Drop shelf", isOn: binding(\.shelfEnabled))
            }

            Section("Tab order") {
                ForEach(settings.standardOrderedTabs) { tab in
                    HStack {
                        Label(tab.title, symbol: tab.systemImage)
                        Spacer()
                        Button {
                            move(tab, by: -1)
                        } label: {
                            Image(systemName: "chevron.up")
                        }
                        .buttonStyle(.borderless)
                        .disabled(settings.standardOrderedTabs.first == tab)
                        .help("Move " + tab.title + " left")

                        Button {
                            move(tab, by: 1)
                        } label: {
                            Image(systemName: "chevron.down")
                        }
                        .buttonStyle(.borderless)
                        .disabled(settings.standardOrderedTabs.last == tab)
                        .help("Move " + tab.title + " right")
                    }
                }
            }

            Section {
                Picker("Auto-clear system clipboard", selection: binding(\.clipboardAutoClear)) {
                    ForEach(ClipboardAutoClear.allCases) { policy in
                        Text(policy.displayName).tag(policy)
                    }
                }
                .disabled(!settings.preferences.clipboardHistoryEnabled)

                Toggle(
                    "Automatically strip tracking parameters from copied links",
                    isOn: binding(\.autoCleanCopiedURLs)
                )
                .disabled(!settings.preferences.clipboardHistoryEnabled)

                Text("Clipboard items stay in memory for this session and are never written to disk. Entries marked concealed or transient by password managers are ignored. Auto-clear empties macOS's system clipboard while keeping your Bondex history. Set Bondex Notch to Allow under Privacy & Security › Paste from Other Apps to keep a history without being asked each time.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } header: {
                Text("Clipboard Privacy")
            }

            Section {
                Text("Uses device running-state APIs without opening or recording either device. macOS does not provide a public API that identifies which app is using it.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } header: {
                Text("Privacy Indicator")
            }

            Section {
                Text(liveCommands)
                    .font(.caption.monospaced())
                    .textSelection(.enabled)
                Button("Copy example commands") { copyLiveCommands() }
            } header: {
                Text("Custom Live Activities")
            } footer: {
                Text("Use these from scripts, Shortcuts, build tools, or any terminal.")
                    .font(.caption)
            }

            Section {
                Toggle(
                    "Notify when an agent needs you",
                    isOn: binding(\.notifyWhenAgentNeedsYou)
                )
                Text("""
                The notch turns amber the moment an agent stops for a permission \
                prompt or a question. A macOS notification follows only if it is \
                still waiting after 20 seconds, so you are not pinged while you \
                are watching.
                """)
                .font(.caption)
                .foregroundStyle(.secondary)
                Toggle(
                    "Notify when a long run finishes",
                    isOn: binding(\.notifyWhenAgentRunFinishes)
                )
                Text("For runs of two minutes or more.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                AgentSetupHelp(environment: environment)
            } header: {
                Text("Agent Activity")
            } footer: {
                Text("""
                Shows a mark beside the notch while Claude Code, Codex, \
                Antigravity, Cursor, or Gemini CLI is working, with what it is \
                doing and how long it has been at it.
                """)
                .font(.caption)
            }

            Section {
                Text("""
                Tokens, spend, projects and models come from Claude Code's, \
                Codex's and Antigravity's own local transcripts. Codex records \
                its plan and limits in the same logs; Claude's limits come from \
                the Claude desktop app, which keeps them while it runs, and its \
                plan from the account profile Claude Code caches. Antigravity's \
                plan is detected automatically from its local sign-in logs. \
                Spend is what the tokens would cost at public API prices.
                """)
                .font(.caption)
                .foregroundStyle(.secondary)
            } header: {
                Text("Agent Usage")
            } footer: {
                Text("Read-only and on this Mac. Bondex signs in to nothing and sends nothing.")
                    .font(.caption)
            }

            Section {
                Toggle("Include browser tabs", isOn: binding(\.browserMediaEnabled))
                    .disabled(!settings.preferences.musicWidgetEnabled)

                BrowserExtensionSetupRow(nowPlaying: nowPlaying)
                    .disabled(!settings.preferences.musicWidgetEnabled || !settings.preferences.browserMediaEnabled)

                if let browser = nowPlaying.blockedBrowser {
                    Text(browser.javaScriptHint)
                        .font(.caption)
                        .foregroundStyle(.orange)
                    BrowserFixButton(nowPlaying: nowPlaying, browser: browser)
                }
            } header: {
                Text("Media")
            } footer: {
                Text("""
                Music and Spotify report playback directly. For browsers, Bondex \
                automatically detects playing tabs with zero setup, and the optional \
                Companion Extension adds permanent full scrubbing and transport controls \
                across Dia, Chrome, Arc, Brave, Edge, and Firefox with no launch flags.
                """)
                .font(.caption)
            }

            Section {
                LabeledContent("Watching") {
                    Text(watchedFolderPath)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                HStack(spacing: 8) {
                    Button("Choose Folder…") { chooseWatchedFolder() }
                    if hasCustomWatchedFolder {
                        Button("Reset to Downloads") {
                            settings.preferences.downloadsFolderBookmark = nil
                        }
                    }
                }
            } header: {
                Text("File Activity")
            } footer: {
                Text("Bondex reports transfers landing in this folder.")
                    .font(.caption)
            }
        }
        .modernSettingsForm()
    }

    private var watchedFolderPath: String {
        FileActivityService.resolveDirectory(from: settings.preferences.downloadsFolderBookmark)
            .url.path(percentEncoded: false)
    }

    private var hasCustomWatchedFolder: Bool {
        FileActivityService.resolveDirectory(from: settings.preferences.downloadsFolderBookmark)
            .isCustom
    }

    private func chooseWatchedFolder() {
        let panel = NSOpenPanel()
        panel.title = "Choose a folder to watch"
        panel.prompt = "Watch Folder"
        panel.directoryURL = FileActivityService.resolveDirectory(
            from: settings.preferences.downloadsFolderBookmark
        ).url
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url,
              let bookmark = FileActivityService.bookmark(for: url)
        else { return }
        settings.preferences.downloadsFolderBookmark = bookmark
    }

    private func binding<T>(_ keyPath: WritableKeyPath<Preferences, T>) -> Binding<T> {
        Binding(
            get: { settings.preferences[keyPath: keyPath] },
            set: { settings.preferences[keyPath: keyPath] = $0 }
        )
    }

    private var meetingsBinding: Binding<Bool> {
        Binding(
            get: { settings.preferences.upcomingMeetingsEnabled },
            set: { enabled in
                settings.preferences.upcomingMeetingsEnabled = enabled
                if enabled, environment.meetings.authorizationStatus != .fullAccess {
                    environment.meetings.requestAuthorization()
                }
            }
        )
    }

    private func calendarIncludedBinding(_ id: String) -> Binding<Bool> {
        Binding(
            get: { !settings.preferences.excludedCalendarIDs.contains(id) },
            set: { included in
                var excluded = Set(settings.preferences.excludedCalendarIDs)
                if included {
                    excluded.remove(id)
                } else {
                    excluded.insert(id)
                }
                settings.preferences.excludedCalendarIDs = Array(excluded).sorted()
            }
        )
    }

    private func move(_ tab: NotchTab, by offset: Int) {
        // The standard order, not `orderedTabs`: with a profile active that is
        // the profile's own subset, and writing it here scrambled the global
        // layout the user returns to when the profile ends.
        var order = settings.standardOrderedTabs
        guard let source = order.firstIndex(of: tab) else { return }
        let destination = source + offset
        guard order.indices.contains(destination) else { return }
        order.swapAt(source, destination)
        settings.preferences.widgetOrder = order
    }

    private var liveCommands: String {
        let binary = Bundle.main.executableURL?.path ?? "BondexNotch"
        return """
        "\(binary)" --live-start build --title "Building release" --progress 0.2
        "\(binary)" --live-update build --subtitle "Running tests" --progress 0.75
        "\(binary)" --live-finish build --message "Build succeeded"
        """
    }

    private func copyLiveCommands() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(liveCommands, forType: .string)
    }
}

// MARK: - Custom shortcuts

private struct ShortcutSettings: View {
    @ObservedObject var settings: SettingsStore

    @State private var shortcutName = ""
    @State private var websiteTitle = ""
    @State private var websiteURL = ""
    @State private var selectedWidget: NotchTab = .system

    private var actions: [CustomAction] { settings.preferences.customActions }
    private var canAdd: Bool { actions.count < 8 }
    private var toggleableTabs: [NotchTab] {
        NotchTab.allCases.filter { $0 != .home && $0 != .shortcuts }
    }
    private var parsedWebsiteURL: URL? {
        CustomActionService.validatedWebURL(from: websiteURL)
    }

    var body: some View {
        Form {
            Section {
                if actions.isEmpty {
                    Text("No actions yet. Add an application, website, Apple Shortcut, Keep Awake toggle, or widget toggle below.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(Array(actions.enumerated()), id: \.element.id) { index, action in
                        actionRow(action, at: index)
                    }
                }
            } header: {
                Text("Quick actions")
            } footer: {
                Text("Up to eight actions appear as compact tiles in the Shortcuts tab.")
                    .font(.caption)
            }

            Section("Open an application") {
                Button("Choose Application…") { chooseApplication() }
                    .disabled(!canAdd)
                Text("The app is resolved by bundle identifier first, so moving it does not break the action.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Open a website") {
                TextField("Address (e.g. github.com)", text: $websiteURL)
                TextField("Label (optional)", text: $websiteTitle)
                Button("Add Website") { addWebsite() }
                    .disabled(!canAdd || parsedWebsiteURL == nil)
                Text("Opens in your default browser. Only http and https links are allowed.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Run an Apple Shortcut") {
                TextField("Exact Shortcut name", text: $shortcutName)
                Button("Add Apple Shortcut") { addAppleShortcut() }
                    .disabled(
                        !canAdd
                            || shortcutName.trimmingCharacters(
                                in: .whitespacesAndNewlines
                            ).isEmpty
                    )
                Text("Runs with the macOS shortcuts command using the saved name as a single argument.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("System utility") {
                Button("Add Keep Awake Toggle") { addKeepAwake() }
                    .disabled(!canAdd || actions.contains(where: { $0.target == .keepAwake }))
                Text("Prevents your display from sleeping with one click.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Toggle a widget") {
                Picker("Widget", selection: $selectedWidget) {
                    ForEach(toggleableTabs) { tab in
                        Label(tab.title, symbol: tab.systemImage).tag(tab)
                    }
                }
                Button("Add Widget Toggle") { addWidgetToggle() }
                    .disabled(!canAdd)
            }
        }
        .modernSettingsForm()
    }

    private func actionRow(_ action: CustomAction, at index: Int) -> some View {
        HStack(spacing: 9) {
            SymbolIcon(name: action.systemImage, size: 12, weight: .semibold)
                .foregroundStyle(settings.effectiveAccentColor)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 2) {
                TextField("Action name", text: titleBinding(for: action.id))
                    .textFieldStyle(.plain)
                    .font(.body.weight(.medium))
                Text(action.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button {
                moveAction(at: index, by: -1)
            } label: {
                Image(systemName: "chevron.up")
            }
            .buttonStyle(.borderless)
            .disabled(index == 0)
            .help("Move up")

            Button {
                moveAction(at: index, by: 1)
            } label: {
                Image(systemName: "chevron.down")
            }
            .buttonStyle(.borderless)
            .disabled(index == actions.count - 1)
            .help("Move down")

            Button(role: .destructive) {
                removeAction(action.id)
            } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
            .help("Remove action")
        }
    }

    private func titleBinding(for id: UUID) -> Binding<String> {
        Binding(
            get: { actions.first(where: { $0.id == id })?.title ?? "" },
            set: { value in
                var next = actions
                guard let index = next.firstIndex(where: { $0.id == id }) else { return }
                next[index].title = String(value.prefix(40))
                settings.preferences.customActions = next
            }
        )
    }

    private func chooseApplication() {
        let panel = NSOpenPanel()
        panel.title = "Choose an application"
        panel.prompt = "Add Action"
        panel.directoryURL = URL(fileURLWithPath: "/Applications", isDirectory: true)
        panel.allowedContentTypes = [.application]
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }

        let bundle = Bundle(url: url)
        let name = bundle?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? bundle?.object(forInfoDictionaryKey: "CFBundleName") as? String
            ?? url.deletingPathExtension().lastPathComponent
        add(CustomAction(
            title: name,
            target: .application(
                bundleIdentifier: bundle?.bundleIdentifier,
                path: url.path
            )
        ))
    }

    private func addAppleShortcut() {
        let name = shortcutName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        add(CustomAction(title: name, target: .appleShortcut(name: name)))
        shortcutName = ""
    }

    private func addWebsite() {
        guard let url = parsedWebsiteURL else { return }
        let customLabel = websiteTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = customLabel.isEmpty
            ? (CustomActionService.displayHost(for: url.absoluteString) ?? "Website")
            : String(customLabel.prefix(40))
        add(CustomAction(title: title, target: .openURL(url.absoluteString)))
        websiteTitle = ""
        websiteURL = ""
    }

    private func addKeepAwake() {
        add(CustomAction(title: "Keep Awake", target: .keepAwake))
    }

    private func addWidgetToggle() {
        add(CustomAction(
            title: selectedWidget.title,
            target: .toggleWidget(selectedWidget)
        ))
    }

    private func add(_ action: CustomAction) {
        guard canAdd, !actions.contains(where: { $0.target == action.target }) else { return }
        settings.preferences.customActions.append(action)
    }

    private func removeAction(_ id: UUID) {
        settings.preferences.customActions.removeAll { $0.id == id }
    }

    private func moveAction(at index: Int, by offset: Int) {
        let destination = index + offset
        guard actions.indices.contains(index), actions.indices.contains(destination) else { return }
        var next = actions
        next.swapAt(index, destination)
        settings.preferences.customActions = next
    }
}

// MARK: - Appearance

private struct AppearanceSettings: View {
    @ObservedObject var settings: SettingsStore
    @State private var previewMode: AppearancePreviewMode = .expanded

    var body: some View {
        Form {
            Section {
                NotchAppearancePreview(
                    settings: settings,
                    mode: previewMode
                )
                .listRowInsets(EdgeInsets(top: 6, leading: 6, bottom: 6, trailing: 6))
            } header: {
                HStack {
                    Text("Live preview")
                    Spacer()
                    Picker("Preview state", selection: $previewMode) {
                        ForEach(AppearancePreviewMode.allCases) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .controlSize(.small)
                    .frame(width: 210)
                }
            }

            Section {
                ThemeStyleGallery(settings: settings)

                Toggle("Theme decorative accents", isOn: binding(\.themeDecorationsEnabled))
                Text("Adds subtle edge details such as HUD brackets, starlight sparkles, sakura petals, and dual-tone neon rails without affecting idle CPU.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                HStack(spacing: 10) {
                    BuddyMascot(
                        energy: 0.92,
                        isAnimated: false,
                        skin: settings.effectiveBuddySkin
                    )
                    .frame(width: 30, height: 30)

                    Picker("Wellness buddy style", selection: binding(\.buddySkinOverride)) {
                        ForEach(Theme.BuddySkinPreference.allCases) { option in
                            Text(option.displayName).tag(option)
                        }
                    }
                }
            } header: {
                HStack {
                    Text("Theme style")
                    Spacer()
                    Text(settings.preferences.themeStyle.displayName)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(settings.effectiveAccentColor)
                }
            }

            Section("Accent") {
                Picker("Accent", selection: Binding(
                    get: { settings.preferences.accent },
                    set: { settings.preferences.accent = $0 }
                )) {
                    ForEach(Theme.Accent.allCases) { accent in
                        HStack {
                            Circle()
                                .fill(accent == .custom ? settings.effectiveAccentColor : accent.color)
                                .frame(width: 10, height: 10)
                            Text(accent.displayName)
                        }
                        .tag(accent)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()

                ColorPicker("Custom color", selection: customAccent, supportsOpacity: false)
            }

            Section("Panel") {
                Picker("Background", selection: binding(\.panelStyle)) {
                    ForEach(Theme.PanelStyle.allCases) { style in
                        Text(style.displayName).tag(style)
                    }
                }

                Picker("External display shape", selection: binding(\.notchSilhouette)) {
                    ForEach(NotchSilhouette.allCases) { silhouette in
                        Text(silhouette.displayName).tag(silhouette)
                    }
                }
                Text(settings.preferences.notchSilhouette.detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                valueSlider(
                    "Width",
                    value: binding(\.panelWidth),
                    range: 440...680,
                    step: 10,
                    valueLabel: "\(Int(settings.preferences.panelWidth)) pt"
                )
                valueSlider(
                    "Opacity",
                    value: binding(\.panelOpacity),
                    range: 0.65...1,
                    step: 0.05,
                    valueLabel: "\(Int(settings.preferences.panelOpacity * 100))%"
                )
                valueSlider(
                    "Bottom corners",
                    value: binding(\.bottomCornerRadius),
                    range: 10...38,
                    step: 1,
                    valueLabel: "\(Int(settings.preferences.bottomCornerRadius)) pt"
                )
                valueSlider(
                    "Top flare",
                    value: binding(\.flareRadius),
                    range: 5...20,
                    step: 1,
                    valueLabel: "\(Int(settings.preferences.flareRadius)) pt"
                )
                valueSlider(
                    "Rim",
                    value: binding(\.rimStrength),
                    range: 0...1,
                    step: 0.1,
                    valueLabel: "\(Int(settings.preferences.rimStrength * 100))%"
                )
                valueSlider(
                    "Shadow",
                    value: binding(\.shadowStrength),
                    range: 0...1,
                    step: 0.1,
                    valueLabel: "\(Int(settings.preferences.shadowStrength * 100))%"
                )

                DisclosureGroup("Camera-fit calibration") {
                    valueSlider(
                        "Notch width offset",
                        value: binding(\.cameraFitWidthOffset),
                        range: -16...16,
                        step: 1,
                        valueLabel: signedPoints(settings.preferences.cameraFitWidthOffset)
                    )
                    valueSlider(
                        "Notch height offset",
                        value: binding(\.cameraFitHeightOffset),
                        range: -4...4,
                        step: 1,
                        valueLabel: signedPoints(settings.preferences.cameraFitHeightOffset)
                    )
                    HStack {
                        Text("Fine-tunes alignment to the physical camera cutout on notched MacBooks.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        if settings.preferences.cameraFitWidthOffset != 0
                            || settings.preferences.cameraFitHeightOffset != 0 {
                            Button("Zero") {
                                settings.preferences.cameraFitWidthOffset = 0
                                settings.preferences.cameraFitHeightOffset = 0
                            }
                            .controlSize(.small)
                        }
                    }
                }
            }

            Section("Motion & feel") {
                Picker("Animation speed", selection: Binding(
                    get: { settings.preferences.motionSpeed },
                    set: { settings.preferences.motionSpeed = $0 }
                )) {
                    ForEach(Motion.Speed.allCases) { speed in
                        Text(speed.displayName).tag(speed)
                    }
                }
                .pickerStyle(.segmented)

                Toggle("Subtle trackpad haptic feedback", isOn: binding(\.hapticsEnabled))
                Text("Adds light Force Touch feedback when switching tabs, pinning, muting, or reaching slider limits.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Button("Reset appearance") { settings.resetAppearance() }
            }
        }
        .modernSettingsForm()
    }

    private func signedPoints(_ value: Double) -> String {
        let rounded = Int(value.rounded())
        return rounded > 0 ? "+\(rounded) pt" : "\(rounded) pt"
    }

    private var customAccent: Binding<Color> {
        Binding(
            get: { Color(hexRGB: settings.preferences.customAccentHex) ?? .white },
            set: {
                if let hex = $0.hexRGB { settings.preferences.customAccentHex = hex }
                settings.preferences.accent = .custom
            }
        )
    }

    private func binding<T>(_ keyPath: WritableKeyPath<Preferences, T>) -> Binding<T> {
        Binding(
            get: { settings.preferences[keyPath: keyPath] },
            set: { settings.preferences[keyPath: keyPath] = $0 }
        )
    }

    private func valueSlider(
        _ title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        step: Double,
        valueLabel: String
    ) -> some View {
        HStack {
            Text(title)
            Slider(value: value, in: range, step: step)
            Text(valueLabel)
                .font(.caption.monospacedDigit())
                .frame(width: 54, alignment: .trailing)
        }
    }
}

/// Interactive miniature desktop stage showing the user's live notch shape,
/// theme palette, motifs, material, accent, rim, corner radii, shadow, and
/// companion buddy in real time.
private struct NotchAppearancePreview: View {
    @ObservedObject var settings: SettingsStore
    let mode: AppearancePreviewMode

    private var prefs: Preferences { settings.preferences }
    private var resolvedTheme: Theme.Resolved { settings.effectiveTheme }
    private var themeStyle: Theme.Style { resolvedTheme.style }
    private var accent: Color { settings.effectiveAccentColor }
    private var secondaryAccent: Color { resolvedTheme.secondaryAccent }
    private var secondaryRimTint: Color? {
        themeStyle == .obsidian ? nil : secondaryAccent
    }
    private var isFloating: Bool { prefs.notchSilhouette == .floatingIsland }
    private var isGlass: Bool { prefs.panelStyle == .glass }
    private var isExpanded: Bool { mode != .peek }

    private var scaledWidth: CGFloat {
        if !isExpanded { return 188 }
        let normalized = (min(max(prefs.panelWidth, 440), 680) - 440) / 240
        return 220 + CGFloat(normalized) * 106
    }

    private var scaledHeight: CGFloat {
        isExpanded ? 104 : 24
    }

    private var scaledFlare: CGFloat {
        guard !isFloating else { return 0 }
        return CGFloat(min(max(prefs.flareRadius, 5), 20)) * 0.68
    }

    private var scaledBottomRadius: CGFloat {
        if isFloating && !isExpanded { return scaledHeight / 2 }
        let base = isExpanded ? CGFloat(min(max(prefs.bottomCornerRadius, 10), 38)) : Theme.peekBottomRadius
        return base * 0.68
    }

    var body: some View {
        let shape = NotchShape(
            flareRadius: scaledFlare,
            bottomRadius: scaledBottomRadius,
            isFloatingCapsule: isFloating
        )

        ZStack(alignment: .top) {
            // Miniature desktop wallpaper backdrop so translucency, Liquid
            // Glass, rim lighting, and shadows are immediately legible.
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(
                    LinearGradient(
                        stops: [
                            .init(color: Color(red: 0.12, green: 0.15, blue: 0.25), location: 0),
                            .init(color: Color(red: 0.09, green: 0.11, blue: 0.19), location: 0.52),
                            .init(color: Color(red: 0.14, green: 0.10, blue: 0.20), location: 1)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay {
                    RadialGradient(
                        colors: [accent.opacity(0.32), .clear],
                        center: UnitPoint(x: 0.24, y: 0.35),
                        startRadius: 8,
                        endRadius: 180
                    )
                }
                .overlay {
                    RadialGradient(
                        colors: [secondaryAccent.opacity(0.24), .clear],
                        center: UnitPoint(x: 0.80, y: 0.72),
                        startRadius: 6,
                        endRadius: 150
                    )
                }
                .overlay(alignment: .top) {
                    // Subtle miniature menu bar strip.
                    HStack {
                        HStack(spacing: 6) {
                            Circle().fill(Color.white.opacity(0.55)).frame(width: 5, height: 5)
                            RoundedRectangle(cornerRadius: 1.5).fill(Color.white.opacity(0.35)).frame(width: 24, height: 3.5)
                            RoundedRectangle(cornerRadius: 1.5).fill(Color.white.opacity(0.22)).frame(width: 18, height: 3.5)
                        }
                        Spacer()
                        HStack(spacing: 5) {
                            RoundedRectangle(cornerRadius: 1.5).fill(Color.white.opacity(0.26)).frame(width: 14, height: 3.5)
                            RoundedRectangle(cornerRadius: 1.5).fill(Color.white.opacity(0.45)).frame(width: 22, height: 3.5)
                        }
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 20)
                    .background(Color.black.opacity(0.18))
                }
                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.7)
                )

            // Live miniature notch body.
            ZStack(alignment: .top) {
                shape
                    .fill(Theme.panelFill(
                        style: prefs.panelStyle,
                        accent: accent,
                        opacity: prefs.panelOpacity,
                        theme: themeStyle,
                        isFloating: isFloating
                    ))
                    .overlay {
                        if isExpanded {
                            shape
                                .fill(Theme.panelGlow(
                                    accent: accent,
                                    secondary: secondaryRimTint,
                                    isLightSurface: resolvedTheme.isLightSurface
                                ))
                                .opacity(prefs.panelStyle == .black && themeStyle == .obsidian ? 0.65 : 1)
                        } else {
                            shape.fill(Theme.peekAmbientGlow(accent: accent, secondary: secondaryRimTint))
                        }
                    }
                    .overlay {
                        if isGlass {
                            shape.fill(Theme.panelSpecularSheen(
                                accent: accent,
                                secondary: secondaryRimTint,
                                isFloating: isFloating,
                                isLightSurface: resolvedTheme.isLightSurface
                            ))
                        }
                    }
                    .overlay {
                        if resolvedTheme.motif != .none {
                            NotchThemeDecorationOverlay(
                                motif: resolvedTheme.motif,
                                primary: accent,
                                secondary: secondaryAccent,
                                isExpanded: isExpanded,
                                isFloating: isFloating,
                                flareInset: scaledFlare,
                                cornerRadius: scaledBottomRadius,
                                isAnimated: false
                            )
                            .clipShape(shape)
                        }
                    }
                    .overlay(alignment: .top) {
                        if !isFloating && themeStyle != .obsidian {
                            NotchCameraCutoutFrame(
                                notchSize: CGSize(width: 72, height: 13),
                                theme: resolvedTheme
                            )
                        }
                    }
                    .overlay(
                        shape.stroke(
                            Theme.panelRim(
                                strength: prefs.rimStrength,
                                tint: accent,
                                secondaryTint: secondaryRimTint,
                                isFloating: isFloating,
                                isGlass: isGlass,
                                isLightSurface: resolvedTheme.isLightSurface
                            ),
                            lineWidth: themeStyle != .obsidian || isGlass || isFloating ? 1.15 : 0.9
                        )
                    )
                    .frame(width: scaledWidth + scaledFlare * 2, height: scaledHeight)
                    .shadow(
                        color: (resolvedTheme.isLightSurface ? resolvedTheme.primaryInk : Color.black).opacity(
                            (isExpanded ? 0.45 : (isFloating ? 0.38 : 0.15))
                                * min(max(prefs.shadowStrength, 0), 1)
                        ),
                        radius: isExpanded ? 16 : 9,
                        y: isExpanded ? 7 : 4
                    )

                Group {
                    switch mode {
                    case .expanded:
                        expandedMiniatureContent
                    case .peek:
                        peekMiniatureContent
                    case .buddy:
                        buddyMiniatureContent
                    }
                }
                .frame(width: scaledWidth, height: scaledHeight, alignment: .top)
            }
            .padding(.top, isFloating ? 6 : 0)
            .animation(Motion.panelExpand(prefs.motionSpeed), value: mode)
            .animation(Motion.content(prefs.motionSpeed), value: isFloating)
            .animation(Motion.hover, value: scaledWidth)
            .animation(Motion.ambient, value: themeStyle)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 132)
        .environment(\.notchTheme, resolvedTheme)
        .environment(\.colorScheme, resolvedTheme.colorScheme)
        .fontDesign(resolvedTheme.fontDesign)
    }

    private var expandedMiniatureContent: some View {
        let ink = resolvedTheme.primaryInk
        let miniCard = NotchCardShape(style: resolvedTheme.cardStyle)
        return VStack(spacing: 7) {
            HStack {
                Circle().fill(ink.opacity(0.28)).frame(width: 7, height: 7)
                Spacer()
                HStack(spacing: 4) {
                    Circle().fill(ink.opacity(0.26)).frame(width: 7, height: 7)
                    Circle().fill(ink.opacity(0.26)).frame(width: 7, height: 7)
                }
            }
            .padding(.top, 5)

            HStack(spacing: 3) {
                ZStack(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: max(resolvedTheme.cardStyle.tabTileRadius * 0.5, 2.5), style: .continuous)
                        .fill(
                            resolvedTheme.isLightSurface
                                ? Color.white.opacity(0.95)
                                : accent.opacity(0.24)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: max(resolvedTheme.cardStyle.tabTileRadius * 0.5, 2.5), style: .continuous)
                                .strokeBorder(accent.opacity(0.62), lineWidth: 0.7)
                        )
                    Capsule()
                        .fill(accent)
                        .frame(width: 10, height: 1.5)
                        .padding(.bottom, 1)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 13)

                ForEach(0..<4, id: \.self) { _ in
                    Circle()
                        .fill(ink.opacity(0.28))
                        .frame(width: 4.5, height: 4.5)
                        .frame(maxWidth: .infinity)
                        .frame(height: 13)
                }
            }
            .padding(2)
            .background(
                RoundedRectangle(cornerRadius: max(resolvedTheme.cardStyle.tabTrayRadius * 0.5, 3.5), style: .continuous)
                    .fill(
                        resolvedTheme.isLightSurface
                            ? Color.white.opacity(0.55)
                            : resolvedTheme.palette.tabTrayTint.color.opacity(0.55)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: max(resolvedTheme.cardStyle.tabTrayRadius * 0.5, 3.5), style: .continuous)
                            .strokeBorder(secondaryAccent.opacity(0.28), lineWidth: 0.65)
                    )
            )

            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [accent, secondaryAccent],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 24, height: 24)

                VStack(alignment: .leading, spacing: 3) {
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(ink.opacity(0.82))
                        .frame(width: 66, height: 4)
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(ink.opacity(0.38))
                        .frame(width: 46, height: 3)
                    Capsule()
                        .fill(accent.opacity(0.88))
                        .frame(width: 54, height: 2)
                }
                Spacer(minLength: 0)
                Circle()
                    .fill(accent)
                    .frame(width: 14, height: 14)
            }
            .padding(7)
            .background(miniCard.fill(resolvedTheme.cardElevatedColor))
            .overlay(
                miniCard.strokeBorder(
                    (resolvedTheme.isLightSurface ? Color.white : (secondaryRimTint ?? accent)).opacity(resolvedTheme.isLightSurface ? 0.92 : 0.45),
                    lineWidth: 0.8
                )
            )
        }
        .padding(.horizontal, 11)
    }

    private var buddyMiniatureContent: some View {
        HStack(spacing: 12) {
            BuddyMascot(
                energy: 0.94,
                isAnimated: true,
                isInteractive: true,
                skin: settings.effectiveBuddySkin
            )
            .frame(width: 66, height: 66)

            VStack(alignment: .leading, spacing: 4) {
                Text(settings.effectiveBuddySkin.displayName)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(resolvedTheme.primaryInk)
                Text(themeStyle.displayName)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(accent)
                HStack(spacing: 4) {
                    Capsule().fill(accent).frame(width: 34, height: 3.5)
                    Capsule().fill(secondaryAccent.opacity(0.85)).frame(width: 20, height: 3.5)
                    Capsule().fill(resolvedTheme.trackFill).frame(width: 16, height: 3.5)
                }
                .padding(.top, 2)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.top, 18)
        .frame(maxHeight: .infinity, alignment: .center)
    }

    private var peekMiniatureContent: some View {
        HStack {
            RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [accent.opacity(0.9), accent.opacity(0.35)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 13, height: 13)
            Spacer()
            HStack(spacing: 1.8) {
                ForEach([5.0, 9.0, 7.0, 4.0], id: \.self) { height in
                    Capsule().fill(accent).frame(width: 1.8, height: height)
                }
            }
        }
        .padding(.horizontal, 9)
        .frame(maxHeight: .infinity)
    }
}

// MARK: - Browser extension setup

private struct BrowserExtensionSetupRow: View {
    @ObservedObject var nowPlaying: NowPlayingService
    @State private var bridgeStatus: BrowserExtensionSetup.Status = BrowserExtensionSetup.status()
    @State private var feedback: String?
    @State private var isError = false

    private var connectedNames: [String] {
        nowPlaying.connectedExtensionBrowsers
            .map { MediaApp.matching(bundleIdentifier: $0)?.displayName ?? $0 }
            .sorted()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Companion Browser Extension")
                        .fontWeight(.medium)
                    statusCaption
                }
                Spacer()
                primaryAction
            }

            HStack(spacing: 8) {
                if let folder = BrowserExtensionSetup.extensionFolderURL() {
                    Button("Open Extension Folder") {
                        NSWorkspace.shared.activateFileViewerSelecting([folder])
                    }
                    .controlSize(.small)
                }

                if case .installed = bridgeStatus {
                    Button("Remove Bridge", role: .destructive) {
                        removeBridge()
                    }
                    .controlSize(.small)
                } else if case .staleBinary = bridgeStatus {
                    Button("Remove Bridge", role: .destructive) {
                        removeBridge()
                    }
                    .controlSize(.small)
                }
            }

            if let feedback {
                Text(feedback)
                    .font(.caption)
                    .foregroundStyle(isError ? .orange : .secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("""
                1. Click Enable Bridge. 2. Click Open Extension Folder, then load it in \
                Dia/Chrome (chrome://extensions › Developer Mode › Load unpacked) once. \
                After that, playback and controls work permanently across restarts.
                """)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 4)
        .onAppear { bridgeStatus = BrowserExtensionSetup.status() }
    }

    @ViewBuilder
    private var statusCaption: some View {
        if !connectedNames.isEmpty {
            HStack(spacing: 5) {
                Circle()
                    .fill(Color.green)
                    .frame(width: 7, height: 7)
                Text("Connected: \(connectedNames.joined(separator: ", "))")
                    .font(.caption)
                    .foregroundStyle(.green)
            }
        } else {
            switch bridgeStatus {
            case .notInstalled:
                Text("Not set up yet — works with Dia, Chrome, Arc, Brave, Edge & Firefox")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            case let .installed(count):
                Text("Native bridge ready for \(count) browser\(count == 1 ? "" : "s") · waiting for extension")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            case .staleBinary:
                Text("Bridge points to an older copy of Bondex Notch")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
    }

    @ViewBuilder
    private var primaryAction: some View {
        switch bridgeStatus {
        case .notInstalled:
            Button("Enable Bridge") { installBridge() }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
        case .staleBinary:
            Button("Update Bridge") { installBridge() }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
        case .installed:
            Button("Reinstall Bridge") { installBridge() }
                .controlSize(.small)
        }
    }

    private func installBridge() {
        do {
            let count = try BrowserExtensionSetup.install()
            bridgeStatus = BrowserExtensionSetup.status()
            isError = false
            feedback = "Bridge installed for \(count) browser\(count == 1 ? "" : "s"). Now load the extension folder in your browser once."
        } catch {
            isError = true
            feedback = "Could not install bridge: \(error.localizedDescription)"
        }
    }

    private func removeBridge() {
        do {
            try BrowserExtensionSetup.uninstall()
            bridgeStatus = BrowserExtensionSetup.status()
            isError = false
            feedback = "Removed Bondex browser bridge files."
        } catch {
            isError = true
            feedback = "Could not remove bridge: \(error.localizedDescription)"
        }
    }
}

// MARK: - Permissions

/// The blocked browser's fix, as a native button for the Settings window.
private struct BrowserFixButton: View {
    @ObservedObject var nowPlaying: NowPlayingService
    let browser: MediaApp

    @State private var isConfirming = false
    @State private var isWorking = false
    @State private var failure: String?

    var body: some View {
        VStack(alignment: .trailing, spacing: 4) {
            switch browser.mediaAccessFix {
            case .relaunch:
                Button(isWorking ? "Reopening \(browser.displayName)…" : "Reopen \(browser.displayName)") {
                    isConfirming = true
                }
                .disabled(isWorking)
                .confirmationDialog(
                    "Reopen \(browser.displayName)?",
                    isPresented: $isConfirming
                ) {
                    Button("Reopen") { reopen() }
                    Button("Cancel", role: .cancel) {}
                } message: {
                    Text("\(browser.displayName) will quit and open again so it can share what’s playing. It normally brings your tabs back.")
                }
            case .browserSetting:
                Button("Open \(browser.displayName)") { BrowserMediaSetup.bringToFront(browser) }
            case nil:
                EmptyView()
            }
            if let failure {
                Text(failure)
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
    }

    private func reopen() {
        isWorking = true
        failure = nil
        Task {
            let outcome = await nowPlaying.fixBlockedBrowser()
            isWorking = false
            switch outcome {
            case .done: break
            case .didNotQuit: failure = "\(browser.displayName) didn’t quit — it may be asking about open tabs."
            case .couldNotOpen: failure = "Couldn’t reopen \(browser.displayName)."
            }
        }
    }
}

private struct PermissionsSettings: View {
    @ObservedObject var environment: AppEnvironment
    @ObservedObject private var nowPlaying: NowPlayingService
    @ObservedObject private var meetings: UpcomingMeetingService
    @ObservedObject private var clipboard: ClipboardHistoryService
    @ObservedObject private var files: FileActivityService
    @ObservedObject private var notifications: NotificationService
    @ObservedObject private var cameraMirror: CameraMirrorService

    init(environment: AppEnvironment) {
        self.environment = environment
        self.nowPlaying = environment.nowPlaying
        self.meetings = environment.meetings
        self.clipboard = environment.clipboard
        self.files = environment.files
        self.notifications = environment.notifications
        self.cameraMirror = environment.cameraMirror
    }

    private var clipboardSubtitle: String {
        switch clipboard.access {
        case .allowed:
            return "Lets Bondex keep your in-memory clipboard history while you copy text and images."
        case .notYetAsked:
            return "Ask macOS once, then set Bondex Notch to Allow under Paste from Other Apps."
        case .asksEveryTime:
            return "Currently set to Ask every time. Switch to Allow in System Settings for uninterrupted history."
        case .denied:
            return "Clipboard history is turned off in System Settings › Privacy & Security › Paste from Other Apps."
        }
    }

    var body: some View {
        Form {
            Section {
                permissionRow(
                    title: "Automation",
                    detail: "Lets Bondex read and control Music, Spotify and your browser.",
                    usedBy: ["Music", "Browser Media"],
                    isGranted: !nowPlaying.automationDenied,
                    settingsPane: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation"
                )

                if let browser = nowPlaying.blockedBrowser {
                    // Not a TCC permission, so there is no pane to open — it is a
                    // switch inside the browser itself.
                    HStack(alignment: .top) {
                        Image(systemName: "exclamationmark.circle.fill")
                            .foregroundStyle(.orange)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("JavaScript from Apple Events").fontWeight(.medium)
                            Text(browser.javaScriptHint)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer()
                        BrowserFixButton(nowPlaying: nowPlaying, browser: browser)
                    }
                    .padding(.vertical, 3)
                }

                permissionRow(
                    title: "Paste from Other Apps",
                    detail: clipboardSubtitle,
                    usedBy: ["Clipboard History"],
                    isGranted: clipboard.access == .allowed,
                    settingsPane: "x-apple.systempreferences:com.apple.preference.security?Privacy",
                    action: clipboard.access == .notYetAsked ? { clipboard.requestAccess() } : nil
                )

                permissionRow(
                    title: "Files and Folders",
                    detail: "Lets Bondex watch your chosen transfers folder.",
                    usedBy: ["File Activity"],
                    isGranted: !files.accessDenied,
                    settingsPane: "x-apple.systempreferences:com.apple.preference.security?Privacy_FilesAndFolders"
                )

                permissionRow(
                    title: "Notifications",
                    detail: "Lets Bondex post its own alerts to Notification Center.",
                    usedBy: ["Agent Alerts", "Focus Timer"],
                    isGranted: notifications.authorizationStatus == .authorized,
                    settingsPane: "x-apple.systempreferences:com.apple.preference.notifications",
                    action: { notifications.requestAuthorization() }
                )

                permissionRow(
                    title: "Calendar",
                    detail: "Lets Bondex show your next meeting and its join link.",
                    usedBy: ["Upcoming Meetings", "Smart Profiles"],
                    isGranted: meetings.authorizationStatus == .fullAccess,
                    settingsPane: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars",
                    action: { meetings.requestAuthorization() }
                )

                permissionRow(
                    title: "Camera",
                    detail: "Used strictly on demand for the local pre-meeting Camera Mirror. Nothing is ever recorded.",
                    usedBy: ["Camera Mirror"],
                    isGranted: cameraMirror.permission == .authorized,
                    settingsPane: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera",
                    action: cameraMirror.permission == .notDetermined ? { cameraMirror.requestAccess() } : nil
                )
            } footer: {
                Text("""
                Every permission is optional and local-only. macOS provides no public way \
                to read other apps' notifications or system-wide Now Playing data, so the \
                Activity feed reports what Bondex observes directly, and media is read \
                from the players and browser tabs themselves.
                """)
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .modernSettingsForm()
        .onAppear {
            clipboard.refreshAccess()
            cameraMirror.refreshAuthorization()
        }
    }

    private func permissionRow(
        title: String,
        detail: String,
        usedBy: [String],
        isGranted: Bool,
        settingsPane: String,
        action: (() -> Void)? = nil
    ) -> some View {
        HStack(alignment: .top) {
            Image(systemName: isGranted ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .foregroundStyle(isGranted ? .green : .orange)

            VStack(alignment: .leading, spacing: 4) {
                Text(title).fontWeight(.medium)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 5) {
                    ForEach(usedBy, id: \.self) { feature in
                        Text(feature)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.white.opacity(0.07), in: Capsule(style: .continuous))
                    }
                }
            }

            Spacer()

            if let action, !isGranted {
                Button("Request") { action() }
            } else {
                Button("Open") {
                    if let url = URL(string: settingsPane) {
                        NSWorkspace.shared.open(url)
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }
}
