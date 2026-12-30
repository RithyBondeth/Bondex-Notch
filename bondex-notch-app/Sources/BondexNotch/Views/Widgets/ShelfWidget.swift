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
                    systemImage: "tray",
                    title: notch.isDropTargeted ? "Release to add" : "Shelf is empty",
                    subtitle: "Drag files onto the notch to park them here."
                )
            } else {
                header
                grid
            }
        }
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

    var body: some View {
        VStack(spacing: 5) {
            Image(nsImage: item.icon)
                .resizable()
                .frame(width: 34, height: 34)
                .opacity(item.existsOnDisk ? 1.0 : 0.45)

            Text(item.name)
                .font(.system(size: Theme.TextSize.caption))
                .foregroundStyle(item.existsOnDisk ? Theme.secondaryText : Theme.tertiaryText)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(width: 62)

            if !item.existsOnDisk {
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
                .fill(Theme.surfaceElevated)
        )
        .overlay(alignment: .topLeading) {
            if isHovering && item.existsOnDisk {
                NotchButton(systemImage: "eye.fill", size: 8, tint: accent) {
                    service.quickLook(item)
                }
                .accessibilityLabel("Quick Look \(item.name)")
                .help("Quick Look")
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
        .onTapGesture(count: 2) {
            if item.existsOnDisk { service.quickLook(item) }
        }
        // Dragging out hands the receiver the original file URL — nothing is
        // copied into the shelf, so this is always the real file.
        .onDrag {
            NSItemProvider(contentsOf: item.url) ?? NSItemProvider()
        }
        .contextMenu {
            if item.existsOnDisk {
                Button("Quick Look") { service.quickLook(item) }
                if ShelfService.isAirDropAvailable {
                    Button("AirDrop") { _ = service.airDrop(item) }
                }
                Button("Share…") { service.share(urls: [item.url]) }
                Divider()
                Button("Reveal in Finder") { service.reveal(item) }
            }
            Button("Copy Path") { service.copyPath(item) }
            Divider()
            Button("Remove") { service.remove(item) }
        }
    }
}
