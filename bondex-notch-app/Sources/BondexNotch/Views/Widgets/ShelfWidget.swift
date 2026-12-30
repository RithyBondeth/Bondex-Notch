import SwiftUI

/// Drag files in, drag them back out somewhere else, preview with Quick Look,
/// or send them straight via AirDrop and the macOS Share Sheet.
struct ShelfWidget: View {

    @ObservedObject var environment: AppEnvironment
    @ObservedObject private var service: ShelfService
    @ObservedObject private var notch: NotchViewModel
    @ObservedObject private var settings: SettingsStore

    init(environment: AppEnvironment) {
        self.environment = environment
        self.service = environment.shelf
        self.notch = environment.notch
        self.settings = environment.settings
    }

    private var accent: Color { settings.effectiveAccentColor }

    var body: some View {
        VStack(spacing: 8) {
            if service.isEmpty {
                EmptyStateView(
                    systemImage: notch.isDropTargeted ? "tray.and.arrow.down.fill" : "tray",
                    title: notch.isDropTargeted ? "Release to add to Shelf" : "Shelf is empty",
                    subtitle: "Drag files, links, or text onto the notch to park them here."
                )
                .overlay {
                    if notch.isDropTargeted {
                        RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                            .strokeBorder(
                                accent.opacity(0.7),
                                style: StrokeStyle(lineWidth: 1.2, dash: [5, 4])
                            )
                            .background(
                                RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                                    .fill(accent.opacity(0.08))
                            )
                            .transition(.opacity)
                    }
                }
            } else {
                header
                grid
                    .overlay {
                        if notch.isDropTargeted {
                            ZStack {
                                RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                                    .fill(Color.black.opacity(0.72))
                                RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                                    .strokeBorder(
                                        accent.opacity(0.85),
                                        style: StrokeStyle(lineWidth: 1.3, dash: [5, 4])
                                    )
                                Label("Drop to add to Shelf", systemImage: "tray.and.arrow.down.fill")
                                    .font(.system(size: Theme.TextSize.body, weight: .semibold))
                                    .foregroundStyle(Theme.primaryText)
                            }
                            .allowsHitTesting(false)
                            .transition(.opacity)
                        }
                    }
            }
        }
        .animation(Motion.hover, value: notch.isDropTargeted)
        // A file shelved earlier may have moved since; find it before the
        // tile is drawn as missing.
        .onAppear { service.refreshLocations() }
    }

    private var header: some View {
        NotchListHeader("\(service.items.count) item\(service.items.count == 1 ? "" : "s")") {
            if !service.existingURLs.isEmpty {
                if ShelfService.isAirDropAvailable {
                    NotchTextButton("AirDrop", tint: accent) {
                        _ = service.airDrop(urls: service.existingURLs)
                    }
                    .help("Send all shelved items via AirDrop")
                }
                NotchTextButton("Share") {
                    service.share(urls: service.existingURLs)
                }
                .help("Share all shelved items")
            }
            if service.hasMissingItems {
                NotchTextButton("Prune missing", tint: .orange) { service.pruneMissingItems() }
            }
            NotchTextButton("Clear") { service.clear() }
        }
    }

    private var grid: some View {
        ScrollingStack(axis: .horizontal, spacing: 8) {
            ForEach(service.items) { item in
                ShelfTile(item: item, service: service, accent: accent)
            }
        }
    }
}

private struct ShelfTile: View {
    let item: ShelfItem
    let service: ShelfService
    let accent: Color

    @State private var isHovering = false
    @State private var showCopied = false

    var body: some View {
        VStack(spacing: 5) {
            tileArtwork

            Text(showCopied ? "Copied" : item.name)
                .font(.system(size: Theme.TextSize.caption, weight: showCopied ? .semibold : .regular))
                .foregroundStyle(
                    showCopied
                        ? Theme.chargingTint
                        : (item.existsOnDisk ? Theme.secondaryText : Theme.tertiaryText)
                )
                .lineLimit(1)
                .truncationMode(item.isFile ? .middle : .tail)
                .frame(width: 62)

            if item.isFile && !item.existsOnDisk {
                Text("Missing")
                    .font(.system(size: Theme.TextSize.micro, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(Color.orange.opacity(0.85)))
            }
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 4)
        .background(
            RoundedRectangle(cornerRadius: Theme.Radius.row, style: .continuous)
                .fill(isHovering ? Theme.surfaceRaised.opacity(0.85) : Theme.surfaceElevated)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Radius.row, style: .continuous)
                .strokeBorder(
                    Color.white.opacity(isHovering ? 0.2 : 0.08),
                    lineWidth: 0.7
                )
        )
        .overlay(alignment: .topLeading) {
            if isHovering && item.isFile && item.existsOnDisk {
                NotchButton(systemImage: "eye.fill", size: 8, tint: accent) {
                    service.quickLook(item)
                }
                .accessibilityLabel("Quick Look \(item.name)")
                .help("Quick Look")
                .offset(x: -4, y: -4)
                .transition(.opacity)
            } else if isHovering && item.isLink, let link = item.linkURL {
                NotchButton(systemImage: "safari.fill", size: 8, tint: accent) {
                    NSWorkspace.shared.open(link)
                }
                .accessibilityLabel("Open \(item.name)")
                .help("Open in browser")
                .offset(x: -4, y: -4)
                .transition(.opacity)
            }
        }
        .overlay(alignment: .topTrailing) {
            NotchButton(systemImage: "xmark.circle.fill", size: 9, tint: Theme.tertiaryText) {
                service.remove(item)
            }
            .accessibilityLabel("Remove \(item.name) from shelf")
            .offset(x: 4, y: -4)
        }
        .onHover { isHovering = $0 }
        .animation(Motion.hover, value: isHovering)
        .animation(Motion.interactive, value: showCopied)
        .onTapGesture(count: 2) {
            switch item.kind {
            case .file:
                if item.existsOnDisk { service.quickLook(item) }
            case let .link(link):
                NSWorkspace.shared.open(link)
            case .text:
                copyWithFeedback()
            }
        }
        .onDrag {
            item.dragItemProvider()
        }
        .contextMenu {
            switch item.kind {
            case .file:
                if item.existsOnDisk {
                    Button("Quick Look") { service.quickLook(item) }
                    if ShelfService.isAirDropAvailable {
                        Button("AirDrop") { _ = service.airDrop(item) }
                    }
                    Button("Share…") { service.share(item) }
                    Divider()
                    Button("Reveal in Finder") { service.reveal(item) }
                }
                Button("Copy Path") { copyWithFeedback() }
            case let .link(link):
                Button("Open Link") { NSWorkspace.shared.open(link) }
                Button("Copy Link") { copyWithFeedback() }
                if item.cleanedLinkURL != nil {
                    Button("Copy Clean URL") {
                        if service.copyCleanLink(item) != nil { flashCopied() }
                    }
                }
                Button("Share…") { service.share(item) }
            case .text:
                Button("Copy Text") { copyWithFeedback() }
                Button("Share…") { service.share(item) }
            }
            Divider()
            Button("Remove") { service.remove(item) }
        }
        .help(tileHelp)
    }

    @ViewBuilder
    private var tileArtwork: some View {
        switch item.kind {
        case .file:
            Image(nsImage: item.icon)
                .resizable()
                .frame(width: 34, height: 34)
                .opacity(item.existsOnDisk ? 1.0 : 0.45)
        case .link:
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(accent.opacity(0.16))
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(accent.opacity(0.32), lineWidth: 0.7)
                    )
                Image(systemName: "link")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(accent)
            }
            .frame(width: 34, height: 34)
        case .text:
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color.white.opacity(0.08))
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.15), lineWidth: 0.7)
                    )
                Image(systemName: "text.quote")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.primaryText.opacity(0.88))
            }
            .frame(width: 34, height: 34)
        }
    }

    private var tileHelp: String {
        switch item.kind {
        case .file:
            return item.name
        case let .link(link):
            return "\(link.absoluteString) (Double-click to open, or drag out)"
        case let .text(text):
            return "\(String(text.prefix(120))) (Double-click to copy, or drag out)"
        }
    }

    private func copyWithFeedback() {
        service.copyContent(item)
        flashCopied()
    }

    private func flashCopied() {
        showCopied = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            showCopied = false
        }
    }
}
