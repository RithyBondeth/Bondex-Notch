import SwiftUI
import UniformTypeIdentifiers

/// Root of the panel. Draws the silhouette at the size the current state calls
/// for and swaps the content inside it.
///
/// The layout is deliberately arranged so that **nothing inside the panel is
/// re-laid-out while the panel is springing open**. Each state's content is built
/// at its own fixed size and the animating `NotchShape` is used as a *mask* over
/// it, so a frame of the animation costs one path and one composite rather than a
/// full layout pass through every widget, scroll view and text run. Animating the
/// content's own `.frame` instead — the obvious way to write this — makes SwiftUI
/// re-measure the entire subtree 120 times a second, which is what a dropped
/// frame in a notch panel looks like.
struct NotchRootView: View {

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @ObservedObject var environment: AppEnvironment
    @ObservedObject private var notch: NotchViewModel
    @ObservedObject private var settings: SettingsStore
    @ObservedObject private var nowPlaying: NowPlayingService

    /// `ImageRenderer` cannot rasterise `.onDrop`, and substitutes a yellow
    /// placeholder for the whole subtree. The offscreen preview tool sets this to
    /// drop the modifier; it is always false in the running app.
    private let isRenderingOffscreen: Bool

    init(environment: AppEnvironment, isRenderingOffscreen: Bool = false) {
        self.environment = environment
        self.notch = environment.notch
        self.settings = environment.settings
        self.nowPlaying = environment.nowPlaying
        self.isRenderingOffscreen = isRenderingOffscreen
    }

    private var accent: Color { settings.effectiveAccentColor }
    private var resolvedTheme: Theme.Resolved { settings.effectiveTheme }
    private var themeStyle: Theme.Style { resolvedTheme.style }
    private var themeSecondaryTint: Color? {
        themeStyle == .obsidian ? nil : resolvedTheme.secondaryAccent
    }
    private var geometry: NotchGeometry { notch.geometry }
    private var state: NotchState { notch.state }
    private var isFloatingCapsule: Bool { geometry.isFloatingCapsule }
    private var isGlassStyle: Bool {
        settings.effectivePanelStyle == .glass
            && !NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
    }

    /// Ambient colour driving the subtle glow below the hardware notch:
    /// warm amber when an agent needs attention, album-art hue on the default
    /// Obsidian Pro theme while music plays, otherwise the active theme accent.
    private var ambientAccent: Color {
        if notch.attentionAgentCount > 0 && settings.preferences.agentActivityEnabled {
            return Theme.attention
        }
        if themeStyle == .obsidian,
           let track = nowPlaying.nowPlaying,
           track.isPlaying,
           let artwork = track.artwork,
           !state.isExpanded || notch.tab == .home || notch.tab == .music {
            return ArtworkColor.ambientColor(for: artwork, fallback: accent)
        }
        return accent
    }

    /// Luminous wing accent for the active peek strip.
    private var peekGlowAccent: Color {
        switch notch.peekContent {
        case .systemHUD:
            if let hud = notch.systemHUD {
                return Theme.systemHUDTint(for: hud)
            }
            return accent
        case .banner:
            return notch.banner?.tint ?? accent
        case .agent:
            return hasAttention ? Theme.attention : accent
        case .meeting:
            return Color(red: 0.29, green: 0.62, blue: 0.98)
        case .buddy:
            return Color(red: 0.34, green: 0.80, blue: 0.56)
        case .focus, .live, .privacy:
            return accent
        case .media:
            if let artwork = nowPlaying.nowPlaying?.artwork {
                return ArtworkColor.ambientColor(for: artwork, fallback: accent)
            }
            return accent
        }
    }

    private var hasAttention: Bool {
        notch.attentionAgentCount > 0 && settings.preferences.agentActivityEnabled
    }

    /// The size the silhouette is animating towards. For the expanded panel this
    /// is measured from the content rather than fixed, so the panel is only as
    /// tall as what it is showing.
    private var contentSize: CGSize { notch.contentSize }

    /// Constant box every state's content is composed inside, so the content
    /// layer's own layout never depends on the animating size.
    private var canvasSize: CGSize { geometry.contentSize(for: .expanded) }

    private var bottomRadius: CGFloat {
        if isFloatingCapsule {
            switch state {
            case .collapsed, .peek:
                return contentSize.height / 2
            case .expanded:
                return CGFloat(min(max(settings.preferences.bottomCornerRadius, 14), 38))
            }
        }
        switch state {
        case .collapsed: return Theme.collapsedBottomRadius
        case .peek: return Theme.peekBottomRadius
        case .expanded: return CGFloat(min(max(settings.preferences.bottomCornerRadius, 10), 38))
        }
    }

    /// On a real notch the collapsed panel must be invisible — the hardware is
    /// already black, and drawing fillets there would show two dark tabs sticking
    /// into the menu bar.
    private var silhouetteOpacity: Double {
        (state == .collapsed && geometry.hasHardwareNotch) ? 0 : 1
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                silhouette
                contentLayer
            }
            // The interactive area follows the silhouette, not the constant
            // canvas, so the transparent margins stay click-through.
            .frame(width: contentSize.width, height: contentSize.height, alignment: .top)
            .padding(.top, geometry.topInset)
            .contentShape(Rectangle())
            // Opens the notch, or latches the open panel. Never closes it: on
            // the expanded panel this catches every click that misses a
            // control, and closing on those shut the panel under the pointer.
            .onTapGesture { notch.panelTapped() }
            .modifier(NotchContextMenuModifier(environment: environment, isDisabled: isRenderingOffscreen))
            .modifier(ShelfDropModifier(environment: environment, isDisabled: isRenderingOffscreen))

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .environment(\.notchTheme, resolvedTheme)
        .environment(\.colorScheme, resolvedTheme.colorScheme)
        .fontDesign(resolvedTheme.fontDesign)
    }

    // MARK: Silhouette

    /// The panel body. Only a shape and its shadow, so it is cheap to animate.
    private var silhouette: some View {
        // Immediate tactile response while dwelling over a peek strip before
        // hoverDelay opens the full panel.
        let hoverScale: CGFloat = (!state.isExpanded && state == .peek && notch.isHoveringTrigger && !reduceMotion)
            ? 1.015
            : 1.0
        let shadowIntensity = min(max(settings.preferences.shadowStrength, 0), 1)
        let shadowOpacity: Double = state.isExpanded
            ? 0.58 * shadowIntensity
            : (isFloatingCapsule ? 0.44 * shadowIntensity : 0)
        let shadowRadius: CGFloat = state.isExpanded ? 24 : (isFloatingCapsule ? 14 : 0)
        let shadowY: CGFloat = state.isExpanded ? 11 : (isFloatingCapsule ? 6 : 0)

        // One fill for every state: swapping shape styles mid-transition would
        // snap rather than interpolate, and the gradient is subtle enough that a
        // 38pt peek strip just reads as having a defined bottom edge.
        return ZStack {
            if isGlassStyle && !isRenderingOffscreen {
                PanelGlassBackdrop(isLightSurface: resolvedTheme.isLightSurface)
                    .clipShape(shape)
            }
            shape
                .fill(Theme.panelFill(
                    style: settings.effectivePanelStyle,
                    accent: ambientAccent,
                    opacity: settings.preferences.panelOpacity,
                    theme: themeStyle,
                    isFloating: isFloatingCapsule
                ))
        }
        .overlay {
            if state.isExpanded {
                shape
                    .fill(Theme.panelGlow(
                        accent: ambientAccent,
                        secondary: themeSecondaryTint,
                        isLightSurface: resolvedTheme.isLightSurface
                    ))
                    .opacity(settings.effectivePanelStyle == .black && themeStyle == .obsidian ? 0.65 : 1)
                    .animation(Motion.ambient, value: ambientAccent)
            } else if state == .peek {
                // On Classic Dark, keep neutral/privacy peek strips pure jet-black
                // so the wings melt invisibly into the physical hardware notch.
                let suppressesNeutralPeekHaze = themeStyle == .obsidian
                    && settings.effectiveAccent == .graphite
                    && (notch.peekContent == .privacy || notch.peekContent == .focus || notch.peekContent == .live)
                if !suppressesNeutralPeekHaze {
                    shape
                        .fill(Theme.peekAmbientGlow(accent: peekGlowAccent, secondary: themeSecondaryTint))
                        .opacity(settings.effectivePanelStyle == .black && themeStyle == .obsidian ? 0.55 : 0.92)
                        .animation(Motion.ambient, value: peekGlowAccent)
                }
            }
        }
        .overlay {
            if isGlassStyle {
                shape
                    .fill(Theme.panelSpecularSheen(
                        accent: ambientAccent,
                        secondary: themeSecondaryTint,
                        isFloating: isFloatingCapsule,
                        isLightSurface: resolvedTheme.isLightSurface
                    ))
                    .allowsHitTesting(false)
            }
        }
        .overlay {
            if resolvedTheme.motif != .none,
               state != .collapsed,
               !NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency {
                NotchThemeDecorationOverlay(
                    motif: resolvedTheme.motif,
                    primary: ambientAccent,
                    secondary: resolvedTheme.secondaryAccent,
                    isExpanded: state.isExpanded,
                    isFloating: isFloatingCapsule,
                    flareInset: flareRadius,
                    cornerRadius: bottomRadius
                )
                .clipShape(shape)
                .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .top) {
            if geometry.hasHardwareNotch,
               themeStyle != .obsidian,
               state != .collapsed {
                NotchCameraCutoutFrame(
                    notchSize: geometry.notchSize,
                    theme: resolvedTheme
                )
            }
        }
        .overlay(
            shape.stroke(
                strokeStyle,
                lineWidth: notch.isDropTargeted
                    ? 1.7
                    : (notch.isHoveringTrigger && !state.isExpanded ? 1.35 : (hasAttention ? 1.25 : (themeStyle != .obsidian || isGlassStyle || isFloatingCapsule ? 1.2 : 1)))
            )
        )
        .frame(width: silhouetteWidth, height: contentSize.height)
        .scaleEffect(hoverScale, anchor: .top)
        .shadow(
            color: (resolvedTheme.isLightSurface ? resolvedTheme.primaryInk : Color.black)
                .opacity(resolvedTheme.isLightSurface ? shadowOpacity * 0.48 : shadowOpacity),
            radius: shadowRadius,
            y: shadowY
        )
        .opacity(silhouetteOpacity)
        .animation(Motion.hover, value: notch.isHoveringTrigger)
        .animation(Motion.ambient, value: hasAttention)
    }

    private var shape: NotchShape {
        NotchShape(
            flareRadius: flareRadius,
            bottomRadius: bottomRadius,
            isFloatingCapsule: isFloatingCapsule
        )
    }

    /// The fillets are drawn outside the body, so the shape is wider than the
    /// content by one flare on each side. Floating capsules have no concave
    /// bezel flare.
    private var flareRadius: CGFloat {
        guard !isFloatingCapsule else { return 0 }
        return CGFloat(min(max(settings.preferences.flareRadius, 5), 20))
    }

    private var silhouetteWidth: CGFloat { contentSize.width + flareRadius * 2 }

    private var strokeStyle: AnyShapeStyle {
        if notch.isDropTargeted {
            return AnyShapeStyle(accent.opacity(0.9))
        }
        if !state.isExpanded, let hud = notch.systemHUD {
            let hudTint = Theme.systemHUDTint(for: hud)
            return Theme.panelRim(
                strength: max(settings.preferences.rimStrength, 0.92),
                tint: hudTint,
                secondaryTint: themeSecondaryTint,
                isFloating: isFloatingCapsule,
                isGlass: isGlassStyle,
                isLightSurface: resolvedTheme.isLightSurface
            )
        }
        if !state.isExpanded, notch.isHoveringTrigger {
            return Theme.panelRim(
                strength: max(settings.preferences.rimStrength, 0.96),
                tint: ambientAccent,
                secondaryTint: themeSecondaryTint,
                isFloating: isFloatingCapsule,
                isGlass: isGlassStyle,
                isLightSurface: resolvedTheme.isLightSurface
            )
        }
        let rimTint: Color? = hasAttention
            ? Theme.attention
            : (state.isExpanded || state == .peek ? ambientAccent : nil)
        let rimSecondary: Color? = hasAttention ? Theme.attention : themeSecondaryTint
        return Theme.panelRim(
            strength: hasAttention ? max(settings.preferences.rimStrength, 0.85) : settings.preferences.rimStrength,
            tint: rimTint,
            secondaryTint: rimSecondary,
            isFloating: isFloatingCapsule,
            isGlass: isGlassStyle,
            isLightSurface: resolvedTheme.isLightSurface
        )
    }

    // MARK: Content

    /// Every state's content, composed inside a constant-size box and revealed by
    /// a mask in the shape of the panel. Because the box never changes size, the
    /// widgets inside it are measured once instead of once per animation frame.
    private var contentLayer: some View {
        ZStack(alignment: .top) {
            content
        }
        .frame(width: canvasSize.width, height: canvasSize.height, alignment: .top)
        // Compose the whole layer once, then mask the result. Without this
        // SwiftUI is free to push the mask down into each child and apply it
        // separately.
        .compositingGroup()
        .mask(
            shape
                .frame(width: silhouetteWidth, height: contentSize.height)
                .frame(width: canvasSize.width, height: canvasSize.height, alignment: .top)
        )
        // A mask only hides; the collapsed panel must not keep swallowing clicks
        // meant for the app underneath.
        .allowsHitTesting(state.isExpanded)
    }

    /// Each state's content at its own fixed size, with the crossfade running on
    /// the shorter `content` curve so text is not still settling after the frame
    /// has arrived.
    @ViewBuilder
    private var content: some View {
        switch state {
        case .collapsed:
            Color.clear
        case .peek:
            PeekView(environment: environment)
                // The peek has two widths — narrow for playback, wider for a
                // banner's text — and its strips are pinned either side of the
                // notch, so the content has to be laid out at whichever is
                // current or the artwork ends up under the mask.
                .frame(width: contentSize.width, height: contentSize.height)
                .transition(peekTransition)
        case .expanded:
            // Fixed width, natural height: the height is the measurement the panel
            // sizes itself from, so it must not be dictated here. Top-aligned in
            // the canvas so the content does not shift as the height settles.
            ExpandedView(environment: environment)
                .frame(width: contentSize.width)
                .frame(maxHeight: canvasSize.height, alignment: .top)
                .onPreferenceChange(ExpandedHeightKey.self) { height in
                    notch.setMeasuredExpandedHeight(height)
                }
                .transition(expandedTransition)
        }
    }

    private var peekTransition: AnyTransition {
        let transition: AnyTransition = reduceMotion
            ? .opacity
            : .opacity.combined(with: .scale(scale: 0.92, anchor: .top))
        return transition.animation(Motion.content(settings.motion))
    }

    private var expandedTransition: AnyTransition {
        let transition: AnyTransition = reduceMotion
            ? .opacity
            : .opacity
                .combined(with: .scale(scale: 0.96, anchor: .top))
                .combined(with: .offset(y: -8))
        return transition.animation(Motion.content(settings.motion))
    }
}

/// True behind-window frosted vibrancy used for the Liquid Glass panel style,
/// adapting its material and appearance polarity to both dark and bright/pastel
/// Theme Styles.
private struct PanelGlassBackdrop: NSViewRepresentable {
    var isLightSurface: Bool = false

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        apply(to: view)
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        apply(to: nsView)
    }

    private func apply(to view: NSVisualEffectView) {
        let desiredMaterial: NSVisualEffectView.Material = isLightSurface ? .popover : .hudWindow
        let desiredAppearance = NSAppearance(named: isLightSurface ? .aqua : .darkAqua)
        if view.material != desiredMaterial { view.material = desiredMaterial }
        if view.blendingMode != .behindWindow { view.blendingMode = .behindWindow }
        if view.state != .active { view.state = .active }
        if view.appearance?.name != desiredAppearance?.name { view.appearance = desiredAppearance }
        view.isEmphasized = true
    }
}

private struct NotchContextMenuModifier: ViewModifier {
    @ObservedObject var environment: AppEnvironment
    let isDisabled: Bool

    func body(content: Content) -> some View {
        if isDisabled {
            content
        } else {
            content.contextMenu {
                if environment.notch.state.isExpanded {
                    Button {
                        environment.notch.toggleLockOpen()
                    } label: {
                        Label(
                            environment.notch.isLockedOpen ? "Unpin Panel" : "Keep Panel Open",
                            systemImage: environment.notch.isLockedOpen ? "pin.slash" : "pin"
                        )
                    }

                    Button {
                        environment.presentCommandPalette()
                    } label: {
                        Label("Command Palette…", systemImage: "magnifyingglass")
                    }

                    Menu {
                        ForEach(environment.availableTabs) { tab in
                            Button {
                                withAnimation(Motion.tabPill(environment.settings.motion)) {
                                    environment.notch.tab = tab
                                }
                            } label: {
                                Label(tab.title, systemImage: tab.systemImage)
                            }
                        }
                    } label: {
                        Label("Switch Tab", systemImage: "square.grid.2x2")
                    }

                    Divider()
                } else {
                    Button {
                        environment.notch.setPinned(true)
                        environment.notch.expand()
                    } label: {
                        Label("Open Notch Panel", systemImage: "chevron.down")
                    }
                    Divider()
                }

                Menu {
                    ForEach(Theme.StyleCategory.allCases) { category in
                        Section(category.displayName) {
                            ForEach(Theme.Style.allCases.filter { $0.category == category }) { style in
                                Button {
                                    Haptics.alignment()
                                    withAnimation(Motion.ambient) {
                                        environment.settings.applyThemeStyle(style)
                                    }
                                } label: {
                                    let isActive = environment.settings.effectiveThemeStyle == style
                                    Label(
                                        isActive ? "\(style.displayName) ✓" : style.displayName,
                                        systemImage: style.systemImage
                                    )
                                }
                            }
                        }
                    }
                } label: {
                    Label("Theme Style", systemImage: "paintbrush.pointed")
                }

                Button {
                    environment.notch.collapse()
                    environment.requestSettingsPage?(.general)
                } label: {
                    Label("Settings…", systemImage: "gearshape")
                }

                if environment.notch.state.isExpanded {
                    Divider()
                    Button {
                        environment.notch.collapse()
                    } label: {
                        Label("Close Panel", systemImage: "chevron.up")
                    }
                }
            }
        }
    }
}

private struct ShelfDropModifier: ViewModifier {
    let environment: AppEnvironment
    let isDisabled: Bool

    func body(content: Content) -> some View {
        if isDisabled {
            content
        } else {
            content.onDrop(
                of: ShelfService.acceptedDropTypes,
                delegate: ShelfDropDelegate(environment: environment)
            )
        }
    }
}

/// Drop handling for the shelf, at the panel level so a drag anywhere over the
/// notch opens it.
private struct ShelfDropDelegate: DropDelegate {

    let environment: AppEnvironment

    func dropEntered(info: DropInfo) {
        MainActor.assumeIsolated { environment.notch.dragEntered() }
    }

    func dropExited(info: DropInfo) {
        MainActor.assumeIsolated { environment.notch.dragExited() }
    }

    func validateDrop(info: DropInfo) -> Bool {
        info.hasItemsConforming(to: ShelfService.acceptedDropTypes)
    }

    func performDrop(info: DropInfo) -> Bool {
        let providers = info.itemProviders(for: ShelfService.acceptedDropTypes)
        guard !providers.isEmpty else { return false }

        return MainActor.assumeIsolated {
            environment.notch.isDropTargeted = false

            guard environment.settings.preferences.shelfEnabled else { return false }

            Task { @MainActor in
                let payloads = await environment.shelf.resolvePayloads(providers: providers)
                guard !payloads.isEmpty else {
                    Log.shelf.error("Drop had supported types but no usable file, link, image, or text data")
                    environment.notch.dragExited()
                    return
                }
                environment.shelf.add(payloads: payloads)
                Haptics.alignment()
                environment.notch.tab = .shelf
                environment.notch.expand()
                environment.notch.setPinned(true)
            }
            return true
        }
    }
}
