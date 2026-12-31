import SwiftUI

/// Carries the expanded content's laid-out height up to the panel.
struct ExpandedHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

/// The full panel: a tab strip along the top and one widget below it.
struct ExpandedView: View {

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Shared by the tab tiles so the luminous glass selector glides between them.
    @Namespace private var tabSelection
    /// Tracks which inactive tab is currently hovered so only one slot expands
    /// its label at a time without adjacent chips fighting during pointer sweeps.
    @State private var hoveredTab: NotchTab?

    @ObservedObject var environment: AppEnvironment
    @ObservedObject private var notch: NotchViewModel
    @ObservedObject private var settings: SettingsStore
    @ObservedObject private var commandPalette: CommandPaletteService
    @ObservedObject private var keepAwake: KeepAwakeService
    @ObservedObject private var focusMode: FocusModeService
    @ObservedObject private var audioRouting: AudioRoutingService
    @ObservedObject private var cameraMirror: CameraMirrorService
    @ObservedObject private var nowPlaying: NowPlayingService
    @ObservedObject private var shelf: ShelfService
    @ObservedObject private var updates: UpdateService

    init(environment: AppEnvironment) {
        self.environment = environment
        self.notch = environment.notch
        self.settings = environment.settings
        self.commandPalette = environment.commandPalette
        self.keepAwake = environment.keepAwake
        self.focusMode = environment.focusMode
        self.audioRouting = environment.audioRouting
        self.cameraMirror = environment.cameraMirror
        self.nowPlaying = environment.nowPlaying
        self.shelf = environment.shelf
        self.updates = environment.updates
    }

    private var accent: Color { settings.effectiveAccentColor }

    private var notchWidth: CGFloat { notch.geometry.notchSize.width }

    /// The band the hardware notch hangs into. Its height is the notch's, so
    /// controls placed beside the notch line up with the menu bar items they
    /// replace.
    private var topBandHeight: CGFloat { max(notch.geometry.notchSize.height, 24) }

    /// Room either side of the notch inside the content padding.
    private var wingWidth: CGFloat {
        max((notch.contentSize.width - notchWidth) / 2 - Theme.contentPadding, 0)
    }

    var body: some View {
        VStack(spacing: 6) {
            topBand

            VStack(spacing: 8) {
                if commandPalette.isPresented {
                    CommandPaletteView(environment: environment)
                        .transition(.opacity.combined(with: .scale(scale: 0.985)))
                } else if cameraMirror.isPresented {
                    CameraMirrorCard(environment: environment)
                        .transition(.opacity.combined(with: .scale(scale: 0.985, anchor: .top)))
                } else {
                    tabStrip
                    // Overlapping, so the outgoing widget fades in place while
                    // the incoming one slides in, instead of the two stacking
                    // for a frame and jolting the panel's measured height.
                    ZStack(alignment: .top) {
                        // A cap for the list tabs, which scroll past it, and
                        // nothing for the rest: either way the widget is as
                        // tall as its content, which is what the panel sizes
                        // itself from. List tabs were once a fixed height,
                        // which left a near-empty list sitting in dead space.
                        HeightCap(maximum: notch.tab.widgetHeight) {
                            widget.frame(maxWidth: .infinity)
                        }
                        .id(notch.tab)
                        .transition(tabTransition)
                    }
                    // Swapping tabs is a content change, so it gets the content
                    // curve rather than the panel's.
                    .animation(Motion.content(settings.motion), value: notch.tab)

                    if notch.activeLivePeekSources.count >= 2 {
                        LivePeekSwitcherBar(
                            sources: notch.activeLivePeekSources,
                            activeSource: notch.resolvedLivePeekSource,
                            pinnedSource: notch.preferredPeekSource,
                            agentNeedsAttention: notch.attentionAgentCount > 0,
                            mediaTint: ArtworkColor.ambientColor(
                                for: nowPlaying.nowPlaying?.artwork,
                                fallback: accent
                            ),
                            accent: accent,
                            motion: settings.motion
                        ) { selected in
                            Haptics.alignment()
                            withAnimation(Motion.tabPill(settings.motion)) {
                                notch.selectPreferredPeekSource(selected)
                            }
                        }
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                    }
                }
            }
            .animation(
                Motion.content(settings.motion),
                value: notch.activeLivePeekSources.count >= 2
            )
        }
        .padding(.horizontal, Theme.contentPadding)
        .padding(.bottom, Theme.contentPadding)
        .foregroundStyle(Theme.primaryText)
        // Report the height this content actually needs, so the panel can be
        // drawn at exactly that size rather than at a one-size-fits-all maximum.
        .background(
            GeometryReader { proxy in
                Color.clear.preference(key: ExpandedHeightKey.self, value: proxy.size.height)
            }
        )
    }

    // MARK: Top band

    /// The strip either side of the hardware notch.
    ///
    /// It used to be left empty — a black band the height of the menu bar above
    /// a header row that had to carry the tabs *and* every control. The panel
    /// controls live beside the notch now, where the menu bar items they cover
    /// were, and the tab strip gets a row to itself.
    private var topBand: some View {
        HStack(spacing: 0) {
            HStack(spacing: 6) {
                NotchButton(systemImage: "gearshape.fill", size: 9, tint: Theme.secondaryText) {
                    notch.collapse()
                    environment.requestSettingsPage?(.general)
                }
                .help("Settings")
                .accessibilityLabel("Open Settings")

                if let profile = settings.activeProfile {
                    Image(systemName: profile.systemImage)
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(accent)
                        .frame(width: 20, height: 20)
                        .background(Circle().fill(accent.opacity(0.14)))
                        .overlay(Circle().strokeBorder(accent.opacity(0.25), lineWidth: 0.7))
                        .help("\(profile.displayName) profile active")
                        .accessibilityLabel("\(profile.displayName) profile active")
                        .transition(.scale.combined(with: .opacity))
                }

                if environment.privacyActivity.state.isActive {
                    PrivacyActivityMarks(state: environment.privacyActivity.state)
                        .help(environment.privacyActivity.state.accessibilityValue)
                        .transition(.scale.combined(with: .opacity))
                }

                if keepAwake.isActive {
                    NotchButton(systemImage: "cup.and.saucer.fill", size: 8.5, tint: Theme.attention) {
                        _ = environment.toggleKeepAwake()
                    }
                    .help("Keep Awake active (\(keepAwake.statusLabel())) — click to turn off")
                    .accessibilityLabel("Keep Awake active, turn off")
                    .transition(.scale.combined(with: .opacity))
                }

                if focusMode.isDoNotDisturbActive {
                    NotchButton(systemImage: "moon.fill", size: 8.5, tint: Theme.focusModeTint) {
                        focusMode.toggle()
                    }
                    .help("\(focusMode.activeModeName ?? "Do Not Disturb") active — click to toggle or open Focus settings")
                    .accessibilityLabel("Do Not Disturb active")
                    .transition(.scale.combined(with: .opacity))
                }

                if audioRouting.isMicMuted {
                    NotchButton(systemImage: "mic.slash.fill", size: 8.5, tint: Theme.micMutedTint) {
                        Haptics.alignment()
                        _ = environment.toggleMicMute()
                    }
                    .help("Microphone muted — click to unmute")
                    .accessibilityLabel("Microphone muted, unmute")
                    .transition(.scale.combined(with: .opacity))
                }

                if let waitingVersion = updates.waitingVersion {
                    NotchButton(systemImage: "arrow.down.circle.fill", size: 9, tint: accent) {
                        notch.collapse()
                        updates.checkNow()
                    }
                    .help("Update available: Bondex Notch \(waitingVersion)")
                    .accessibilityLabel("Install Bondex Notch \(waitingVersion)")
                    .transition(.scale.combined(with: .opacity))
                }
            }
            .frame(width: wingWidth, alignment: .leading)

            // Reserved for the hardware notch.
            Color.clear.frame(width: notchWidth)

            HStack(spacing: 6) {
                NotchButton(
                    systemImage: cameraMirror.isPresented ? "video.fill" : "video",
                    size: 8.5,
                    tint: cameraMirror.isPresented ? accent : Theme.secondaryText
                ) {
                    Haptics.alignment()
                    withAnimation(Motion.content(settings.motion)) {
                        commandPalette.dismiss()
                        cameraMirror.toggle()
                    }
                }
                .help(cameraMirror.isPresented ? "Close camera mirror" : "Open pre-meeting camera mirror")
                .accessibilityLabel(cameraMirror.isPresented ? "Close camera mirror" : "Open camera mirror")

                NotchButton(
                    systemImage: notch.isLockedOpen ? "pin.fill" : "pin",
                    size: 8.5,
                    tint: notch.isLockedOpen ? accent : Theme.secondaryText
                ) {
                    Haptics.alignment()
                    withAnimation(Motion.interactive) {
                        notch.toggleLockOpen()
                    }
                }
                .help(notch.isLockedOpen ? "Unpin panel" : "Keep panel open when clicking elsewhere")
                .accessibilityLabel(notch.isLockedOpen ? "Unpin panel" : "Pin panel open")

                NotchButton(
                    systemImage: "magnifyingglass",
                    size: 9,
                    tint: commandPalette.isPresented ? accent : Theme.secondaryText
                ) {
                    if commandPalette.isPresented {
                        commandPalette.dismiss()
                    } else {
                        cameraMirror.dismiss()
                        environment.presentCommandPalette()
                    }
                }
                .help("Command Palette (\(settings.preferences.commandPaletteShortcut.displayName))")
                .accessibilityLabel(
                    commandPalette.isPresented ? "Close Command Palette" : "Open Command Palette"
                )

                NotchButton(systemImage: "xmark", size: 9, tint: Theme.secondaryText) {
                    notch.collapse()
                }
                .help("Close")
                .accessibilityLabel("Close notch")
            }
            .frame(width: wingWidth, alignment: .trailing)
        }
        .frame(height: topBandHeight)
        .animation(Motion.content(settings.motion), value: settings.activeProfile?.id)
        .animation(
            Motion.content(settings.motion),
            value: environment.privacyActivity.state.isActive
        )
        .animation(Motion.content(settings.motion), value: keepAwake.isActive)
        .animation(Motion.content(settings.motion), value: focusMode.isDoNotDisturbActive)
        .animation(Motion.content(settings.motion), value: audioRouting.isMicMuted)
        .animation(Motion.content(settings.motion), value: cameraMirror.isPresented)
        .animation(Motion.content(settings.motion), value: updates.waitingVersion)
        .animation(Motion.interactive, value: notch.isLockedOpen)
    }

    // MARK: Tabs

    /// The incoming widget slides a short way in from the side of the strip it
    /// was chosen from, so moving along the tabs reads as moving along them.
    /// The outgoing one only fades: its transition is fixed when it was last
    /// drawn, before the direction of this change was known.
    private var tabTransition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        let shift: CGFloat = notch.tabAdvances ? 20 : -20
        return .asymmetric(
            insertion: .offset(x: shift)
                .combined(with: .scale(scale: 0.985, anchor: .top))
                .combined(with: .opacity),
            removal: .scale(scale: 0.99, anchor: .top)
                .combined(with: .opacity)
        )
    }

    private var tabStrip: some View {
        let tabs = environment.availableTabs
        let isDense = tabs.count >= 10
        let resolvedTheme = settings.effectiveTheme
        let trayShape = RoundedRectangle(
            cornerRadius: resolvedTheme.cardStyle.tabTrayRadius,
            style: .continuous
        )
        let trayTint = resolvedTheme.palette.tabTrayTint.color
        let borderAccent = resolvedTheme.style == .obsidian
            ? Color.white
            : resolvedTheme.secondaryAccent

        return HStack(spacing: isDense ? 2 : 3) {
            ForEach(tabs) { tab in
                TabTile(
                    tab: tab,
                    isSelected: notch.tab == tab,
                    isHovered: hoveredTab == tab && notch.tab != tab,
                    isDense: isDense,
                    accent: accent,
                    secondaryAccent: borderAccent,
                    theme: resolvedTheme,
                    liveIndicatorTint: liveIndicatorTint(for: tab),
                    selection: tabSelection,
                    onHoverChange: { hovering in
                        withAnimation(Motion.hover) {
                            if hovering {
                                hoveredTab = tab
                            } else if hoveredTab == tab {
                                hoveredTab = nil
                            }
                        }
                    }
                ) {
                    if notch.tab != tab { Haptics.alignment() }
                    hoveredTab = nil
                    withAnimation(Motion.tabPill(settings.motion)) { notch.tab = tab }
                }
            }
        }
        .padding(3)
        .frame(maxWidth: .infinity)
        .background {
            if resolvedTheme.isLightSurface {
                trayShape
                    .fill(
                        LinearGradient(
                            stops: [
                                .init(color: trayTint.opacity(0.32), location: 0),
                                .init(color: Color.white.opacity(0.46), location: 0.55),
                                .init(color: Color.white.opacity(0.62), location: 1)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
            } else if resolvedTheme.style == .obsidian {
                trayShape
                    .fill(
                        LinearGradient(
                            stops: [
                                .init(color: Color.black.opacity(0.78), location: 0),
                                .init(color: Color.white.opacity(0.015), location: 0.52),
                                .init(color: Color.white.opacity(0.032), location: 1)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
            } else {
                trayShape
                    .fill(
                        LinearGradient(
                            stops: [
                                .init(color: trayTint.opacity(0.58), location: 0),
                                .init(color: Color.white.opacity(0.03), location: 0.48),
                                .init(color: borderAccent.opacity(0.08), location: 1)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
            }
        }
        .overlay(
            trayShape.strokeBorder(
                LinearGradient(
                    stops: resolvedTheme.isLightSurface
                        ? [
                            .init(color: borderAccent.opacity(0.32), location: 0),
                            .init(color: Color.white.opacity(0.92), location: 1)
                        ]
                        : (resolvedTheme.style == .obsidian
                            ? [
                                .init(color: Color.white.opacity(0.03), location: 0),
                                .init(color: Color.white.opacity(0.06), location: 0.55),
                                .init(color: Color.white.opacity(0.12), location: 1)
                            ]
                            : [
                                .init(color: Color.white.opacity(0.06), location: 0),
                                .init(color: borderAccent.opacity(0.14), location: 0.55),
                                .init(color: borderAccent.opacity(0.26), location: 1)
                            ]),
                    startPoint: .top,
                    endPoint: .bottom
                ),
                lineWidth: resolvedTheme.isLightSurface ? 0.9 : 0.75
            )
        )
        .onDisappear { hoveredTab = nil }
        .animation(Motion.tabPill(settings.motion), value: notch.tab)
    }

    /// Subtle luminous indicator dot shown on unselected tabs that have active
    /// live state waiting inside.
    private func liveIndicatorTint(for tab: NotchTab) -> Color? {
        switch tab {
        case .agents:
            if notch.attentionAgentCount > 0 { return Theme.attention }
            if notch.workingAgentCount > 0 { return accent }
            return nil
        case .music:
            return notch.hasLiveActivity ? accent : nil
        case .live:
            return notch.customLiveActivityCount > 0 ? accent : nil
        case .buddy:
            return notch.buddyNeedsBreak ? Theme.attention : nil
        case .shelf:
            return shelf.items.isEmpty ? nil : accent
        default:
            return nil
        }
    }

    // MARK: Widget

    @ViewBuilder
    private var widget: some View {
        switch notch.tab {
        case .home:
            HomeWidget(environment: environment)
        case .agents:
            AgentUsageWidget(environment: environment)
        case .capture:
            QuickCaptureWidget(environment: environment)
        case .shortcuts:
            CustomShortcutsWidget(environment: environment)
        case .music:
            MusicWidget(environment: environment)
        case .system:
            SystemWidget(environment: environment)
        case .buddy:
            BuddyWidget(environment: environment)
        case .live:
            LiveActivityWidget(environment: environment)
        case .files:
            FileActivityWidget(environment: environment)
        case .activity:
            ActivityWidget(environment: environment)
        case .clipboard:
            ClipboardWidget(environment: environment)
        case .shelf:
            ShelfWidget(environment: environment)
        }
    }
}

// MARK: - Tab tile

/// Rounded-square slot inside the full-width recessed glass tray.
/// Active tab shows a sliding frosted-glass selector tile with an ambient
/// underline glow; hovering any inactive slot smoothly reveals its label in place.
private struct TabTile: View {
    let tab: NotchTab
    let isSelected: Bool
    let isHovered: Bool
    let isDense: Bool
    let accent: Color
    let secondaryAccent: Color
    let theme: Theme.Resolved
    let liveIndicatorTint: Color?
    let selection: Namespace.ID
    let onHoverChange: (Bool) -> Void
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var isFocused: Bool

    private var showsLabel: Bool { isSelected || isHovered }
    private var tileShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: theme.cardStyle.tabTileRadius, style: .continuous)
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                ZStack(alignment: .topTrailing) {
                    SymbolIcon(
                        name: tab.systemImage,
                        size: isDense ? 10.5 : 11,
                        weight: .semibold,
                        bounceTrigger: !reduceMotion && isSelected
                    )
                    .foregroundStyle(
                        isSelected
                            ? accent
                            : (isHovered ? Theme.primaryText : Theme.secondaryText)
                    )
                    .frame(width: 14, height: 14)

                    if !isSelected, let dotTint = liveIndicatorTint {
                        Circle()
                            .fill(dotTint)
                            .frame(width: 4, height: 4)
                            .shadow(color: dotTint.opacity(0.8), radius: 2.5)
                            .offset(x: 3.5, y: -1.5)
                    }
                }

                if showsLabel {
                    Text(tab.title)
                        .font(.system(
                            size: Theme.TextSize.footnote,
                            weight: isSelected ? .semibold : .medium
                        ))
                        .foregroundStyle(
                            isSelected ? Theme.primaryText : Theme.primaryText.opacity(0.88)
                        )
                        .lineLimit(1)
                        .fixedSize()
                        .transition(
                            .asymmetric(
                                insertion: .opacity.combined(with: .scale(scale: 0.92, anchor: .leading))
                                    .animation(Motion.hover.delay(0.03)),
                                removal: .opacity.animation(.linear(duration: 0.06))
                            )
                        )
                }
            }
            .padding(.horizontal, showsLabel ? (isDense ? 8.5 : 10) : (isDense ? 4 : 6))
            .fixedSize(horizontal: showsLabel, vertical: false)
            .frame(maxWidth: .infinity)
            .frame(height: 26)
            .background {
                if isSelected {
                    ZStack(alignment: .bottom) {
                        if theme.isLightSurface {
                            tileShape
                                .fill(
                                    LinearGradient(
                                        stops: [
                                            .init(color: Color.white.opacity(0.96), location: 0),
                                            .init(color: accent.opacity(0.14), location: 1)
                                        ],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )
                                )
                            tileShape
                                .strokeBorder(
                                    LinearGradient(
                                        colors: [Color.white, accent.opacity(0.45), secondaryAccent.opacity(0.50)],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    ),
                                    lineWidth: 1.0
                                )
                        } else {
                            tileShape
                                .fill(
                                    LinearGradient(
                                        stops: [
                                            .init(color: Color.white.opacity(0.14), location: 0),
                                            .init(color: accent.opacity(0.26), location: 0.28),
                                            .init(color: accent.opacity(0.12), location: 1)
                                        ],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )
                                )
                            tileShape
                                .strokeBorder(
                                    LinearGradient(
                                        stops: [
                                            .init(color: secondaryAccent.opacity(0.55), location: 0),
                                            .init(color: accent.opacity(0.58), location: 0.35),
                                            .init(color: accent.opacity(0.22), location: 1)
                                        ],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    ),
                                    lineWidth: 0.9
                                )
                        }
                        Capsule(style: .continuous)
                            .fill(accent.opacity(0.95))
                            .frame(width: 18, height: 2.2)
                            .shadow(color: accent.opacity(0.70), radius: 4, y: 0)
                            .padding(.bottom, 1.5)
                    }
                    .shadow(color: accent.opacity(theme.isLightSurface ? 0.20 : 0.24), radius: 7, y: 2)
                    .shadow(color: Color.black.opacity(theme.isLightSurface ? 0.10 : 0.35), radius: 4, y: 1.5)
                    .matchedGeometryEffect(id: "selection", in: selection)
                } else if isHovered {
                    tileShape
                        .fill(
                            theme.isLightSurface
                                ? Color.white.opacity(0.52)
                                : Color.white.opacity(0.09)
                        )
                        .overlay(
                            tileShape.strokeBorder(
                                theme.isLightSurface
                                    ? Color.white.opacity(0.8)
                                    : Color.white.opacity(0.16),
                                lineWidth: 0.7
                            )
                        )
                } else {
                    Color.clear
                }
            }
            .overlay(
                tileShape.strokeBorder(
                    isFocused ? accent.opacity(0.9) : .clear,
                    lineWidth: 2
                )
            )
            .contentShape(tileShape)
        }
        .buttonStyle(NotchTileButtonStyle(pressedScale: 0.95))
        .focused($isFocused)
        .onHover(perform: onHoverChange)
        .help(tab.title)
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Inline live-notch switcher

/// Appears automatically along the bottom of the expanded notch only when 2 or
/// more standing live activities run concurrently (e.g. Music + Agents + Buddy),
/// letting the user choose which one occupies the compact notch without opening
/// Settings.
private struct LivePeekSwitcherBar: View {
    let sources: [LivePeekSource]
    let activeSource: LivePeekSource?
    let pinnedSource: LivePeekSource?
    let agentNeedsAttention: Bool
    let mediaTint: Color
    let accent: Color
    let motion: Motion.Speed
    let onSelect: (LivePeekSource?) -> Void

    @Environment(\.notchTheme) private var theme
    @Namespace private var activePill
    @State private var isHoveringAuto = false

    private var trayShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: theme.cardStyle.tabTrayRadius, style: .continuous)
    }

    private var activeTint: Color {
        guard let activeSource else { return accent }
        return tint(for: activeSource)
    }

    var body: some View {
        HStack(spacing: 6) {
            HStack(spacing: 5) {
                Circle()
                    .fill(activeTint)
                    .frame(width: 5, height: 5)
                    .shadow(color: activeTint.opacity(0.8), radius: 3)

                Text("Notch")
                    .font(.system(size: Theme.TextSize.caption, weight: .semibold))
                    .foregroundStyle(Theme.tertiaryText)
            }
            .padding(.leading, 4)
            .fixedSize()
            .help("Choose which live activity appears in the compact notch")

            ScrollingStack(axis: .horizontal, spacing: 4) {
                ForEach(sources) { source in
                    LivePeekSourcePill(
                        source: source,
                        isActive: activeSource == source,
                        isPinned: pinnedSource == source,
                        needsAttention: source == .agent && agentNeedsAttention,
                        tint: tint(for: source),
                        namespace: activePill
                    ) {
                        onSelect(source)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                onSelect(nil)
            } label: {
                Text("Auto")
                    .font(.system(size: Theme.TextSize.micro, weight: .semibold))
                    .foregroundStyle(
                        pinnedSource == nil
                            ? Theme.tertiaryText
                            : (isHoveringAuto ? Theme.primaryText : Theme.secondaryText)
                    )
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3.5)
                    .background(
                        Capsule(style: .continuous)
                            .fill(
                                pinnedSource == nil
                                    ? theme.controlFill.opacity(0.65)
                                    : (isHoveringAuto ? theme.controlFillHover : theme.controlFill)
                            )
                    )
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(theme.controlStroke, lineWidth: 0.7)
                    )
            }
            .buttonStyle(NotchTileButtonStyle(pressedScale: 0.94))
            .disabled(pinnedSource == nil)
            .fixedSize()
            .onHover { isHoveringAuto = $0 }
            .animation(Motion.hover, value: isHoveringAuto)
            .help(
                pinnedSource == nil
                    ? "Automatic notch priority active"
                    : "Return to automatic notch priority"
            )
            .accessibilityLabel(
                pinnedSource == nil
                    ? "Automatic notch priority active"
                    : "Reset active notch to Automatic"
            )
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 3.5)
        .frame(maxWidth: .infinity)
        .background(
            trayShape.fill(
                theme.isLightSurface
                    ? LinearGradient(
                        stops: [
                            .init(color: theme.palette.tabTrayTint.color.opacity(0.28), location: 0),
                            .init(color: Color.white.opacity(0.56), location: 1)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    : LinearGradient(
                        stops: [
                            .init(color: theme.palette.tabTrayTint.color.opacity(0.50), location: 0),
                            .init(color: Color.white.opacity(0.03), location: 0.52),
                            .init(color: Color.white.opacity(0.05), location: 1)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
            )
        )
        .overlay(
            trayShape.strokeBorder(theme.controlStroke, lineWidth: 0.75)
        )
        .animation(Motion.tabPill(motion), value: activeSource)
        .animation(Motion.tabPill(motion), value: pinnedSource)
    }

    private func tint(for source: LivePeekSource) -> Color {
        switch source {
        case .media: return mediaTint
        case .agent: return agentNeedsAttention ? Theme.attention : accent
        case .focus: return accent
        case .meeting: return Color(red: 0.29, green: 0.62, blue: 0.98)
        case .buddy: return Color(red: 0.34, green: 0.80, blue: 0.56)
        case .live: return accent
        }
    }
}

private struct LivePeekSourcePill: View {
    let source: LivePeekSource
    let isActive: Bool
    let isPinned: Bool
    let needsAttention: Bool
    let tint: Color
    let namespace: Namespace.ID
    let action: () -> Void

    @Environment(\.notchTheme) private var theme
    @State private var isHovering = false
    private var pillShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: max(theme.cardStyle.tabTileRadius - 1, 4), style: .continuous)
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                SymbolIcon(name: source.systemImage, size: 8.5, weight: .semibold)
                    .foregroundStyle(isActive || needsAttention ? tint : Theme.secondaryText)
                    .frame(width: 11, height: 11)

                Text(source.title)
                    .font(.system(
                        size: Theme.TextSize.caption,
                        weight: isActive ? .semibold : .medium
                    ))
                    .foregroundStyle(
                        isActive ? Theme.primaryText : (isHovering ? Theme.primaryText : Theme.secondaryText)
                    )
                    .lineLimit(1)
                    .fixedSize()

                if isPinned {
                    Image(systemName: "pin.fill")
                        .font(.system(size: 7, weight: .bold))
                        .foregroundStyle(tint)
                        .transition(.scale.combined(with: .opacity))
                } else if needsAttention && !isActive {
                    Circle()
                        .fill(Theme.attention)
                        .frame(width: 4, height: 4)
                        .shadow(color: Theme.attention.opacity(0.8), radius: 2.5)
                }
            }
            .padding(.horizontal, 8)
            .frame(height: 22)
            .background {
                if isActive {
                    pillShape
                        .fill(
                            LinearGradient(
                                stops: [
                                    .init(color: Color.white.opacity(0.13), location: 0),
                                    .init(color: tint.opacity(0.24), location: 0.3),
                                    .init(color: tint.opacity(0.11), location: 1)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .overlay(
                            pillShape.strokeBorder(
                                LinearGradient(
                                    colors: [Color.white.opacity(0.32), tint.opacity(0.45)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: 0.75
                            )
                        )
                        .shadow(color: tint.opacity(0.18), radius: 5, y: 1)
                        .matchedGeometryEffect(id: "livePeekActive", in: namespace)
                } else {
                    pillShape
                        .fill(Color.white.opacity(isHovering ? 0.10 : 0.035))
                        .overlay(
                            pillShape.strokeBorder(
                                Color.white.opacity(isHovering ? 0.16 : 0.06),
                                lineWidth: 0.6
                            )
                        )
                }
            }
            .contentShape(pillShape)
            .animation(Motion.hover, value: isHovering)
        }
        .buttonStyle(NotchTileButtonStyle(pressedScale: 0.95))
        .onHover { isHovering = $0 }
        .help(
            isPinned
                ? "\(source.title) is pinned in the compact notch until it ends"
                : "Show \(source.title) in the compact notch"
        )
        .accessibilityLabel("Show \(source.title) in compact notch")
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }
}

/// Offers its content at most `maximum` points of height and then takes the
/// content's own height, so a short widget stays short.
///
/// Not `.frame(maxHeight:)`: a flexible frame grows to its maximum whenever it
/// is offered more, which inside a panel measured from its content meant every
/// list tab was exactly as tall as its cap however little it held.
private struct HeightCap: Layout {
    var maximum: CGFloat?

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let content = subviews.first else { return .zero }
        return content.sizeThatFits(capped(proposal))
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) {
        subviews.first?.place(
            at: bounds.origin,
            anchor: .topLeading,
            proposal: ProposedViewSize(width: bounds.width, height: bounds.height)
        )
    }

    private func capped(_ proposal: ProposedViewSize) -> ProposedViewSize {
        guard let maximum else { return proposal }
        var capped = proposal
        capped.height = min(proposal.height ?? maximum, maximum)
        return capped
    }
}
