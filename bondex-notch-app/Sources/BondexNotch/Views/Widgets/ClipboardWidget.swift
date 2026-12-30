import AppKit
import SwiftUI

struct ClipboardWidget: View {
    @ObservedObject var environment: AppEnvironment
    @ObservedObject private var service: ClipboardHistoryService
    @ObservedObject private var notch: NotchViewModel
    @ObservedObject private var settings: SettingsStore
    @State private var query = ""
    @State private var pinnedOnly = false
    @State private var copiedItemID: UUID?
    @State private var copiedLabel = "Copied"
    @State private var copiedResetWork: DispatchWorkItem?
    @Environment(\.isRenderingOffscreen) private var isRenderingOffscreen

    init(environment: AppEnvironment) {
        self.environment = environment
        self.service = environment.clipboard
        self.notch = environment.notch
        self.settings = environment.settings
    }

    private var accent: Color { settings.effectiveAccentColor }
    private var hasPinnedItems: Bool { service.items.contains(where: \.isPinned) }
    private var filteredItems: [ClipboardHistoryItem] {
        service.items.filter { item in
            (!pinnedOnly || item.isPinned) && item.matches(query)
        }
    }

    var body: some View {
        VStack(spacing: 7) {
            controls

            if service.access != .allowed {
                accessCard
            } else if service.isEmpty {
                EmptyStateView(
                    systemImage: service.isPaused ? "pause.circle" : "doc.on.clipboard",
                    title: service.isPaused ? "Capture paused" : "Clipboard is empty",
                    subtitle: service.isPaused
                        ? "Resume when you want to capture again."
                        : "Copy text, links or images to keep them here."
                )
            } else if filteredItems.isEmpty {
                EmptyStateView(
                    systemImage: pinnedOnly && query.isEmpty ? "pin.slash" : "magnifyingglass",
                    title: pinnedOnly && query.isEmpty ? "No pinned items" : "No matches",
                    subtitle: pinnedOnly && query.isEmpty
                        ? "Pin items you reuse often to filter them here."
                        : "Try a different search."
                )
            } else {
                ScrollingStack(spacing: 5) {
                    ForEach(Array(filteredItems.enumerated()), id: \.element.id) { index, item in
                        row(item, index: index)
                    }
                }
            }
        }
        .onAppear {
            service.refreshAccess()
            service.captureIfChanged()
        }
        .onChange(of: notch.clipboardQuickCopySerial) { _, _ in
            guard let index = notch.clipboardQuickCopyIndex,
                  filteredItems.indices.contains(index) else { return }
            copyWithFeedback(filteredItems[index])
        }
        .onDisappear {
            copiedResetWork?.cancel()
            copiedResetWork = nil
        }
    }

    /// Why nothing is being kept, and the one thing to do about it.
    private var accessCard: some View {
        let (title, detail, action): (String, String, String) = {
            switch service.access {
            case .notYetAsked:
                return (
                    "Allow clipboard access",
                    "macOS asks before Bondex can read what you copy. Allow it once, then set it to Allow in System Settings so it stops asking.",
                    "Allow…"
                )
            case .asksEveryTime:
                return (
                    "macOS is asking every time",
                    "Set Bondex Notch to Allow under Privacy & Security › Paste from Other Apps to keep a history.",
                    "Open Settings"
                )
            case .denied, .allowed:
                return (
                    "Clipboard access is off",
                    "Allow Bondex Notch under Privacy & Security › Paste from Other Apps to keep a history.",
                    "Open Settings"
                )
            }
        }()

        return HStack(spacing: 10) {
            Image(systemName: "hand.raised.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.attention)
                .frame(width: 28, height: 28)
                .background(Theme.attention.opacity(0.13), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: Theme.TextSize.footnote, weight: .semibold))
                    .foregroundStyle(Theme.primaryText)
                Text(detail)
                    .font(.system(size: Theme.TextSize.caption))
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 6)
            Button(action) {
                if service.access == .notYetAsked {
                    service.requestAccess()
                } else {
                    service.openPrivacySettings()
                }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
            .tint(accent)
        }
        .notchRow()
    }

    private var controls: some View {
        HStack(spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Theme.tertiaryText)
                searchField
            }
            .padding(.horizontal, 8)
            .frame(height: 24)
            .background(Theme.surfaceElevated, in: Capsule(style: .continuous))

            NotchButton(
                systemImage: pinnedOnly ? "pin.fill" : "pin",
                size: 8.5,
                tint: pinnedOnly ? accent : Theme.secondaryText
            ) {
                withAnimation(Motion.content(settings.motion)) {
                    pinnedOnly.toggle()
                }
            }
            .disabled(!pinnedOnly && !hasPinnedItems)
            .accessibilityLabel(pinnedOnly ? "Show all clipboard items" : "Show pinned items only")
            .help(pinnedOnly ? "Show all items" : "Filter pinned items")

            NotchButton(
                systemImage: service.isPaused ? "play.fill" : "pause.fill",
                size: 9,
                tint: service.isPaused ? accent : Theme.secondaryText
            ) {
                service.togglePaused()
            }
            .accessibilityLabel(service.isPaused ? "Resume clipboard capture" : "Pause clipboard capture")
            .help(service.isPaused ? "Resume capture" : "Pause capture")

            NotchButton(systemImage: "trash", size: 9, tint: Theme.secondaryText) {
                service.clear()
            }
            .disabled(service.isEmpty)
            .accessibilityLabel("Clear clipboard history")
            .help("Clear history")
        }
    }

    @ViewBuilder
    private var searchField: some View {
        if isRenderingOffscreen {
            // ImageRenderer cannot rasterise AppKit-backed text fields. A
            // static stand-in keeps visual regression renders meaningful.
            Text("Search clipboard")
                .font(.system(size: Theme.TextSize.footnote))
                .foregroundStyle(Theme.tertiaryText)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            TextField("", text: $query)
                .textFieldStyle(.plain)
                .notchPlaceholder(
                    "Search clipboard",
                    isShown: query.isEmpty,
                    font: .system(size: Theme.TextSize.footnote)
                )
                .font(.system(size: Theme.TextSize.footnote))
                .accessibilityLabel("Search clipboard history")
        }
    }

    private func copyWithFeedback(_ item: ClipboardHistoryItem, label: String = "Copied") {
        service.copy(item)
        showFeedback(for: item.id, label: label)
    }

    private func copyCleanURLWithFeedback(_ item: ClipboardHistoryItem) {
        guard service.copyCleanURL(item) != nil else { return }
        showFeedback(for: item.id, label: "Cleaned")
    }

    private func copyPlainTextWithFeedback(_ item: ClipboardHistoryItem) {
        guard service.copyPlainText(item) else { return }
        showFeedback(for: item.id, label: "Plain text")
    }

    private func showFeedback(for id: UUID, label: String) {
        environment.accessibilityAnnouncements.announce("\(label) to clipboard")
        copiedLabel = label
        withAnimation(Motion.interactive) {
            copiedItemID = id
        }
        copiedResetWork?.cancel()
        let work = DispatchWorkItem {
            withAnimation(Motion.hover) {
                if copiedItemID == id { copiedItemID = nil }
            }
        }
        copiedResetWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.15, execute: work)
    }

    private func row(_ item: ClipboardHistoryItem, index: Int) -> some View {
        let isCopied = copiedItemID == item.id
        return HStack(spacing: 7) {
            Button { copyWithFeedback(item) } label: {
                HStack(spacing: 8) {
                    thumbnail(item)

                    VStack(alignment: .leading, spacing: 1) {
                        Text(item.title)
                            .font(.system(size: Theme.TextSize.footnote, weight: .medium))
                            .foregroundStyle(Theme.primaryText)
                            .lineLimit(1)
                        Text(item.detail)
                            .font(.system(size: Theme.TextSize.caption))
                            .foregroundStyle(Theme.tertiaryText)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 2)

                    if isCopied {
                        HStack(spacing: 3) {
                            Image(systemName: "checkmark")
                                .font(.system(size: 8, weight: .bold))
                            Text(copiedLabel)
                                .font(.system(size: Theme.TextSize.micro, weight: .semibold))
                        }
                        .foregroundStyle(Theme.chargingTint)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2.5)
                        .background(Theme.chargingTint.opacity(0.16), in: Capsule(style: .continuous))
                        .transition(.scale(scale: 0.85).combined(with: .opacity))
                    } else if index < 9 {
                        Text("⌘\(index + 1)")
                            .font(.system(size: Theme.TextSize.micro, weight: .medium).monospacedDigit())
                            .foregroundStyle(Theme.tertiaryText.opacity(0.7))
                            .padding(.horizontal, 4.5)
                            .padding(.vertical, 1.5)
                            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Copy \(item.title)")
            .help(index < 9 ? "Copy again (⌘\(index + 1))" : "Copy again")

            if item.cleanedURL != nil {
                NotchButton(
                    systemImage: "sparkles",
                    size: 8.5,
                    tint: accent
                ) {
                    copyCleanURLWithFeedback(item)
                }
                .accessibilityLabel("Copy clean URL without tracking parameters")
                .help("Copy clean URL (strip tracking parameters)")
            }

            NotchButton(
                systemImage: item.isPinned ? "pin.fill" : "pin",
                size: 8.5,
                tint: item.isPinned ? accent : Theme.tertiaryText
            ) {
                service.togglePinned(item)
            }
            .accessibilityLabel(item.isPinned ? "Unpin \(item.title)" : "Pin \(item.title)")

            NotchButton(systemImage: "xmark", size: 8, tint: Theme.tertiaryText) {
                service.remove(item)
            }
            .accessibilityLabel("Remove \(item.title)")
        }
        .notchRow()
        .contextMenu {
            Button("Copy") { copyWithFeedback(item) }
            if case .text = item.content {
                Button("Copy as Plain Text") { copyPlainTextWithFeedback(item) }
            }
            if item.cleanedURL != nil {
                Button("Copy Clean URL") { copyCleanURLWithFeedback(item) }
            }
            if let linkURL = item.linkURL {
                Button("Open Link") { NSWorkspace.shared.open(linkURL) }
            }
            Button(item.isPinned ? "Unpin" : "Pin") { service.togglePinned(item) }
            Divider()
            Button("Remove") { service.remove(item) }
        }
    }

    @ViewBuilder
    private func thumbnail(_ item: ClipboardHistoryItem) -> some View {
        switch item.content {
        case .text:
            Image(systemName: item.systemImage)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(accent)
                .frame(width: 25, height: 25)
                .background(accent.opacity(0.12), in: RoundedRectangle(cornerRadius: Theme.Radius.control))
        case .image:
            if let image = service.thumbnail(for: item) {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 25, height: 25)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.control))
            } else {
                Image(systemName: "photo")
                    .frame(width: 25, height: 25)
            }
        }
    }
}
