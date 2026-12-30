import AppKit
import SwiftUI

struct CustomShortcutsWidget: View {
    @ObservedObject var environment: AppEnvironment
    @ObservedObject private var settings: SettingsStore
    @ObservedObject private var service: CustomActionService
    @ObservedObject private var keepAwake: KeepAwakeService

    init(environment: AppEnvironment) {
        self.environment = environment
        self.settings = environment.settings
        self.service = environment.customActions
        self.keepAwake = environment.keepAwake
    }

    private var actions: [CustomAction] {
        Array(settings.preferences.customActions.prefix(8))
    }

    private var accent: Color { settings.effectiveAccentColor }
    private let columns = Array(
        repeating: GridItem(.flexible(), spacing: 7),
        count: 4
    )

    var body: some View {
        ZStack(alignment: .bottom) {
            if actions.isEmpty {
                VStack(spacing: 7) {
                    Image(systemName: "bolt.badge.plus")
                        .font(.system(size: 22, weight: .medium))
                        .foregroundStyle(accent)
                    Text("No custom shortcuts yet")
                        .font(.system(size: Theme.TextSize.title, weight: .semibold))
                    Text("Add apps, websites, Apple Shortcuts, or Keep Awake in Settings.")
                        .font(.system(size: Theme.TextSize.caption))
                        .foregroundStyle(Theme.secondaryText)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityElement(children: .combine)
            } else {
                LazyVGrid(columns: columns, spacing: 7) {
                    ForEach(actions) { action in
                        actionButton(action)
                    }
                }
                .frame(maxHeight: .infinity, alignment: .top)
            }

            if let feedback = service.feedback {
                Label(
                    feedback.message,
                    systemImage: feedback.isError
                        ? "exclamationmark.triangle.fill"
                        : "checkmark.circle.fill"
                )
                .font(.system(size: Theme.TextSize.caption, weight: .semibold))
                .foregroundStyle(feedback.isError ? Color.orange : accent)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(.ultraThinMaterial, in: Capsule(style: .continuous))
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .accessibilityElement(children: .combine)
            }
        }
        .animation(Motion.content(settings.motion), value: service.feedback)
    }

    private func actionButton(_ action: CustomAction) -> some View {
        let isActiveKeepAwake = action.target == .keepAwake && keepAwake.isActive
        let subtitleText = isActiveKeepAwake
            ? "Active · \(keepAwake.statusLabel())"
            : action.subtitle
        let tileTint = isActiveKeepAwake ? Theme.attention : accent
        return ShortcutTileButton(
            action: action,
            subtitleText: subtitleText,
            tileTint: tileTint,
            isActive: isActiveKeepAwake
        ) {
            service.perform(
                action,
                toggleWidget: { environment.toggleWidget($0) },
                toggleKeepAwake: { environment.toggleKeepAwake() }
            )
        }
    }
}

private struct ShortcutTileButton: View {
    let action: CustomAction
    let subtitleText: String
    let tileTint: Color
    let isActive: Bool
    let onTap: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovering = false

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 7) {
                actionIcon
                    .frame(width: 26, height: 26)
                    .scaleEffect(!reduceMotion && isHovering ? 1.07 : 1)

                VStack(alignment: .leading, spacing: 1) {
                    Text(action.title)
                        .font(.system(size: Theme.TextSize.caption, weight: .semibold))
                        .foregroundStyle(Theme.primaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Text(subtitleText)
                        .font(.system(size: Theme.TextSize.micro))
                        .foregroundStyle(isActive ? Theme.attention : Theme.tertiaryText)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: isActive
                                ? [Theme.attention.opacity(isHovering ? 0.19 : 0.14), Theme.attention.opacity(0.08)]
                                : [Color.white.opacity(isHovering ? 0.11 : 0.068), Color.white.opacity(isHovering ? 0.07 : 0.042)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: isActive
                                ? [Theme.attention.opacity(0.48), Theme.attention.opacity(0.18)]
                                : [Color.white.opacity(isHovering ? 0.24 : 0.13), Color.white.opacity(0.05)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.75
                    )
            )
            .shadow(
                color: isActive ? Theme.attention.opacity(0.16) : (isHovering ? .black.opacity(0.22) : .clear),
                radius: isHovering ? 8 : 5,
                y: isHovering ? 3 : 1
            )
            .scaleEffect(!reduceMotion && isHovering ? 1.02 : 1)
            .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
            .animation(Motion.hover, value: isHovering)
            .animation(Motion.hover, value: isActive)
        }
        .buttonStyle(NotchTileButtonStyle(pressedScale: 0.96))
        .onHover { isHovering = $0 }
        .accessibilityLabel(action.title)
        .accessibilityHint(subtitleText)
        .help("\(action.title) · \(subtitleText)")
    }

    @ViewBuilder
    private var actionIcon: some View {
        if case let .application(_, path) = action.target, !path.isEmpty {
            Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                .resizable()
                .scaledToFit()
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        } else {
            SymbolIcon(name: action.systemImage, size: 12, weight: .semibold)
                .foregroundStyle(tileTint)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(tileTint.opacity(isHovering ? 0.20 : 0.14), in: RoundedRectangle(
                    cornerRadius: 7, style: .continuous
                ))
        }
    }
}
