import SwiftUI

enum AppearancePreviewMode: String, CaseIterable, Identifiable {
    case expanded
    case peek
    case buddy

    var id: String { rawValue }

    var title: String {
        switch self {
        case .expanded: return "Expanded"
        case .peek: return "Peek"
        case .buddy: return "Buddy"
        }
    }
}

/// Interactive category-filtered gallery of curated full-notch Theme Styles.
struct ThemeStyleGallery: View {
    @ObservedObject var settings: SettingsStore
    @State private var selectedCategory: Theme.StyleCategory?

    private var visibleStyles: [Theme.Style] {
        guard let selectedCategory else { return Theme.Style.allCases }
        return Theme.Style.allCases.filter { $0.category == selectedCategory }
    }

    private let columns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            categoryFilterBar

            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(visibleStyles) { style in
                    ThemeStyleCard(
                        style: style,
                        isSelected: settings.preferences.themeStyle == style,
                        decorationsEnabled: settings.preferences.themeDecorationsEnabled
                    ) {
                        Haptics.alignment()
                        withAnimation(Motion.content(settings.motion)) {
                            settings.applyThemeStyle(style)
                        }
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }

    private var categoryFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 5) {
                ThemeCategoryChip(
                    title: "All",
                    systemImage: "square.grid.2x2.fill",
                    isSelected: selectedCategory == nil,
                    accent: settings.effectiveAccentColor
                ) {
                    withAnimation(Motion.hover) { selectedCategory = nil }
                }

                ForEach(Theme.StyleCategory.allCases) { category in
                    ThemeCategoryChip(
                        title: category.displayName,
                        systemImage: category.systemImage,
                        isSelected: selectedCategory == category,
                        accent: settings.effectiveAccentColor
                    ) {
                        withAnimation(Motion.hover) { selectedCategory = category }
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }
}

private struct ThemeCategoryChip: View {
    let title: String
    let systemImage: String
    let isSelected: Bool
    let accent: Color
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: systemImage)
                    .font(.system(size: 9, weight: .semibold))
                Text(title)
                    .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium))
            }
            .foregroundStyle(isSelected ? Color.white : Color.secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background {
                Capsule(style: .continuous)
                    .fill(
                        isSelected
                            ? accent.opacity(0.28)
                            : Color.white.opacity(isHovering ? 0.09 : 0.045)
                    )
            }
            .overlay {
                Capsule(style: .continuous)
                    .strokeBorder(
                        isSelected ? accent.opacity(0.75) : Color.white.opacity(0.10),
                        lineWidth: 0.85
                    )
            }
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
    }
}

private struct ThemeStyleCard: View {
    let style: Theme.Style
    let isSelected: Bool
    let decorationsEnabled: Bool
    let action: () -> Void

    @State private var isHovering = false

    private var accent: Color { style.defaultAccentColor }
    private var secondary: Color { style.secondaryAccentColor }
    private var resolved: Theme.Resolved {
        Theme.Resolved(style: style, accent: accent, decorationsEnabled: decorationsEnabled)
    }
    private var cardShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                miniStage
                metadataRow
            }
            .padding(9)
            .background {
                cardShape.fill(
                    LinearGradient(
                        stops: [
                            .init(color: Color.white.opacity(isSelected ? 0.09 : 0.045), location: 0),
                            .init(color: Color(white: 0.075).opacity(0.92), location: 1)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            }
            .overlay {
                cardShape.strokeBorder(
                    LinearGradient(
                        colors: isSelected
                            ? [accent.opacity(0.95), secondary.opacity(0.85)]
                            : [
                                Color.white.opacity(isHovering ? 0.24 : 0.11),
                                secondary.opacity(isHovering ? 0.26 : 0.10)
                            ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: isSelected ? 1.6 : 0.85
                )
            }
            .shadow(
                color: isSelected ? accent.opacity(0.26) : Color.black.opacity(0.22),
                radius: isSelected ? 10 : 5,
                y: 3
            )
            .contentShape(cardShape)
        }
        .buttonStyle(NotchTileButtonStyle(pressedScale: 0.98))
        .onHover { isHovering = $0 }
        .accessibilityLabel("\(style.displayName) theme")
        .accessibilityValue(isSelected ? "Selected" : style.tagline)
    }

    /// Miniature full-notch showcase displaying the actual surface polarity,
    /// camera cutout bezel, texture/motif, tab bar, and custom card geometry.
    private var miniStage: some View {
        let flare = CGFloat(style.defaultFlareRadius) * 0.42
        let shape = NotchShape(
            flareRadius: flare,
            bottomRadius: CGFloat(style.defaultBottomCornerRadius) * 0.45,
            isFloatingCapsule: false
        )
        let secondaryRim: Color? = style == .obsidian ? nil : secondary
        let isGlass = style.defaultPanelStyle == .glass
        let miniCardShape = NotchCardShape(style: style.cardStyle)
        let ink = style.palette.primaryInk.color

        return ZStack(alignment: .top) {
            // Miniature desktop wallpaper behind the notch.
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.12, green: 0.14, blue: 0.21),
                            Color(red: 0.08, green: 0.09, blue: 0.15)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay {
                    RadialGradient(
                        colors: [accent.opacity(0.26), .clear],
                        center: .bottomLeading,
                        startRadius: 2,
                        endRadius: 95
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }

            // Full themed notch silhouette.
            ZStack(alignment: .top) {
                shape
                    .fill(Theme.panelFill(
                        style: style.defaultPanelStyle,
                        accent: accent,
                        opacity: 1,
                        theme: style,
                        isFloating: false
                    ))
                    .overlay {
                        shape.fill(Theme.panelGlow(
                            accent: accent,
                            secondary: secondaryRim,
                            isLightSurface: style.isLightSurface
                        ))
                    }
                    .overlay {
                        if decorationsEnabled && style.motif != .none {
                            NotchThemeDecorationOverlay(
                                motif: style.motif,
                                primary: accent,
                                secondary: secondary,
                                isExpanded: true,
                                isFloating: false,
                                flareInset: flare,
                                cornerRadius: CGFloat(style.defaultBottomCornerRadius) * 0.45,
                                isAnimated: false
                            )
                            .clipShape(shape)
                        }
                    }
                    .overlay(alignment: .top) {
                        if style != .obsidian {
                            NotchCameraCutoutFrame(
                                notchSize: CGSize(width: 44, height: 9),
                                theme: resolved
                            )
                        }
                    }
                    .overlay {
                        shape.stroke(
                            Theme.panelRim(
                                strength: 1.0,
                                tint: accent,
                                secondaryTint: secondaryRim,
                                isFloating: false,
                                isGlass: isGlass,
                                isLightSurface: style.isLightSurface
                            ),
                            lineWidth: 1.15
                        )
                    }
                    .frame(width: 174, height: 58)
                    .shadow(color: .black.opacity(0.42), radius: 7, y: 3)

                // Miniature tab strip + custom-shaped media card inside the notch.
                VStack(spacing: 4) {
                    // Tab bar strip
                    HStack(spacing: 3) {
                        RoundedRectangle(cornerRadius: max(style.cardStyle.tabTileRadius * 0.38, 2), style: .continuous)
                            .fill(style.isLightSurface ? Color.white.opacity(0.95) : accent.opacity(0.32))
                            .overlay(
                                RoundedRectangle(cornerRadius: max(style.cardStyle.tabTileRadius * 0.38, 2), style: .continuous)
                                    .strokeBorder(accent.opacity(0.75), lineWidth: 0.6)
                            )
                            .frame(width: 34, height: 7)
                        ForEach(0..<4, id: \.self) { _ in
                            Circle()
                                .fill(ink.opacity(0.32))
                                .frame(width: 3.5, height: 3.5)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 4)
                    .frame(height: 11)
                    .background(
                        RoundedRectangle(cornerRadius: max(style.cardStyle.tabTrayRadius * 0.42, 3), style: .continuous)
                            .fill(style.isLightSurface ? Color.white.opacity(0.55) : Color.black.opacity(0.42))
                    )

                    // Mini custom-shaped card (chamfered / cyber / pearl gem / pillowy)
                    HStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [accent, secondary],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 15, height: 15)

                        VStack(alignment: .leading, spacing: 2.5) {
                            RoundedRectangle(cornerRadius: 1.5)
                                .fill(ink.opacity(0.84))
                                .frame(width: 52, height: 3.2)
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: [accent, secondary],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(width: 44, height: 2.2)
                        }

                        Spacer(minLength: 0)

                        Circle()
                            .fill(accent)
                            .frame(width: 11, height: 11)
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 5)
                    .background(
                        miniCardShape.fill(style.palette.cardElevated.color.opacity(0.95))
                    )
                    .overlay(
                        miniCardShape.strokeBorder(
                            (style.isLightSurface ? Color.white : secondary).opacity(style.isLightSurface ? 0.92 : 0.55),
                            lineWidth: 0.8
                        )
                    )
                }
                .padding(.horizontal, 14)
                .padding(.top, 12)
                .frame(width: 162)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 68)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.6)
        )
    }

    private var metadataRow: some View {
        // Dark Settings card chrome needs a bright readable tint for deep-ink
        // light-surface accents like Pixel Pocket's LCD forest green.
        let badgeTint: Color = style == .pixelPocket
            ? Color(red: 0.72, green: 0.88, blue: 0.46)
            : accent

        return HStack(alignment: .top, spacing: 6) {
            Image(systemName: style.systemImage)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(badgeTint)
                .frame(width: 18, height: 18)
                .background(Circle().fill(badgeTint.opacity(0.16)))

            VStack(alignment: .leading, spacing: 1.5) {
                HStack(spacing: 5) {
                    Text(style.displayName)
                        .font(.system(size: 12, weight: .semibold, design: style.fontDesign))
                        .foregroundStyle(Color.white)
                        .lineLimit(1)

                    if style == .obsidian {
                        Text("DEFAULT")
                            .font(.system(size: 7.5, weight: .bold))
                            .tracking(0.4)
                            .foregroundStyle(Color.white.opacity(0.85))
                            .padding(.horizontal, 4.5)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(Color.white.opacity(0.14)))
                    } else if let pixelBadge = style.pixelBadgeLabel {
                        HStack(spacing: 2.5) {
                            if style.isLightSurface {
                                Image(systemName: "sun.max.fill")
                                    .font(.system(size: 6.5, weight: .bold))
                            }
                            Text(pixelBadge)
                                .font(.system(size: 7.5, weight: .bold, design: .monospaced))
                                .tracking(0.35)
                        }
                        .foregroundStyle(badgeTint)
                        .padding(.horizontal, 4.5)
                        .padding(.vertical, 1)
                        .background(RoundedRectangle(cornerRadius: 2).fill(badgeTint.opacity(0.18)))
                    } else if style.isLightSurface {
                        Text("LIGHT")
                            .font(.system(size: 7.5, weight: .bold))
                            .tracking(0.4)
                            .foregroundStyle(badgeTint)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(badgeTint.opacity(0.16)))
                    }

                    Spacer(minLength: 4)

                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(badgeTint)
                    } else {
                        HStack(spacing: 3) {
                            Circle().fill(badgeTint).frame(width: 6, height: 6)
                            if style != .obsidian {
                                Circle().fill(secondary).frame(width: 6, height: 6)
                            }
                        }
                    }
                }

                Text(style.tagline)
                    .font(.system(size: 10))
                    .foregroundStyle(Color.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
