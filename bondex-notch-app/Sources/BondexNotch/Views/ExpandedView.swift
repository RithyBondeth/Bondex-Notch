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
                }
            }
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
        let trayShape = RoundedRectangle(cornerRadius: 11, style: .continuous)

        return HStack(spacing: isDense ? 2 : 3) {
            ForEach(tabs) { tab in
                TabTile(
                    tab: tab,
                    isSelected: notch.tab == tab,
                    isHovered: hoveredTab == tab && notch.tab != tab,
                    isDense: isDense,
                    accent: accent,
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
            // Recessed dark-glass channel: deeper shadow lip along the top
            // edge, soft specular floor below so the sliding selector tile
            // reads as floating smoothly inside a milled groove.
            trayShape
                .fill(
                    LinearGradient(
                        stops: [
                            .init(color: Color.black.opacity(0.46), location: 0),
                            .init(color: Color.white.opacity(0.028), location: 0.48),
                            .init(color: Color.white.opacity(0.055), location: 1)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
        }
        .overlay(
            trayShape.strokeBorder(
                LinearGradient(
                    stops: [
                        .init(color: Color.white.opacity(0.05), location: 0),
                        .init(color: Color.white.opacity(0.08), location: 0.55),
                        .init(color: Color.white.opacity(0.16), location: 1)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                lineWidth: 0.75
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
    let liveIndicatorTint: Color?
    let selection: Namespace.ID
    let onHoverChange: (Bool) -> Void
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var isFocused: Bool

    private var showsLabel: Bool { isSelected || isHovered }
    private let tileShape = RoundedRectangle(cornerRadius: 8, style: .continuous)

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
                    // Sliding frosted-glass selector tile with top catch-light
                    // and a subtle luminous accent bar anchored at the base.
                    ZStack(alignment: .bottom) {
                        tileShape
                            .fill(
                                LinearGradient(
                                    stops: [
                                        .init(color: Color.white.opacity(0.14), location: 0),
                                        .init(color: accent.opacity(0.22), location: 0.25),
                                        .init(color: accent.opacity(0.10), location: 1)
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                        tileShape
                            .strokeBorder(
                                LinearGradient(
                                    stops: [
                                        .init(color: Color.white.opacity(0.36), location: 0),
                                        .init(color: accent.opacity(0.46), location: 0.35),
                                        .init(color: accent.opacity(0.18), location: 1)
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: 0.8
                            )
                        Capsule(style: .continuous)
                            .fill(accent.opacity(0.9))
                            .frame(width: 16, height: 2)
                            .shadow(color: accent.opacity(0.75), radius: 4, y: 0)
                            .padding(.bottom, 1.5)
                    }
                    .shadow(color: accent.opacity(0.18), radius: 8, y: 2)
                    .shadow(color: Color.black.opacity(0.35), radius: 4, y: 1.5)
                    .matchedGeometryEffect(id: "selection", in: selection)
                } else if isHovered {
                    tileShape
                        .fill(
                            LinearGradient(
                                colors: [Color.white.opacity(0.115), Color.white.opacity(0.05)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .overlay(
                            tileShape.strokeBorder(
                                LinearGradient(
                                    colors: [Color.white.opacity(0.20), Color.white.opacity(0.06)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: 0.65
                            )
                        )
                } else {
                    Color.clear
                }
            }
            .overlay(
                tileShape.strokeBorder(
                    isFocused ? Color.white.opacity(0.9) : .clear,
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
