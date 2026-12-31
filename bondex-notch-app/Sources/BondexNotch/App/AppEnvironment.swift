import AppKit
import Combine
import SwiftUI

/// Composition root. Owns every service and keeps them in step with settings.
@MainActor
final class AppEnvironment: ObservableObject {

    let settings: SettingsStore
    let events: EventCenter
    let nowPlaying: NowPlayingService
    let metrics: SystemMetricsService
    let systemHUD: SystemHUDService
    let audioRouting: AudioRoutingService
    let cameraMirror: CameraMirrorService
    let bluetooth: BluetoothService
    let focusMode: FocusModeService
    let deviceBatteries: DeviceBatteryService
    let privacyActivity: PrivacyActivityService
    let focusTimer: FocusTimerService
    let keepAwake: KeepAwakeService
    let buddy: WellnessBuddyService
    let meetings: UpcomingMeetingService
    let smartProfiles: SmartProfileService
    let globalHotKey: GlobalHotKeyService
    let accessibilityAnnouncements: AccessibilityAnnouncementService
    let quickCapture: QuickCaptureService
    let captureIntelligence: CaptureIntelligenceService
    let commandPalette: CommandPaletteService
    let customActions: CustomActionService
    let files: FileActivityService
    let clipboard: ClipboardHistoryService
    let shelf: ShelfService
    let agents: AgentActivityService
    let agentUsage: AgentUsageService
    let liveActivities: LiveActivityService
    let notifications: NotificationService
    let updates: UpdateService
    let notch: NotchViewModel

    /// Installed by the window controller so a global shortcut can make the
    /// nonactivating panel keyboard-operable without activating the whole app.
    var requestKeyboardFocus: (() -> Void)?
    var requestSettingsPage: ((SettingsPage) -> Void)?

    private var cancellables = Set<AnyCancellable>()

    /// `defaults` is injectable so the offscreen preview tool can run against a
    /// throwaway domain instead of the user's real preferences.
    init(screen: NSScreen, defaults: UserDefaults = .standard) {
        let settings = SettingsStore(defaults: defaults)
        let events = EventCenter()

        self.settings = settings
        self.events = events
        self.nowPlaying = NowPlayingService(events: events)
        self.metrics = SystemMetricsService(events: events)
        self.systemHUD = SystemHUDService()
        self.audioRouting = AudioRoutingService()
        self.cameraMirror = CameraMirrorService()
        self.bluetooth = BluetoothService()
        self.focusMode = FocusModeService()
        self.deviceBatteries = DeviceBatteryService()
        self.privacyActivity = PrivacyActivityService()
        self.focusTimer = FocusTimerService(defaults: defaults, events: events)
        self.keepAwake = KeepAwakeService(events: events)
        self.buddy = WellnessBuddyService(defaults: defaults)
        self.meetings = UpcomingMeetingService()
        self.smartProfiles = SmartProfileService(settings: settings)
        self.globalHotKey = GlobalHotKeyService()
        self.accessibilityAnnouncements = AccessibilityAnnouncementService()
        self.quickCapture = QuickCaptureService(defaults: defaults)
        self.captureIntelligence = CaptureIntelligenceService()
        self.commandPalette = CommandPaletteService()
        self.customActions = CustomActionService()
        self.files = FileActivityService(events: events)
        self.clipboard = ClipboardHistoryService()
        self.shelf = ShelfService(events: events, defaults: defaults)
        self.agents = AgentActivityService(events: events)
        self.agentUsage = AgentUsageService(
            persistedAntigravityPlan: settings.preferences.antigravityDetectedPlan
        )
        self.liveActivities = LiveActivityService(events: events)
        self.notifications = NotificationService(events: events)
        self.updates = UpdateService()
        self.notch = NotchViewModel(settings: settings, events: events, screen: screen)

        wire()
        notch.tabOrder = availableTabs
    }

    private func wire() {
        globalHotKey.onPress = { [weak self] in
            guard let self else { return }
            let isOpening = !self.notch.state.isExpanded
            if !isOpening { self.commandPalette.dismiss() }
            self.notch.toggle()
            if isOpening { self.requestKeyboardFocus?() }
        }

        globalHotKey.onQuickCapture = { [weak self] in
            guard let self else { return }
            self.commandPalette.dismiss()
            self.quickCapture.begin()
            self.notch.tab = .capture
            self.notch.setPinned(true)
            self.notch.expand()
            self.requestKeyboardFocus?()
        }

        globalHotKey.onCommandPalette = { [weak self] in
            self?.presentCommandPalette()
        }

        systemHUD.onPresentation = { [weak self] presentation in
            self?.notch.show(systemHUD: presentation)
        }

        audioRouting.onMicMuteChanged = { [weak self] muted, deviceName in
            self?.systemHUD.present(.init(
                kind: .microphone,
                isMuted: muted,
                isActive: !muted,
                detail: deviceName ?? "Microphone"
            ))
        }

        bluetooth.onConnectionChange = { [weak self] device, connected in
            guard let self else { return }
            let battery = self.deviceBatteries.devices.first {
                $0.name.localizedCaseInsensitiveContains(device.name)
                    || device.name.localizedCaseInsensitiveContains($0.name)
            }
            let status = connected
                ? (battery.map { "Connected · \($0.percentage)%" } ?? "Connected")
                : "Disconnected"
            self.systemHUD.present(.init(
                kind: .bluetooth,
                level: battery?.clampedLevel ?? 0,
                isActive: connected,
                detail: "\(device.name)\n\(status)",
                symbolName: device.systemImage
            ))
            if self.settings.isTabEnabled(.system) {
                self.deviceBatteries.refresh()
            }
        }

        focusMode.onStateChange = { [weak self] active, modeName in
            self?.systemHUD.present(.init(
                kind: .focusMode,
                isActive: active,
                detail: active ? (modeName ?? "Do Not Disturb") : "Do Not Disturb"
            ))
        }

        privacyActivity.$state
            .removeDuplicates()
            .sink { [weak self] state in
                guard let self else { return }
                let previous = self.notch.privacyActivity
                self.notch.privacyActivity = state
                guard previous != state else { return }
                self.accessibilityAnnouncements.announce(state.accessibilityValue)
            }
            .store(in: &cancellables)

        // The peek state exists to report live media, so it follows playback.
        // The peek reports whatever is live: playback, or an agent working.
        nowPlaying.$nowPlaying
            .map { $0?.isPlaying ?? false }
            .removeDuplicates()
            .sink { [weak self] isPlaying in
                self?.isPlaying = isPlaying
                self?.refreshLiveActivity()
            }
            .store(in: &cancellables)

        // Only agents a hook reports working reach the peek, collapsed to one
        // orb per agent kind; all concurrent sessions and open agents appear in
        // the expanded overlay.
        agents.$active
            .map { active -> [Int] in
                let compact = AgentActivityService.compactPeekActivities(from: active)
                return [compact.count, compact.filter(\.needsAttention).count]
            }
            .removeDuplicates()
            .sink { [weak self] counts in
                self?.isAgentWorking = counts[0] > 0
                self?.notch.workingAgentCount = counts[0]
                self?.notch.attentionAgentCount = counts[1]
                self?.refreshLiveActivity()
            }
            .store(in: &cancellables)

        agents.onNeedsAttention = { [weak self] activity in
            self?.agentNeedsAttention(activity)
        }
        agents.onFinished = { [weak self] kind, elapsed in
            self?.agentFinished(kind, after: elapsed)
        }
        agentUsage.onDetectedAntigravityPlan = { [weak self] detected in
            guard let self,
                  self.settings.preferences.antigravityDetectedPlan != detected else { return }
            self.settings.preferences.antigravityDetectedPlan = detected
        }

        // A turn that just ended has just written its usage, so the Agents tab
        // catches up now rather than at the next minute's scan. Keyed by
        // activity ID so finishing one concurrent session still refreshes usage.
        agents.$active
            .map { Set($0.filter(\.isHookReported).map(\.id)) }
            .removeDuplicates()
            .scan((Set<String>(), Set<String>())) { ($0.1, $1) }
            .filter { previous, current in !previous.subtracting(current).isEmpty }
            .sink { [weak self] _ in self?.agentUsage.refresh() }
            .store(in: &cancellables)

        notifications.onOpenTarget = { [weak self] target in
            self?.handleNotificationTarget(target)
        }

        liveActivities.$active
            .map(\.count)
            .removeDuplicates()
            .sink { [weak self] count in
                self?.notch.customLiveActivityCount = count
            }
            .store(in: &cancellables)

        focusTimer.$snapshot
            .map(\.isActive)
            .removeDuplicates()
            .sink { [weak self] isActive in
                self?.notch.hasFocusTimer = isActive
            }
            .store(in: &cancellables)

        buddy.$needsBreak
            .removeDuplicates()
            .sink { [weak self] needsBreak in
                self?.notch.buddyNeedsBreak = needsBreak
            }
            .store(in: &cancellables)

        meetings.$meeting
            .map { $0?.startsSoon() ?? false }
            .removeDuplicates()
            .sink { [weak self] startsSoon in
                self?.notch.hasUpcomingMeeting = startsSoon
            }
            .store(in: &cancellables)

        meetings.$meeting
            .sink { [weak self] meeting in self?.smartProfiles.updateMeeting(meeting) }
            .store(in: &cancellables)

        events.$latest
            .compactMap { $0 }
            .sink { [weak self] event in
                self?.accessibilityAnnouncements.announce(event: event)
            }
            .store(in: &cancellables)

        NotificationCenter.default
            .publisher(for: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification)
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)

        metrics.$snapshot
            .sink { [weak self] snapshot in
                self?.systemHUD.updateBattery(snapshot)
                self?.smartProfiles.updatePower(snapshot)
            }
            .store(in: &cancellables)

        // Both of these consult the store again (`isTabEnabled`, `availableTabs`,
        // the smart-profile context checks), so they subscribe to the
        // after-the-fact publishers. `$preferences` / `$activeProfile` fire from
        // `willSet`, which applied every widget toggle one change late.
        settings.activeProfileDidChange
            .sink { [weak self] _ in
                guard let self else { return }
                self.applyWidgetActivation(self.settings.preferences)
                self.repairSelectedTab()
            }
            .store(in: &cancellables)

        // Services are started and stopped as widgets are toggled, so a
        // disabled widget costs nothing at runtime.
        settings.preferencesDidChange
            .sink { [weak self] preferences in
                self?.applyWidgetActivation(preferences)
                self?.repairSelectedTab()
            }
            .store(in: &cancellables)

        // CPU/memory/network and accessory battery polling only run while the
        // expanded panel is actually showing them. Use the emitted values from
        // `CombineLatest` directly because `$state`/`$tab` publish in `willSet`.
        Publishers.CombineLatest3(
            notch.$state.map(\.isExpanded).removeDuplicates(),
            notch.$tab.removeDuplicates(),
            cameraMirror.$isPresented.removeDuplicates()
        )
        .sink { [weak self] isExpanded, tab, mirrorPresented in
            guard let self else { return }
            if !isExpanded {
                if mirrorPresented {
                    self.cameraMirror.dismiss()
                }
                if self.commandPalette.isPresented {
                    self.commandPalette.dismiss()
                }
            }
            self.syncPanelScopedServices(
                self.settings.preferences,
                isExpanded: isExpanded,
                tab: tab,
                cameraMirrorPresented: isExpanded && mirrorPresented
            )
        }
        .store(in: &cancellables)

        observeDisplayPowerAndLock()
    }

    private func observeDisplayPowerAndLock() {
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.publisher(for: NSWorkspace.screensDidSleepNotification)
            .sink { [weak self] _ in onMainActor { self?.setDisplayAsleep(true) } }
            .store(in: &cancellables)
        workspace.publisher(for: NSWorkspace.willSleepNotification)
            .sink { [weak self] _ in onMainActor { self?.setDisplayAsleep(true) } }
            .store(in: &cancellables)
        workspace.publisher(for: NSWorkspace.screensDidWakeNotification)
            .sink { [weak self] _ in onMainActor { self?.setDisplayAsleep(false) } }
            .store(in: &cancellables)
        workspace.publisher(for: NSWorkspace.didWakeNotification)
            .sink { [weak self] _ in onMainActor { self?.setDisplayAsleep(false) } }
            .store(in: &cancellables)

        let distributed = DistributedNotificationCenter.default()
        distributed.publisher(for: Notification.Name("com.apple.screenIsLocked"))
            .sink { [weak self] _ in onMainActor { self?.setScreenLocked(true) } }
            .store(in: &cancellables)
        distributed.publisher(for: Notification.Name("com.apple.screenIsUnlocked"))
            .sink { [weak self] _ in onMainActor { self?.setScreenLocked(false) } }
            .store(in: &cancellables)
    }

    /// Keeps the panel's idea of the tab strip current. A tab that was just
    /// switched off — directly, or by a profile that does not include it — must
    /// not stay on screen with no chip selected.
    private func repairSelectedTab() {
        let tabs = availableTabs
        notch.tabOrder = tabs
        guard !tabs.contains(notch.tab) else { return }
        notch.tab = tabs.first ?? .home
    }

    func start() {
        notifications.start()
        smartProfiles.start()
        // Inert unless this is a release build that carries a feed and a key;
        // even then it checks nothing until the person has agreed to it.
        updates.start()
        // If the user previously installed the browser extension bridge and
        // later moved or updated Bondex Notch.app, keep the wrapper pointing at
        // this copy automatically so the extension never silently breaks.
        if case .staleBinary = BrowserExtensionSetup.status() {
            _ = try? BrowserExtensionSetup.install()
        }
        applyWidgetActivation(settings.preferences)
    }

    func stop() {
        stopProductServices()
    }

    private func stopProductServices() {
        registeredShortcuts = nil
        nowPlaying.stop()
        metrics.stop()
        metrics.stopPowerMonitoring()
        files.stop()
        clipboard.stop()
        agents.stop()
        // Suspended, not stopped: stopping deletes the usage cache, which is
        // what the next launch reads instead of a month of logs.
        agentUsage.suspend()
        liveActivities.stop()
        systemHUD.stop()
        audioRouting.stop()
        cameraMirror.dismiss()
        bluetooth.stop()
        focusMode.stop()
        deviceBatteries.stop()
        privacyActivity.stop()
        meetings.stop()
        buddy.stop()
        smartProfiles.stop()
        globalHotKey.stop()
        // Suspended, not cancelled: the timer persists its end date so a session
        // survives quitting and relaunching, and cancelling it here, on the way
        // out, erased exactly what the restore path reads back.
        focusTimer.suspend()
        keepAwake.disable(silent: true)
    }

    @discardableResult
    func performAppIntentCommand(
        _ action: AppIntentCommand.Action,
        value: String? = nil,
        minutes: Int? = nil
    ) -> Bool {
        switch action {
        case .automaticProfiles:
            smartProfiles.useAutomaticMode()
            return true

        case .activateProfile:
            guard let value, let profileID = UUID(uuidString: value),
                  settings.preferences.notchProfiles.contains(where: {
                      $0.id == profileID
                  }) else { return false }
            smartProfiles.activate(profileID)
            return true

        case .createCapture:
            guard settings.preferences.quickCaptureEnabled,
                  let value, quickCapture.capture(value) else { return false }
            showFromAppIntent(.capture)
            accessibilityAnnouncements.announce("Quick Capture saved")
            return true

        case .showWidget:
            guard let value, let tab = NotchTab(rawValue: value),
                  availableTabs.contains(tab) else { return false }
            showFromAppIntent(tab)
            return true

        case .startFocus:
            guard settings.preferences.focusTimerEnabled else { return false }
            focusTimer.start(minutes: minutes ?? 25)
            showFromAppIntent(.home)
            return true

        case .logWater:
            guard settings.isTabEnabled(.buddy) else { return false }
            buddy.logWater()
            accessibilityAnnouncements.announce("Logged a glass of water")
            return true

        case .toggleKeepAwake:
            _ = toggleKeepAwake()
            return true
        }
    }

    @discardableResult
    func toggleKeepAwake(duration: TimeInterval? = nil) -> Bool {
        let active = keepAwake.toggle(duration: duration)
        accessibilityAnnouncements.announce(active ? "Keep Awake enabled" : "Keep Awake disabled")
        systemHUD.present(.init(
            kind: .keepAwake,
            isActive: active,
            detail: active ? keepAwake.statusLabel() : "Off"
        ))
        return active
    }

    @discardableResult
    func toggleMicMute() -> Bool {
        let muted = audioRouting.toggleInputMute()
        accessibilityAnnouncements.announce(muted ? "Microphone muted" : "Microphone unmuted")
        return muted
    }

    private func showFromAppIntent(_ tab: NotchTab) {
        commandPalette.dismiss()
        notch.tab = tab
        notch.setPinned(true)
        notch.expand()
    }

    /// Brings the terminal, IDE, or desktop app running `activity` to the front
    /// and collapses the notch so it stays out of the way.
    @discardableResult
    func focusAgent(_ activity: AgentActivity) -> Bool {
        let focused = agents.focus(activity)
        if focused {
            commandPalette.dismiss()
            notch.collapse()
        }
        return focused
    }

    private var isPlaying = false
    private var isAgentWorking = false

    /// How long a wait goes unanswered before a macOS notification follows it.
    ///
    /// The notch turns amber at once. A system notification on every permission
    /// prompt, though, would ping someone who is watching the terminal and about
    /// to click Allow — so it only follows a wait that nobody has answered, which
    /// is the case where you are away or looking at another screen.
    static let attentionNotificationDelay: TimeInterval = 20

    /// Runs at least this long notify when they finish; shorter ones you were
    /// almost certainly still watching.
    static let finishedNotificationThreshold: TimeInterval = 120

    func handleNotificationTarget(_ target: NotificationTarget) {
        let destination: NotchTab
        switch target {
        case let .openTab(tab):
            destination = availableTabs.contains(tab) ? tab : (availableTabs.first ?? .home)
        case .agentAttention:
            destination = .home
        case .agentFinished:
            agentUsage.refresh()
            destination = availableTabs.contains(.agents) ? .agents : .home
        }
        showFromAppIntent(destination)
    }

    private func agentNeedsAttention(_ activity: AgentActivity) {
        guard settings.preferences.agentActivityEnabled else { return }
        let name = activity.kind.displayName
        let message = activity.status ?? "Waiting for you"
        accessibilityAnnouncements.announce("\(name) needs you")

        guard settings.preferences.notifyWhenAgentNeedsYou else { return }
        let activityID = activity.id
        let kind = activity.kind
        let project = activity.project
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.attentionNotificationDelay) {
            [weak self] in
            guard let self,
                  self.settings.preferences.notifyWhenAgentNeedsYou,
                  self.agents.active.contains(where: { $0.id == activityID && $0.needsAttention })
            else { return }
            self.notifications.deliver(
                title: "\(name) needs you",
                subtitle: project,
                body: message,
                target: .agentAttention(kind)
            )
        }
    }

    private func agentFinished(_ kind: AgentKind, after elapsed: TimeInterval) {
        guard settings.preferences.agentActivityEnabled,
              settings.preferences.notifyWhenAgentRunFinishes,
              elapsed >= Self.finishedNotificationThreshold else { return }
        notifications.deliver(
            title: "\(kind.displayName) finished",
            body: "Worked for \(elapsed.clockString)",
            target: .agentFinished(kind)
        )
    }

    /// `hasLiveActivity` stays about *playback* only; agent work is carried
    /// separately, because the two are gated by different preferences and need
    /// different peek widths.
    private func refreshLiveActivity() {
        notch.hasLiveActivity = isPlaying
    }

    /// Off for the offscreen preview tool, whose environment is seeded with
    /// sample data: a preference write there must not start the real agent,
    /// live-activity or Downloads watchers and mix this Mac's state into the
    /// shots.
    var activatesServices = true
    /// Ensures installed agent hooks are synced once per launch as soon as
    /// onboarding is complete and agent activity is enabled.
    private var hasSyncedAgentHooks = false

    private var isDisplayAsleep = false
    private var isScreenLocked = false

    /// False while the display is off or the session is locked. Background
    /// polling timers pause automatically and resume on wake/unlock.
    var isDisplayActive: Bool { !isDisplayAsleep && !isScreenLocked }

    func setDisplayAsleep(_ asleep: Bool) {
        guard isDisplayAsleep != asleep else { return }
        let wasActive = isDisplayActive
        isDisplayAsleep = asleep
        if asleep {
            cameraMirror.dismiss()
            clipboard.handleSleepOrLock()
        }
        if isDisplayActive != wasActive {
            applyWidgetActivation(settings.preferences)
        }
    }

    func setScreenLocked(_ locked: Bool) {
        guard isScreenLocked != locked else { return }
        let wasActive = isDisplayActive
        isScreenLocked = locked
        if locked {
            cameraMirror.dismiss()
            clipboard.handleSleepOrLock()
        }
        if isDisplayActive != wasActive {
            applyWidgetActivation(settings.preferences)
        }
    }

    /// The shortcut set last handed to `globalHotKey`, so an unrelated
    /// preference change does not unregister and re-register every chord.
    private var registeredShortcuts: [HotKey?]?

    /// Set while Settings records a new shortcut. A registered global hot key
    /// is taken by the system before any window sees it, so recording the
    /// combination already in use would trigger it instead of recording it.
    private var shortcutsPaused = false

    func setShortcutsPaused(_ paused: Bool) {
        guard shortcutsPaused != paused else { return }
        shortcutsPaused = paused
        registeredShortcuts = nil
        applyWidgetActivation(settings.preferences)
    }

    /// Starts or stops CPU/memory/network and accessory-battery polling based
    /// on whether the expanded panel is actually displaying them.
    private func syncPanelScopedServices(
        _ preferences: Preferences,
        isExpanded: Bool? = nil,
        tab: NotchTab? = nil,
        cameraMirrorPresented: Bool? = nil
    ) {
        guard activatesServices else { return }
        let expanded = isExpanded ?? notch.state.isExpanded
        let currentTab = tab ?? notch.tab
        let mirrorVisible = cameraMirrorPresented ?? cameraMirror.isPresented
        let systemTabEnabled = settings.isTabEnabled(.system)
        let showsMetrics = isDisplayActive
            && systemTabEnabled
            && expanded
            && (currentTab == .system
                || (currentTab == .home && preferences.showSystemSummaryOnHome))
        if showsMetrics {
            metrics.start()
        } else {
            metrics.stop()
        }

        if !systemTabEnabled {
            deviceBatteries.stop()
        } else if isDisplayActive && expanded && currentTab == .system {
            deviceBatteries.start()
        } else {
            deviceBatteries.suspend()
        }

        let showsAudioControls = isDisplayActive
            && expanded
            && (currentTab == .music || currentTab == .system || commandPalette.isPresented || mirrorVisible)
        if showsAudioControls {
            audioRouting.start()
        } else {
            audioRouting.stop()
        }

        if isDisplayActive && expanded && currentTab == .system {
            systemHUD.refreshDisplayBrightness()
            if preferences.hasCompletedOnboarding {
                bluetooth.refresh(announceChanges: false)
            }
        }
    }

    /// Brings every service in line with the current preferences.
    ///
    /// Runs on *every* preference change — a slider drag in Settings delivers
    /// dozens — so each `start()` here must be a no-op for a service that is
    /// already running. Restarting them instead reset the agent clocks, emptied
    /// the Files tab, and re-polled every media app on each tick of a slider.
    private func applyWidgetActivation(_ preferences: Preferences) {
        guard activatesServices else { return }
        focusTimer.isEnabled = preferences.focusTimerEnabled
        // Media polling (Automation, per app), Downloads and the calendar all
        // raise macOS permission prompts on first use. Until the welcome screen
        // has explained them, none of them starts — otherwise a new user's
        // first sight of Bondex was a stack of unexplained dialogs.
        let mayAskForPermissions = preferences.hasCompletedOnboarding
        let displayActive = isDisplayActive
        // Set before starting: it decides whether the first poll scans tabs.
        nowPlaying.includeBrowsers = preferences.browserMediaEnabled
        if displayActive, mayAskForPermissions, settings.isTabEnabled(.music) {
            nowPlaying.start()
        } else {
            nowPlaying.stop()
        }

        // Power-source transitions use IOKit push notifications (zero timers),
        // independent of whether the System gauges are visible.
        if settings.isTabEnabled(.system)
            || preferences.systemHUDEnabled
            || smartProfiles.needsPowerContext {
            metrics.startPowerMonitoring()
        } else {
            metrics.stopPowerMonitoring()
        }

        if displayActive, preferences.systemHUDEnabled {
            systemHUD.start()
        } else {
            systemHUD.stop()
        }

        if displayActive, mayAskForPermissions,
           preferences.systemHUDEnabled || settings.isTabEnabled(.system) {
            bluetooth.start()
        } else {
            bluetooth.stop()
        }

        if displayActive,
           preferences.systemHUDEnabled || settings.isTabEnabled(.system) {
            focusMode.start()
        } else {
            focusMode.stop()
        }

        syncPanelScopedServices(preferences)

        if displayActive, preferences.privacyIndicatorsEnabled {
            privacyActivity.start()
        } else {
            privacyActivity.stop()
        }

        accessibilityAnnouncements.isEnabled = preferences.announceImportantUpdates

        let captureHotKeyEnabled = settings.isTabEnabled(.capture)
            && preferences.quickCaptureHotKeyEnabled
        let panelShortcut = preferences.globalHotKeyEnabled ? preferences.globalShortcut : nil
        let captureShortcut = captureHotKeyEnabled ? preferences.quickCaptureShortcut : nil
        let paletteShortcut = preferences.commandPaletteHotKeyEnabled
            ? preferences.commandPaletteShortcut
            : nil
        let shortcuts = shortcutsPaused ? [nil, nil, nil] : [panelShortcut, captureShortcut, paletteShortcut]
        if shortcuts != registeredShortcuts {
            registeredShortcuts = shortcuts
            if shortcuts.contains(where: { $0 != nil }) {
                globalHotKey.start(
                    shortcut: shortcuts[0],
                    quickCaptureShortcut: shortcuts[1],
                    commandPaletteShortcut: shortcuts[2]
                )
            } else {
                globalHotKey.stop()
            }
        }

        meetings.excludedCalendarIDs = Set(preferences.excludedCalendarIDs)
        if displayActive, mayAskForPermissions,
           preferences.upcomingMeetingsEnabled || smartProfiles.needsMeetingContext {
            meetings.start()
        } else {
            meetings.stop()
        }

        if preferences.agentActivityEnabled {
            agents.start()
            // Keep hook DispatchSource active while asleep/locked so long runs
            // still notify, but pause periodic process presence polling.
            agents.setPresencePollingPaused(!displayActive)
            if mayAskForPermissions, !hasSyncedAgentHooks {
                hasSyncedAgentHooks = true
                DispatchQueue.global(qos: .utility).async {
                    let synced = AgentHookSetup.syncInstalledAgents()
                    if !synced.isEmpty {
                        Log.agent.info(
                            "Synced agent hooks for \(synced.map(\.id).joined(separator: ", "), privacy: .public)"
                        )
                    }
                }
            }
        } else {
            agents.stop()
        }

        agentUsage.setPersistedAntigravityPlan(preferences.antigravityDetectedPlan)
        if !settings.isTabEnabled(.agents) {
            agentUsage.stop()
        } else if displayActive {
            agentUsage.start()
        } else {
            agentUsage.suspend()
        }

        if settings.isTabEnabled(.live) {
            liveActivities.start()
        } else {
            liveActivities.stop()
        }

        buddy.goals = BuddyGoals(
            water: preferences.buddyWaterGoal,
            breaks: preferences.buddyBreakGoal,
            breakInterval: TimeInterval(preferences.buddyBreakMinutes * 60)
        )
        if displayActive, settings.isTabEnabled(.buddy) {
            buddy.start()
        } else {
            buddy.stop()
        }

        clipboard.autoClearPolicy = preferences.clipboardAutoClear
        clipboard.autoCleanCopiedURLs = preferences.autoCleanCopiedURLs
        if displayActive, settings.isTabEnabled(.clipboard) {
            clipboard.start()
        } else {
            clipboard.stop()
        }

        if mayAskForPermissions, settings.isTabEnabled(.files) {
            let resolved = FileActivityService.resolveDirectory(
                from: preferences.downloadsFolderBookmark
            )
            if let refreshed = resolved.refreshedBookmark,
               refreshed != preferences.downloadsFolderBookmark {
                settings.preferences.downloadsFolderBookmark = refreshed
            }
            files.start(directory: resolved.url)
        } else {
            files.stop()
        }
    }

    // MARK: Welcome

    var needsOnboarding: Bool { !settings.preferences.hasCompletedOnboarding }

    /// Applies the welcome screen's choices in one change, which starts the
    /// chosen services, then asks for the permissions they need up front.
    func completeOnboarding(_ choices: OnboardingChoices) {
        var preferences = settings.preferences
        choices.apply(to: &preferences)
        settings.preferences = preferences
        for permission in choices.permissionsToRequest {
            switch permission {
            case .calendar:
                if meetings.authorizationStatus != .fullAccess { meetings.requestAuthorization() }
            case .notifications:
                notifications.requestAuthorization()
            case .clipboard:
                clipboard.requestAccess()
            }
        }
    }

    /// Tabs the user can actually reach, given their widget toggles.
    var availableTabs: [NotchTab] {
        settings.orderedTabs.filter(settings.isTabEnabled)
    }

    var commandPaletteResults: [CommandPaletteCommand] {
        CommandPaletteCommand.search(commandPalette.query, in: commandPaletteCommands)
    }

    func presentCommandPalette() {
        audioRouting.start()
        commandPalette.present()
        notch.setPinned(true)
        notch.expand()
        requestKeyboardFocus?()
    }

    func executeSelectedCommand() {
        let results = commandPaletteResults
        guard results.indices.contains(commandPalette.selectedIndex) else { return }
        execute(results[commandPalette.selectedIndex])
    }

    func execute(_ command: CommandPaletteCommand) {
        switch command.action {
        case .createCapture:
            commandPalette.dismiss()
            quickCapture.begin()
            notch.tab = .capture
            notch.setPinned(true)
            notch.expand()
            requestKeyboardFocus?()

        case .toggleFocus:
            if focusTimer.snapshot.isRunning {
                focusTimer.pause()
            } else if focusTimer.snapshot.isActive {
                focusTimer.resume()
            } else {
                focusTimer.start(minutes: settings.preferences.defaultFocusMinutes)
            }
            commandPalette.dismiss()

        case .toggleKeepAwake:
            _ = toggleKeepAwake()
            commandPalette.dismiss()

        case .toggleDoNotDisturb:
            focusMode.toggle()
            accessibilityAnnouncements.announce(
                focusMode.isDoNotDisturbActive ? "Do Not Disturb on" : "Do Not Disturb settings"
            )
            commandPalette.dismiss()

        case .toggleMute:
            audioRouting.toggleMute()
            accessibilityAnnouncements.announce(
                audioRouting.isMuted ? "Audio muted" : "Audio unmuted"
            )
            commandPalette.dismiss()

        case .toggleMicMute:
            _ = toggleMicMute()
            commandPalette.dismiss()

        case let .selectAudioOutput(deviceID):
            if let device = audioRouting.devices.first(where: { $0.id == deviceID }),
               audioRouting.selectDevice(deviceID) {
                accessibilityAnnouncements.announce("Audio output switched to \(device.name)")
            }
            commandPalette.dismiss()

        case let .selectAudioInput(deviceID):
            if let device = audioRouting.inputDevices.first(where: { $0.id == deviceID }),
               audioRouting.selectInputDevice(deviceID) {
                accessibilityAnnouncements.announce("Microphone switched to \(device.name)")
            }
            commandPalette.dismiss()

        case .toggleCameraMirror:
            commandPalette.dismiss()
            cameraMirror.toggle()
            if cameraMirror.isPresented {
                notch.setPinned(true)
                notch.expand()
            }

        case .clearSystemClipboard:
            clipboard.clearSystemPasteboard()
            accessibilityAnnouncements.announce("System clipboard cleared")
            commandPalette.dismiss()

        case let .toggleBluetoothDevice(deviceID):
            if let device = bluetooth.devices.first(where: { $0.id == deviceID }) {
                bluetooth.toggleConnection(for: device)
                accessibilityAnnouncements.announce(
                    device.isConnected ? "Disconnecting \(device.name)" : "Connecting \(device.name)"
                )
            }
            commandPalette.dismiss()

        case .logWater:
            buddy.logWater()
            accessibilityAnnouncements.announce("Logged a glass of water")
            commandPalette.dismiss()

        case .logBreak:
            buddy.takeBreakNow()
            accessibilityAnnouncements.announce("Logged a break")
            commandPalette.dismiss()

        case let .customAction(id):
            guard let action = settings.preferences.customActions.first(where: { $0.id == id }) else {
                return
            }
            customActions.perform(
                action,
                toggleWidget: toggleWidget,
                toggleKeepAwake: { [weak self] in self?.toggleKeepAwake() ?? false }
            )
            commandPalette.dismiss()

        case let .clipboard(id):
            guard let item = clipboard.items.first(where: { $0.id == id }) else { return }
            clipboard.copy(item)
            accessibilityAnnouncements.announce("Copied clipboard item")
            commandPalette.dismiss()
            notch.collapse()

        case let .capture(id):
            guard let item = quickCapture.items.first(where: { $0.id == id }) else { return }
            quickCapture.copy(item)
            accessibilityAnnouncements.announce("Copied quick capture")
            commandPalette.dismiss()
            notch.collapse()

        case let .shelf(id):
            guard let item = shelf.items.first(where: { $0.id == id }) else { return }
            shelf.reveal(item)
            commandPalette.dismiss()
            notch.collapse()

        case let .showWidget(tab):
            notch.tab = tab
            commandPalette.dismiss()

        case let .activateProfile(id):
            smartProfiles.activate(id)
            commandPalette.dismiss()
            if let profile = settings.preferences.notchProfiles.first(where: { $0.id == id }) {
                accessibilityAnnouncements.announce("Switched to \(profile.displayName) profile")
            }

        case .automaticProfiles:
            smartProfiles.useAutomaticMode()
            commandPalette.dismiss()
            accessibilityAnnouncements.announce("Automatic profiles enabled")

        case .disableProfiles:
            smartProfiles.turnOff()
            commandPalette.dismiss()
            accessibilityAnnouncements.announce("Smart profiles off")

        case let .applyThemeStyle(style):
            settings.applyThemeStyle(style)
            commandPalette.dismiss()
            accessibilityAnnouncements.announce("Theme switched to \(style.displayName)")

        case let .openSettings(page):
            commandPalette.dismiss()
            notch.collapse()
            requestSettingsPage?(page)
        }
    }

    private var commandPaletteCommands: [CommandPaletteCommand] {
        var commands: [CommandPaletteCommand] = []

        if settings.isTabEnabled(.capture) {
            commands.append(CommandPaletteCommand(
                id: "capture-new",
                title: "Create quick capture",
                subtitle: "Save a note or link",
                systemImage: "square.and.pencil",
                category: "Action",
                keywords: ["new", "note", "write", "save"],
                priority: 0,
                action: .createCapture
            ))
        }

        if settings.preferences.focusTimerEnabled {
            let focusTitle: String
            let focusSubtitle: String
            if focusTimer.snapshot.isRunning {
                focusTitle = "Pause focus timer"
                focusSubtitle = focusTimer.snapshot.timeString + " remaining"
            } else if focusTimer.snapshot.isActive {
                focusTitle = "Resume focus timer"
                focusSubtitle = focusTimer.snapshot.timeString + " remaining"
            } else {
                focusTitle = "Start focus timer"
                focusSubtitle = "Focus for \(settings.preferences.defaultFocusMinutes) minutes"
            }
            commands.append(CommandPaletteCommand(
                id: "focus-toggle",
                title: focusTitle,
                subtitle: focusSubtitle,
                systemImage: "timer",
                category: "Action",
                keywords: ["pomodoro", "work", "pause", "resume"],
                priority: 1,
                action: .toggleFocus
            ))
        }

        if settings.isTabEnabled(.buddy) {
            let today = buddy.today
            commands.append(CommandPaletteCommand(
                id: "buddy-water",
                title: "Log a glass of water",
                subtitle: "\(today.glasses) of \(buddy.goals.water) today",
                systemImage: "drop.fill",
                category: "Action",
                keywords: ["drink", "hydrate", "buddy", "wellness", "glass"],
                priority: 2,
                action: .logWater
            ))
            commands.append(CommandPaletteCommand(
                id: "buddy-break",
                title: "Log a stretch break",
                subtitle: "\(today.breaks) of \(buddy.goals.breaks) breaks today",
                systemImage: "figure.walk",
                category: "Action",
                keywords: ["stretch", "move", "rest", "buddy", "wellness"],
                priority: 3,
                action: .logBreak
            ))
        }

        commands.append(CommandPaletteCommand(
            id: "keep-awake-toggle",
            title: keepAwake.isActive ? "Turn Keep Awake off" : "Turn Keep Awake on",
            subtitle: keepAwake.isActive
                ? "Restore normal display sleep"
                : "Prevent display from sleeping",
            systemImage: keepAwake.isActive ? "cup.and.saucer.fill" : "cup.and.saucer",
            category: "Action",
            keywords: ["caffeine", "sleep", "awake", "display", "screen"],
            priority: 4,
            action: .toggleKeepAwake
        ))

        commands.append(CommandPaletteCommand(
            id: "dnd-toggle",
            title: focusMode.isDoNotDisturbActive ? "Turn Do Not Disturb off" : "Do Not Disturb",
            subtitle: focusMode.toggleShortcutName != nil
                ? (focusMode.isDoNotDisturbActive ? "Disable Focus mode" : "Silence notifications via Shortcut")
                : "Open macOS Focus settings",
            systemImage: focusMode.isDoNotDisturbActive ? "moon.fill" : "moon",
            category: "Action",
            keywords: ["dnd", "focus", "quiet", "silence", "notifications", "moon"],
            priority: 4,
            action: .toggleDoNotDisturb
        ))

        if audioRouting.canSetMute || audioRouting.canSetVolume {
            commands.append(CommandPaletteCommand(
                id: "audio-mute-toggle",
                title: audioRouting.isMuted ? "Unmute audio" : "Mute audio",
                subtitle: audioRouting.currentDevice?.name ?? "System output",
                systemImage: audioRouting.isMuted ? "speaker.wave.2.fill" : "speaker.slash.fill",
                category: "Audio",
                keywords: ["volume", "sound", "silence", "speaker"],
                priority: 5,
                action: .toggleMute
            ))
        }

        if audioRouting.canSetInputMute || audioRouting.canSetInputVolume || !audioRouting.inputDevices.isEmpty {
            commands.append(CommandPaletteCommand(
                id: "mic-mute-toggle",
                title: audioRouting.isMicMuted ? "Unmute microphone" : "Mute microphone",
                subtitle: audioRouting.currentInputDevice?.name ?? "System microphone",
                systemImage: audioRouting.isMicMuted ? "mic.fill" : "mic.slash.fill",
                category: "Audio",
                keywords: ["mic", "microphone", "mute", "call", "meeting", "input"],
                priority: 5,
                action: .toggleMicMute
            ))
        }

        commands.append(CommandPaletteCommand(
            id: "camera-mirror-toggle",
            title: cameraMirror.isPresented ? "Close camera mirror" : "Open camera mirror",
            subtitle: "Check framing and lighting before a meeting",
            systemImage: cameraMirror.isPresented ? "video.slash.fill" : "video.fill",
            category: "Action",
            keywords: ["camera", "mirror", "webcam", "video", "meeting", "call", "preview"],
            priority: 6,
            action: .toggleCameraMirror
        ))

        commands.append(CommandPaletteCommand(
            id: "clipboard-clear-system",
            title: "Clear system clipboard",
            subtitle: "Empty macOS clipboard while keeping saved history",
            systemImage: "eraser.fill",
            category: "Clipboard",
            keywords: ["clipboard", "clear", "pasteboard", "privacy", "wipe"],
            priority: 18,
            action: .clearSystemClipboard
        ))

        commands += audioRouting.devices.enumerated().map { index, device in
            CommandPaletteCommand(
                id: "audio-output-\(device.id)",
                title: "Audio: \(device.name)",
                subtitle: device.isDefault ? "Current output device" : "Switch audio output",
                systemImage: device.systemImage,
                category: "Audio",
                keywords: ["sound", "speaker", "output", "headphones", "airpods", device.name],
                priority: 20 + index,
                action: .selectAudioOutput(device.id)
            )
        }

        commands += audioRouting.inputDevices.enumerated().map { index, device in
            CommandPaletteCommand(
                id: "audio-input-\(device.id)",
                title: "Mic: \(device.name)",
                subtitle: device.isDefault ? "Current microphone" : "Switch microphone input",
                systemImage: device.systemImage,
                category: "Audio",
                keywords: ["mic", "microphone", "input", "voice", device.name],
                priority: 22 + index,
                action: .selectAudioInput(device.id)
            )
        }

        commands += bluetooth.devices.prefix(6).enumerated().map { index, device in
            CommandPaletteCommand(
                id: "bluetooth-\(device.id)",
                title: "Bluetooth: \(device.name)",
                subtitle: device.isConnected ? "Connected · Click to disconnect" : "Click to connect",
                systemImage: device.systemImage,
                category: "Bluetooth",
                keywords: ["bt", "pair", "wireless", "airpods", "headphones", "mouse", "keyboard", device.name],
                priority: 25 + index,
                action: .toggleBluetoothDevice(device.id)
            )
        }

        if settings.isTabEnabled(.shortcuts) {
            commands += settings.preferences.customActions.enumerated().map { index, action in
                CommandPaletteCommand(
                    id: "action-\(action.id.uuidString)",
                    title: action.title,
                    subtitle: action.subtitle,
                    systemImage: action.systemImage,
                    category: "Shortcut",
                    keywords: ["app", "shortcut", "run", "open", "toggle", "url", "website", "awake"],
                    priority: 10 + index,
                    action: .customAction(action.id)
                )
            }
        }

        commands += availableTabs.enumerated().map { index, tab in
            CommandPaletteCommand(
                id: "widget-\(tab.rawValue)",
                title: "Show \(tab.title)",
                subtitle: "Switch to the \(tab.title) widget",
                systemImage: tab.systemImage,
                category: "Widget",
                keywords: [tab.rawValue, "tab", "open", "switch"],
                priority: 30 + index,
                action: .showWidget(tab)
            )
        }

        if settings.isTabEnabled(.clipboard) {
            commands += clipboard.items.enumerated().map { index, item in
                CommandPaletteCommand(
                    id: "clipboard-\(item.id.uuidString)",
                    title: item.title,
                    subtitle: "Copy from Clipboard · \(item.detail)",
                    systemImage: item.systemImage,
                    category: "Clipboard",
                    keywords: ["paste", "copy", "history"],
                    priority: 50 + index,
                    action: .clipboard(item.id)
                )
            }
        }

        if settings.isTabEnabled(.capture) {
            commands += quickCapture.items.enumerated().map { index, item in
                CommandPaletteCommand(
                    id: "capture-\(item.id.uuidString)",
                    title: item.title,
                    subtitle: "Copy from Quick Capture · \(item.detail)",
                    systemImage: item.isLink ? "link" : "note.text",
                    category: "Capture",
                    keywords: ["note", "saved", "copy"],
                    priority: 60 + index,
                    action: .capture(item.id)
                )
            }
        }

        if settings.isTabEnabled(.shelf) {
            commands += shelf.items.enumerated().map { index, item in
                CommandPaletteCommand(
                    id: "shelf-\(item.id.uuidString)",
                    title: item.name,
                    subtitle: "Reveal shelf item in Finder",
                    systemImage: "doc.fill",
                    category: "Shelf",
                    keywords: ["file", "finder", "reveal"],
                    priority: 70 + index,
                    action: .shelf(item.id)
                )
            }
        }

        if settings.preferences.smartProfileMode != .automatic {
            commands.append(CommandPaletteCommand(
                id: "profiles-automatic",
                title: "Use Automatic Profiles",
                subtitle: "Switch profiles when your context changes",
                systemImage: "wand.and.stars",
                category: "Profile",
                keywords: ["smart", "context", "mode"],
                priority: 80,
                action: .automaticProfiles
            ))
        }

        commands += settings.preferences.notchProfiles.enumerated().map { index, profile in
            CommandPaletteCommand(
                id: "profile-\(profile.id.uuidString)",
                title: "Switch to \(profile.displayName) Profile",
                subtitle: settings.activeProfile?.id == profile.id
                    ? "Currently active"
                    : "Use its widgets and appearance",
                systemImage: profile.systemImage,
                category: "Profile",
                keywords: ["smart", "mode", profile.displayName],
                priority: 81 + index,
                action: .activateProfile(profile.id)
            )
        }

        if settings.preferences.smartProfileMode != .off {
            commands.append(CommandPaletteCommand(
                id: "profiles-off",
                title: "Turn Smart Profiles Off",
                subtitle: "Restore your standard notch setup",
                systemImage: "circle.slash",
                category: "Profile",
                keywords: ["disable", "default", "mode"],
                priority: 89,
                action: .disableProfiles
            ))
        }

        commands += Theme.Style.allCases.enumerated().map { index, style in
            CommandPaletteCommand(
                id: "theme-\(style.rawValue)",
                title: "Theme: \(style.displayName)",
                subtitle: settings.effectiveThemeStyle == style
                    ? "Currently active · \(style.tagline)"
                    : style.tagline,
                systemImage: style.systemImage,
                category: "Theme",
                keywords: ["theme", "style", "skin", "appearance", style.category.displayName]
                    + style.searchKeywords,
                priority: 95 + index,
                action: .applyThemeStyle(style)
            )
        }

        commands += SettingsPage.allCases.enumerated().map { index, page in
            CommandPaletteCommand(
                id: "settings-\(page.rawValue)",
                title: "Open \(page.title) settings",
                subtitle: page.subtitle,
                systemImage: page.systemImage,
                category: "Settings",
                keywords: ["preferences", page.rawValue],
                priority: 110 + index,
                action: .openSettings(page)
            )
        }

        return commands
    }

    /// Returns the widget's new enabled state, or nil for tabs that are not
    /// independently toggleable. Custom actions call this instead of carrying
    /// writable key paths or mutating preferences themselves.
    @discardableResult
    func toggleWidget(_ tab: NotchTab) -> Bool? {
        if let activeProfile = settings.activeProfile,
           let profileIndex = settings.preferences.notchProfiles.firstIndex(where: {
               $0.id == activeProfile.id
           }) {
            guard tab != .home, tab != .shortcuts else { return nil }
            let isEnabled = settings.preferences.notchProfiles[profileIndex]
                .enabledTabs.contains(tab)
            if isEnabled {
                settings.preferences.notchProfiles[profileIndex].enabledTabs.removeAll { $0 == tab }
            } else {
                settings.preferences.notchProfiles[profileIndex].enabledTabs.append(tab)
            }
            return !isEnabled
        }

        let newValue: Bool
        switch tab {
        case .agents:
            newValue = !settings.preferences.agentUsageEnabled
            settings.preferences.agentUsageEnabled = newValue
        case .music:
            newValue = !settings.preferences.musicWidgetEnabled
            settings.preferences.musicWidgetEnabled = newValue
        case .system:
            newValue = !settings.preferences.systemWidgetEnabled
            settings.preferences.systemWidgetEnabled = newValue
        case .buddy:
            newValue = !settings.preferences.buddyEnabled
            settings.preferences.buddyEnabled = newValue
        case .live:
            newValue = !settings.preferences.customLiveActivitiesEnabled
            settings.preferences.customLiveActivitiesEnabled = newValue
        case .files:
            newValue = !settings.preferences.fileActivityEnabled
            settings.preferences.fileActivityEnabled = newValue
        case .activity:
            newValue = !settings.preferences.activityFeedEnabled
            settings.preferences.activityFeedEnabled = newValue
        case .clipboard:
            newValue = !settings.preferences.clipboardHistoryEnabled
            settings.preferences.clipboardHistoryEnabled = newValue
        case .capture:
            newValue = !settings.preferences.quickCaptureEnabled
            settings.preferences.quickCaptureEnabled = newValue
        case .shelf:
            newValue = !settings.preferences.shelfEnabled
            settings.preferences.shelfEnabled = newValue
        case .home, .shortcuts:
            return nil
        }
        return newValue
    }
}
