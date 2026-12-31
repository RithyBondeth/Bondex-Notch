import AppKit
import SwiftUI

/// The status item — the only chrome an LSUIElement app gets, so it carries
/// Settings, the panel toggle and Quit.
@MainActor
final class MenuBarController: NSObject, NSMenuDelegate {

    private var statusItem: NSStatusItem?
    private let environment: AppEnvironment
    private let onOpenSettings: () -> Void
    private let onShowWelcome: () -> Void

    init(
        environment: AppEnvironment,
        onOpenSettings: @escaping () -> Void,
        onShowWelcome: @escaping () -> Void
    ) {
        self.environment = environment
        self.onOpenSettings = onOpenSettings
        self.onShowWelcome = onShowWelcome
        super.init()
    }

    func install() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.image = BondexLogoMark.menuBarImage()
        item.button?.toolTip = "Bondex Notch"
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item
    }

    /// Rebuilt as it opens, from the state at that moment.
    ///
    /// It used to be rebuilt from Combine sinks on `$snapshot` and
    /// `$preferences`, which fire *before* the new value is stored — so the
    /// focus item always described the previous phase ("Start" while a timer
    /// ran, "Pause" once it was paused) and toggled widgets lagged a change.
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        populate(menu)
    }

    private func populate(_ menu: NSMenu) {
        let toggle = NSMenuItem(
            title: environment.notch.state.isExpanded ? "Hide Notch Panel" : "Show Notch Panel",
            action: #selector(togglePanel),
            keyEquivalent: ""
        )
        toggle.target = self
        menu.addItem(toggle)

        let palette = NSMenuItem(
            title: "Command Palette…",
            action: #selector(openCommandPalette),
            keyEquivalent: ""
        )
        palette.target = self
        menu.addItem(palette)

        if environment.settings.isTabEnabled(.capture) {
            let capture = NSMenuItem(
                title: "Quick Capture…",
                action: #selector(openQuickCapture),
                keyEquivalent: ""
            )
            capture.target = self
            menu.addItem(capture)
        }

        if environment.settings.preferences.focusTimerEnabled {
            let focus = NSMenuItem(
                title: focusMenuTitle,
                action: #selector(toggleFocusTimer),
                keyEquivalent: ""
            )
            focus.target = self
            menu.addItem(focus)

            if environment.focusTimer.snapshot.isActive {
                let cancelFocus = NSMenuItem(
                    title: "Cancel Focus Timer",
                    action: #selector(cancelFocusTimer),
                    keyEquivalent: ""
                )
                cancelFocus.target = self
                menu.addItem(cancelFocus)
            }
        }

        let mirrorItem = NSMenuItem(
            title: environment.cameraMirror.isPresented ? "Close Camera Mirror" : "Camera Mirror…",
            action: #selector(toggleCameraMirror),
            keyEquivalent: ""
        )
        mirrorItem.target = self
        menu.addItem(mirrorItem)

        let micMuteItem = NSMenuItem(
            title: environment.audioRouting.isMicMuted ? "Unmute Microphone" : "Mute Microphone",
            action: #selector(toggleMicMute),
            keyEquivalent: ""
        )
        micMuteItem.target = self
        micMuteItem.state = environment.audioRouting.isMicMuted ? .on : .off
        menu.addItem(micMuteItem)

        let keepAwakeItem = NSMenuItem(
            title: environment.keepAwake.isActive
                ? "Keep Awake (\(environment.keepAwake.statusLabel()))"
                : "Keep Awake",
            action: #selector(toggleKeepAwake),
            keyEquivalent: ""
        )
        keepAwakeItem.target = self
        keepAwakeItem.state = environment.keepAwake.isActive ? .on : .off
        let keepAwakeMenu = NSMenu()
        if environment.keepAwake.isActive {
            let turnOff = NSMenuItem(
                title: "Turn Off",
                action: #selector(disableKeepAwake),
                keyEquivalent: ""
            )
            turnOff.target = self
            keepAwakeMenu.addItem(turnOff)
            keepAwakeMenu.addItem(.separator())
        }
        for preset in KeepAwakeDuration.allCases {
            let item = NSMenuItem(
                title: preset.title,
                action: #selector(enableKeepAwakePreset(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.representedObject = preset.seconds
            keepAwakeMenu.addItem(item)
        }
        keepAwakeItem.submenu = keepAwakeMenu
        menu.addItem(keepAwakeItem)

        let activeStyle = environment.settings.effectiveThemeStyle
        let themeItem = NSMenuItem(
            title: "Theme Style (\(activeStyle.displayName))",
            action: nil,
            keyEquivalent: ""
        )
        themeItem.image = NSImage(systemSymbolName: "paintbrush.pointed.fill", accessibilityDescription: nil)
        let themeMenu = NSMenu()
        for (catIndex, category) in Theme.StyleCategory.allCases.enumerated() {
            if catIndex > 0 { themeMenu.addItem(.separator()) }
            let header = NSMenuItem.sectionHeader(title: category.displayName)
            themeMenu.addItem(header)
            for style in Theme.Style.allCases where style.category == category {
                let item = NSMenuItem(
                    title: style.displayName,
                    action: #selector(selectThemeStyle(_:)),
                    keyEquivalent: ""
                )
                item.target = self
                item.representedObject = style.rawValue
                item.state = style == activeStyle ? .on : .off
                item.image = NSImage(systemSymbolName: style.systemImage, accessibilityDescription: nil)
                themeMenu.addItem(item)
            }
        }
        themeItem.submenu = themeMenu
        menu.addItem(themeItem)

        menu.addItem(.separator())

        // An update a scheduled check found waits here instead of popping up
        // over whatever the person is doing.
        if let version = environment.updates.waitingVersion {
            let install = NSMenuItem(
                title: "Update to \(version)…",
                action: #selector(checkForUpdates),
                keyEquivalent: ""
            )
            install.target = self
            install.image = NSImage(systemSymbolName: "arrow.down.circle.fill", accessibilityDescription: nil)
            menu.addItem(install)
        } else if environment.updates.isConfigured {
            let check = NSMenuItem(
                title: "Check for Updates…",
                action: environment.updates.canCheck ? #selector(checkForUpdates) : nil,
                keyEquivalent: ""
            )
            check.target = self
            menu.addItem(check)
        }

        let feedback = NSMenuItem(
            title: "Send Feedback…",
            action: #selector(sendFeedback),
            keyEquivalent: ""
        )
        feedback.target = self
        menu.addItem(feedback)

        let reportIssue = NSMenuItem(
            title: "Report Issue on GitHub…",
            action: #selector(reportGitHubIssue),
            keyEquivalent: ""
        )
        reportIssue.target = self
        menu.addItem(reportIssue)

        let copyDiagnostics = NSMenuItem(
            title: "Copy Diagnostics",
            action: #selector(copyDiagnostics),
            keyEquivalent: ""
        )
        copyDiagnostics.target = self
        menu.addItem(copyDiagnostics)

        let welcome = NSMenuItem(
            title: "Welcome Tour…",
            action: #selector(showWelcome),
            keyEquivalent: ""
        )
        welcome.target = self
        menu.addItem(welcome)

        let settings = NSMenuItem(
            title: "Settings…",
            action: #selector(openSettings),
            keyEquivalent: ","
        )
        settings.target = self
        menu.addItem(settings)

        menu.addItem(.separator())

        let quit = NSMenuItem(
            title: "Quit Bondex Notch",
            action: #selector(quit),
            keyEquivalent: "q"
        )
        quit.target = self
        menu.addItem(quit)
    }

    @objc private func checkForUpdates() {
        environment.updates.checkNow()
    }

    private static let issuesURL = URL(
        string: "https://github.com/RithyBondeth/Bondex-Notch/issues/new"
    )!

    private var currentDiagnostics: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        let osVersion = ProcessInfo.processInfo.operatingSystemVersionString
        let hasNotch = NSScreen.screens.contains { $0.safeAreaInsets.top > 0 }
        let displays = NSScreen.screens.count
        #if arch(arm64)
        let arch = "arm64"
        #elseif arch(x86_64)
        let arch = "x86_64"
        #else
        let arch = "unknown"
        #endif
        let updater = environment.updates.isConfigured
            ? (environment.updates.startError ?? "Configured")
            : "Development build"
        return Self.diagnosticSummary(
            version: version,
            build: build,
            osVersion: osVersion,
            architecture: arch,
            displayCount: displays,
            hasHardwareNotch: hasNotch,
            enabledTabs: environment.availableTabs,
            updateStatus: updater
        )
    }

    /// Privacy-safe support summary with no personal data, paths, or URLs.
    nonisolated static func diagnosticSummary(
        version: String,
        build: String,
        osVersion: String,
        architecture: String,
        displayCount: Int,
        hasHardwareNotch: Bool,
        enabledTabs: [NotchTab],
        updateStatus: String
    ) -> String {
        let tabs = enabledTabs.map(\.title).joined(separator: ", ")
        return """
        App Version: \(version) (\(build))
        Architecture: \(architecture)
        macOS: \(osVersion)
        Displays: \(displayCount) (Hardware Notch: \(hasHardwareNotch ? "Yes" : "No"))
        Enabled Tabs: \(tabs.isEmpty ? "None" : tabs)
        Updates: \(updateStatus)
        """
    }

    @objc private func sendFeedback() {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        let subject = "Bondex Notch Feedback (v\(version))"
            .addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        let body = """
        [Describe your feedback, feature request, or issue here]

        ---
        \(currentDiagnostics)
        """.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""

        if let url = URL(string: "mailto:support@bondeth.site?subject=\(subject)&body=\(body)") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func reportGitHubIssue() {
        NSWorkspace.shared.open(Self.issuesURL)
    }

    @objc private func copyDiagnostics() {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(currentDiagnostics, forType: .string)
        environment.accessibilityAnnouncements.announce("Diagnostics copied to clipboard")
    }

    @objc private func togglePanel() {
        environment.commandPalette.dismiss()
        environment.notch.toggle()
    }

    @objc private func openSettings() {
        onOpenSettings()
    }

    @objc private func showWelcome() {
        onShowWelcome()
    }

    @objc private func openCommandPalette() {
        environment.presentCommandPalette()
    }

    @objc private func openQuickCapture() {
        environment.quickCapture.begin()
        environment.notch.tab = .capture
        environment.notch.setPinned(true)
        environment.notch.expand()
        environment.requestKeyboardFocus?()
    }

    private var focusMenuTitle: String {
        let snapshot = environment.focusTimer.snapshot
        if snapshot.isRunning { return "Pause Focus Timer" }
        if snapshot.isActive { return "Resume Focus Timer" }
        return "Start \(environment.settings.preferences.defaultFocusMinutes)-Minute Focus"
    }

    @objc private func toggleFocusTimer() {
        let timer = environment.focusTimer
        if timer.snapshot.isRunning {
            timer.pause()
        } else if timer.snapshot.isActive {
            timer.resume()
        } else {
            timer.start(minutes: environment.settings.preferences.defaultFocusMinutes)
        }
    }

    @objc private func cancelFocusTimer() {
        environment.focusTimer.cancel()
    }

    @objc private func toggleCameraMirror() {
        environment.commandPalette.dismiss()
        if environment.cameraMirror.isPresented {
            environment.cameraMirror.dismiss()
        } else {
            environment.cameraMirror.present()
            environment.notch.setPinned(true)
            environment.notch.expand()
        }
    }

    @objc private func toggleMicMute() {
        _ = environment.toggleMicMute()
    }

    @objc private func toggleKeepAwake() {
        _ = environment.toggleKeepAwake()
    }

    @objc private func disableKeepAwake() {
        environment.keepAwake.disable()
    }

    @objc private func enableKeepAwakePreset(_ sender: NSMenuItem) {
        let duration = sender.representedObject as? TimeInterval
        _ = environment.keepAwake.enable(duration: duration)
    }

    @objc private func selectThemeStyle(_ sender: NSMenuItem) {
        guard let rawValue = sender.representedObject as? String,
              let style = Theme.Style(rawValue: rawValue) else { return }
        Haptics.alignment()
        environment.settings.applyThemeStyle(style)
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
