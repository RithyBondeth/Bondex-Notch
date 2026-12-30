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
        return Button {
            service.perform(
                action,
                toggleWidget: { environment.toggleWidget($0) },
                toggleKeepAwake: { environment.toggleKeepAwake() }
            )
        } label: {
            HStack(spacing: 7) {
                actionIcon(action, tint: tileTint)
                    .frame(width: 26, height: 26)

                VStack(alignment: .leading, spacing: 1) {
                    Text(action.title)
                        .font(.system(size: Theme.TextSize.caption, weight: .semibold))
                        .foregroundStyle(Theme.primaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Text(subtitleText)
                        .font(.system(size: Theme.TextSize.micro))
                        .foregroundStyle(isActiveKeepAwake ? Theme.attention : Theme.tertiaryText)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(isActiveKeepAwake ? Theme.attention.opacity(0.11) : Color.white.opacity(0.055))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(
                        isActiveKeepAwake ? Theme.attention.opacity(0.32) : Color.white.opacity(0.075),
                        lineWidth: 0.7
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(action.title)
        .accessibilityHint(subtitleText)
        .help("\(action.title) · \(subtitleText)")
    }

    @ViewBuilder
    private func actionIcon(_ action: CustomAction, tint: Color) -> some View {
        if case let .application(_, path) = action.target, !path.isEmpty {
            Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                .resizable()
                .scaledToFit()
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        } else {
            SymbolIcon(name: action.systemImage, size: 12, weight: .semibold)
                .foregroundStyle(tint)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(tint.opacity(0.13), in: RoundedRectangle(
                    cornerRadius: 7, style: .continuous
                ))
        }
    }
}
