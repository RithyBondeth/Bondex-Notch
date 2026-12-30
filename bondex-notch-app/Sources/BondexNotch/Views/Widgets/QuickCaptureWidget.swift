import AppKit
import SwiftUI

struct QuickCaptureWidget: View {
    private enum Mode { case capture, search }
    private enum Field: Hashable { case capture, search }

    @ObservedObject var environment: AppEnvironment
    @ObservedObject private var service: QuickCaptureService
    @ObservedObject private var intelligence: CaptureIntelligenceService
    @ObservedObject private var settings: SettingsStore
    @Environment(\.isRenderingOffscreen) private var isRenderingOffscreen

    @State private var mode = Mode.capture
    @State private var query = ""
    @State private var expandedItemID: UUID?
    @State private var copiedItemID: UUID?
    @State private var copiedResetWork: DispatchWorkItem?
    @FocusState private var focusedField: Field?

    init(environment: AppEnvironment) {
        self.environment = environment
        self.service = environment.quickCapture
        self.intelligence = environment.captureIntelligence
        self.settings = environment.settings
    }

    private var accent: Color { settings.effectiveAccentColor }
    private var filteredItems: [QuickCaptureItem] {
        service.items.filter { $0.matches(query) }
    }

    var body: some View {
        VStack(spacing: 6) {
            inputBar

            if let enhancement = service.draftEnhancement {
                enhancementPreview(enhancement)
            } else if let error = intelligence.errorMessage,
                      settings.preferences.appleIntelligenceCaptureEnabled {
                Text(error)
                    .font(.system(size: Theme.TextSize.micro, weight: .medium))
                    .foregroundStyle(Theme.secondaryText)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityLabel("Apple Intelligence: \(error)")
            }

            if service.isEmpty {
                EmptyStateView(
                    systemImage: "square.and.pencil",
                    title: "Capture something",
                    subtitle: "Type a note or paste selected text, then press Return."
                )
            } else if filteredItems.isEmpty {
                EmptyStateView(
                    systemImage: "magnifyingglass",
                    title: "No matches",
                    subtitle: "Try a different search."
                )
            } else {
                listHeader
                ScrollingStack(spacing: 5) {
                    ForEach(filteredItems) { item in row(item) }
                }
            }
        }
        .onAppear {
            intelligence.refreshAvailability()
            focusComposerIfRequested()
        }
        .onChange(of: service.draft) { _, _ in intelligence.clearError() }
        .onChange(of: service.focusRequest) { _, _ in focusComposerIfRequested() }
        .onChange(of: service.isEmpty) { _, isEmpty in
            if isEmpty, mode == .search { endSearch() }
        }
        .onDisappear {
            copiedResetWork?.cancel()
            copiedResetWork = nil
        }
    }

    private var inputBar: some View {
        HStack(spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: mode == .capture ? "square.and.pencil" : "magnifyingglass")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(mode == .capture ? accent : Theme.tertiaryText)

                inputField
            }
            .padding(.horizontal, 8)
            .frame(height: 26)
            .background(Theme.surfaceElevated, in: Capsule(style: .continuous))
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(accent.opacity(focusedField != nil ? 0.38 : 0), lineWidth: 0.8)
            )

            if mode == .capture {
                if settings.preferences.appleIntelligenceCaptureEnabled {
                    if intelligence.isEnhancing {
                        ProgressView()
                            .controlSize(.small)
                            .scaleEffect(0.68)
                            .frame(width: 24, height: 24)
                            .accessibilityLabel("Enhancing capture")
                    } else {
                        NotchButton(
                            systemImage: "sparkles",
                            size: 9,
                            tint: intelligence.availability.isAvailable
                                ? accent
                                : Theme.tertiaryText
                        ) {
                            enhanceDraft()
                        }
                        .disabled(
                            !service.canSaveDraft || !intelligence.availability.isAvailable
                        )
                        .accessibilityLabel("Enhance with Apple Intelligence")
                        .help(intelligence.availability.explanation)
                    }
                }

                NotchButton(systemImage: "doc.on.clipboard", size: 9, tint: Theme.secondaryText) {
                    _ = service.pasteFromClipboard()
                }
                .accessibilityLabel("Paste clipboard into Quick Capture")
                .help("Paste clipboard")

                NotchButton(
                    systemImage: "arrow.up",
                    size: 9,
                    tint: service.canSaveDraft ? accent : Theme.tertiaryText
                ) {
                    saveDraft()
                }
                .disabled(!service.canSaveDraft)
                .accessibilityLabel("Save Quick Capture")
                .help("Save capture")
            } else {
                NotchButton(systemImage: "xmark", size: 9, tint: Theme.secondaryText) {
                    endSearch()
                }
                .accessibilityLabel("Close capture search")
            }
        }
    }

    @ViewBuilder
    private var inputField: some View {
        if isRenderingOffscreen {
            Text(mode == .capture ? "Capture a note or link…" : "Search captures")
                .font(.system(size: Theme.TextSize.footnote))
                .foregroundStyle(Theme.tertiaryText)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else if mode == .capture {
            TextField("", text: $service.draft)
                .textFieldStyle(.plain)
                .font(.system(size: Theme.TextSize.footnote))
                .notchPlaceholder(
                    "Capture a note or link…",
                    isShown: service.draft.isEmpty,
                    font: .system(size: Theme.TextSize.footnote)
                )
                .focused($focusedField, equals: .capture)
                .onSubmit { saveDraft() }
                .accessibilityLabel("Quick Capture text")
        } else {
            TextField("", text: $query)
                .textFieldStyle(.plain)
                .font(.system(size: Theme.TextSize.footnote))
                .notchPlaceholder(
                    "Search captures",
                    isShown: query.isEmpty,
                    font: .system(size: Theme.TextSize.footnote)
                )
                .focused($focusedField, equals: .search)
                .accessibilityLabel("Search Quick Captures")
        }
    }

    private var listHeader: some View {
        NotchListHeader("\(filteredItems.count) capture\(filteredItems.count == 1 ? "" : "s")") {
            if mode == .capture {
                NotchTextButton("Search") { beginSearch() }
            }
            NotchTextButton("Clear") { service.clear() }
        }
    }

    private func enhancementPreview(_ enhancement: CaptureEnhancement) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "sparkles")
                .font(.system(size: 8.5, weight: .semibold))
                .foregroundStyle(accent)

            Text(enhancement.title)
                .font(.system(size: Theme.TextSize.caption, weight: .semibold))
                .lineLimit(1)

            if !enhancement.tags.isEmpty {
                Text(enhancement.tags.map { "#" + $0 }.joined(separator: "  "))
                    .font(.system(size: Theme.TextSize.micro, weight: .medium))
                    .foregroundStyle(Theme.tertiaryText)
                    .lineLimit(1)
            }

            if !enhancement.actionItems.isEmpty {
                HStack(spacing: 3) {
                    Image(systemName: "checklist")
                        .font(.system(size: 8, weight: .semibold))
                    Text("\(enhancement.actionItems.count)")
                        .font(.system(size: Theme.TextSize.micro, weight: .semibold).monospacedDigit())
                }
                .foregroundStyle(accent)
                .padding(.horizontal, 5)
                .padding(.vertical, 1.5)
                .background(accent.opacity(0.14), in: Capsule(style: .continuous))
                .help(enhancement.actionItems.map { "• \($0)" }.joined(separator: "\n"))
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .frame(height: 23)
        .background(accent.opacity(0.08), in: Capsule(style: .continuous))
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(accent.opacity(0.16), lineWidth: 0.7)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Suggested title: \(enhancement.title)")
    }

    private func copyCapture(_ item: QuickCaptureItem) {
        service.copy(item)
        environment.accessibilityAnnouncements.announce("Copied capture")
        withAnimation(Motion.interactive) {
            copiedItemID = item.id
        }
        copiedResetWork?.cancel()
        let work = DispatchWorkItem {
            withAnimation(Motion.hover) {
                if copiedItemID == item.id { copiedItemID = nil }
            }
        }
        copiedResetWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.15, execute: work)
    }

    private func row(_ item: QuickCaptureItem) -> some View {
        let tags = item.enhancement?.tags ?? []
        let actionItems = item.enhancement?.actionItems ?? []
        let isExpanded = expandedItemID == item.id && !actionItems.isEmpty
        let isCopied = copiedItemID == item.id

        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 7) {
                Button { copyCapture(item) } label: {
                    HStack(spacing: 8) {
                        Image(systemName: item.isLink ? "link" : "note.text")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(accent)
                            .frame(width: 25, height: 25)
                            .background(accent.opacity(0.12), in: RoundedRectangle(cornerRadius: Theme.Radius.control))

                        VStack(alignment: .leading, spacing: 1.5) {
                            Text(item.title)
                                .font(.system(size: Theme.TextSize.footnote, weight: .medium))
                                .foregroundStyle(Theme.primaryText)
                                .lineLimit(1)

                            HStack(spacing: 5) {
                                Text(item.detail)
                                    .font(.system(size: Theme.TextSize.caption))
                                    .foregroundStyle(Theme.tertiaryText)
                                    .lineLimit(1)

                                if !tags.isEmpty {
                                    Text(tags.map { "#" + $0 }.joined(separator: " "))
                                        .font(.system(size: Theme.TextSize.micro, weight: .medium))
                                        .foregroundStyle(accent.opacity(0.85))
                                        .lineLimit(1)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }

                        Spacer(minLength: 2)

                        if isCopied {
                            HStack(spacing: 3) {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 8, weight: .bold))
                                Text("Copied")
                                    .font(.system(size: Theme.TextSize.micro, weight: .semibold))
                            }
                            .foregroundStyle(Theme.chargingTint)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2.5)
                            .background(Theme.chargingTint.opacity(0.16), in: Capsule(style: .continuous))
                            .transition(.scale(scale: 0.85).combined(with: .opacity))
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Copy capture: \(item.title)")
                .help("Copy capture")

                if !actionItems.isEmpty {
                    Button {
                        withAnimation(Motion.content(settings.motion)) {
                            expandedItemID = isExpanded ? nil : item.id
                        }
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "checklist")
                                .font(.system(size: 8, weight: .semibold))
                            Text("\(actionItems.count)")
                                .font(.system(size: Theme.TextSize.micro, weight: .semibold).monospacedDigit())
                        }
                        .foregroundStyle(isExpanded ? accent : Theme.secondaryText)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(
                            Capsule(style: .continuous)
                                .fill(isExpanded ? accent.opacity(0.16) : Color.white.opacity(0.06))
                        )
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .help(isExpanded ? "Hide action items" : "Show \(actionItems.count) action item\(actionItems.count == 1 ? "" : "s")")
                    .accessibilityLabel(
                        isExpanded
                            ? "Hide action items for \(item.title)"
                            : "Show \(actionItems.count) action items for \(item.title)"
                    )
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
                    if expandedItemID == item.id { expandedItemID = nil }
                    service.remove(item)
                }
                .accessibilityLabel("Remove \(item.title)")
            }

            if isExpanded {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(Array(actionItems.enumerated()), id: \.offset) { _, actionItem in
                        Button {
                            service.copyText(actionItem)
                            environment.accessibilityAnnouncements.announce("Copied action item")
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "circle")
                                    .font(.system(size: 7.5, weight: .semibold))
                                    .foregroundStyle(accent.opacity(0.85))
                                Text(actionItem)
                                    .font(.system(size: Theme.TextSize.caption))
                                    .foregroundStyle(Theme.secondaryText)
                                    .lineLimit(2)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("Copy action item")
                        .accessibilityLabel("Copy action item: \(actionItem)")
                    }
                }
                .padding(.leading, 33)
                .padding(.top, 1)
                .transition(.opacity)
            }
        }
        .notchRow()
        .contextMenu {
            Button("Copy") { service.copy(item) }
            if !actionItems.isEmpty {
                Button("Copy Action Items") {
                    service.copyText(actionItems.map { "- \($0)" }.joined(separator: "\n"))
                }
            }
            if let url = item.linkURL {
                Button("Open Link") { NSWorkspace.shared.open(url) }
            }
            Button(item.isPinned ? "Unpin" : "Pin") { service.togglePinned(item) }
            Divider()
            Button("Remove") {
                if expandedItemID == item.id { expandedItemID = nil }
                service.remove(item)
            }
        }
    }

    private func beginSearch() {
        mode = .search
        DispatchQueue.main.async { focusedField = .search }
    }

    private func saveDraft() {
        if service.saveDraft() {
            environment.accessibilityAnnouncements.announce("Quick Capture saved")
        }
    }

    private func enhanceDraft() {
        Task {
            guard let enhancement = await intelligence.enhance(service.draft) else { return }
            service.applyEnhancement(enhancement)
            environment.accessibilityAnnouncements.announce("Quick Capture enhanced")
        }
    }

    private func endSearch() {
        query = ""
        mode = .capture
        DispatchQueue.main.async { focusedField = .capture }
    }

    private func focusComposerIfRequested() {
        guard service.consumeFocusRequest() else { return }
        mode = .capture
        DispatchQueue.main.async { focusedField = .capture }
    }
}
