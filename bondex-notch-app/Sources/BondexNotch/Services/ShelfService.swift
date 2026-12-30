import AppKit
import Foundation
import QuickLookUI
import UniformTypeIdentifiers

enum ShelfItemKind: Equatable, Sendable {
    case file
    case link(URL)
    case text(String)
}

enum ShelfDropPayload: Equatable, Sendable {
    case file(URL)
    case link(URL)
    case text(String)
}

struct ShelfItem: Identifiable, Equatable {
    let id = UUID()
    var kind: ShelfItemKind
    var url: URL
    let addedAt: Date
    /// Finds the file again after it moves or is renamed, and across launches.
    var bookmark: Data?

    init(
        url: URL,
        addedAt: Date = Date(),
        bookmark: Data? = nil,
        kind: ShelfItemKind = .file
    ) {
        self.kind = kind
        self.url = url
        self.addedAt = addedAt
        self.bookmark = bookmark
    }

    init(link: URL, addedAt: Date = Date()) {
        self.kind = .link(link)
        self.url = link
        self.addedAt = addedAt
        self.bookmark = nil
    }

    init(text: String, addedAt: Date = Date()) {
        self.kind = .text(text)
        self.url = URL(string: "about:blank")!
        self.addedAt = addedAt
        self.bookmark = nil
    }

    var isFile: Bool { kind == .file }

    var isLink: Bool {
        if case .link = kind { return true }
        return false
    }

    var isText: Bool {
        if case .text = kind { return true }
        return false
    }

    var linkURL: URL? {
        guard case let .link(link) = kind else { return nil }
        return link
    }

    var textContent: String? {
        guard case let .text(text) = kind else { return nil }
        return text
    }

    var cleanedLinkURL: String? {
        guard let link = linkURL else { return nil }
        return ClipboardURLCleaner.clean(link.absoluteString)
    }

    var name: String {
        switch kind {
        case .file:
            return url.lastPathComponent
        case let .link(link):
            let host = link.host?.replacingOccurrences(of: "^www\\.", with: "", options: .regularExpression)
            return (host?.isEmpty == false ? host! : link.absoluteString)
        case let .text(text):
            let compact = text
                .components(separatedBy: .whitespacesAndNewlines)
                .filter { !$0.isEmpty }
                .joined(separator: " ")
            return compact.isEmpty ? "Text snippet" : compact
        }
    }

    var icon: NSImage { NSWorkspace.shared.icon(forFile: url.path) }

    var byteCount: Int64 {
        guard isFile else { return 0 }
        let values = try? url.resourceValues(forKeys: [.fileSizeKey])
        return Int64(values?.fileSize ?? 0)
    }

    var existsOnDisk: Bool {
        guard isFile else { return true }
        return FileManager.default.fileExists(atPath: url.path)
    }

    func dragItemProvider() -> NSItemProvider {
        switch kind {
        case .file:
            return NSItemProvider(contentsOf: url) ?? NSItemProvider()
        case let .link(link):
            let provider = NSItemProvider(object: link as NSURL)
            provider.suggestedName = name
            return provider
        case let .text(text):
            return NSItemProvider(object: text as NSString)
        }
    }
}

/// A tray that outlasts a restart. Drag files, links, or text onto the notch
/// to park them, then drag them out wherever they need to go.
///
/// Finder files stay where they are and are remembered by bookmark, so one
/// that moves or is renamed is found again. Image-only drops are copied into
/// Application Support and deleted when their shelf item is removed. Web links
/// and text snippets are persisted directly in the shelf store.
@MainActor
final class ShelfService: ObservableObject {

    @Published private(set) var items: [ShelfItem] = []

    /// Accepts Finder files, floating macOS screenshot images, browser links,
    /// and dragged text selections.
    static let acceptedDropTypes: [UTType] = [.fileURL, .image, .url, .utf8PlainText, .plainText]

    private let events: EventCenter
    private let maxItems = 20
    /// Where the shelf is kept between launches; nil keeps it in memory only.
    private let defaults: UserDefaults?
    private static let defaultsKey = "com.bondex.notch.shelf"

    /// Copies the shelf made of dropped image data — a screenshot thumbnail,
    /// an image dragged out of a browser — which have no file of their own.
    ///
    /// Application Support rather than the temporary folder: the shelf
    /// survives a restart, and macOS empties the temporary folder on its own
    /// schedule, which would leave restored tiles pointing at nothing.
    private static var copiesDirectory: URL {
        (FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory)
            .appendingPathComponent(Bundle.main.bundleIdentifier ?? "com.bondex.notch", isDirectory: true)
            .appendingPathComponent("Shelf", isDirectory: true)
    }

    private struct StoredItem: Codable {
        var kind: String?
        var bookmark: Data?
        var linkString: String?
        var textContent: String?
        var addedAt: Date
    }

    init(events: EventCenter, defaults: UserDefaults? = nil) {
        self.events = events
        self.defaults = defaults
        restore()
    }

    var isEmpty: Bool { items.isEmpty }

    @discardableResult
    func add(urls: [URL]) -> Int {
        add(payloads: urls.map { .file($0) })
    }

    @discardableResult
    func add(link: URL) -> Bool {
        add(payloads: [.link(link)]) > 0
    }

    @discardableResult
    func add(text: String) -> Bool {
        add(payloads: [.text(text)]) > 0
    }

    @discardableResult
    func add(payloads: [ShelfDropPayload]) -> Int {
        let existingFiles = Set(items.filter(\.isFile).map(\.url.standardizedFileURL))
        let existingLinks = Set(items.compactMap { $0.linkURL?.absoluteString })
        let existingTexts = Set(items.compactMap(\.textContent))

        var addedFiles = Set<URL>()
        var addedLinks = Set<String>()
        var addedTexts = Set<String>()
        var freshItems: [ShelfItem] = []
        let now = Date()

        for payload in payloads {
            switch payload {
            case let .file(rawURL):
                let url = rawURL.standardizedFileURL
                guard !existingFiles.contains(url),
                      !addedFiles.contains(url),
                      FileManager.default.fileExists(atPath: url.path) else { continue }
                addedFiles.insert(url)
                freshItems.append(ShelfItem(url: url, addedAt: now, bookmark: Self.bookmark(for: url)))

            case let .link(link):
                guard let scheme = link.scheme?.lowercased(),
                      scheme == "http" || scheme == "https",
                      !existingLinks.contains(link.absoluteString),
                      !addedLinks.contains(link.absoluteString) else { continue }
                addedLinks.insert(link.absoluteString)
                freshItems.append(ShelfItem(link: link, addedAt: now))

            case let .text(raw):
                let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty,
                      trimmed.count <= 20_000,
                      !existingTexts.contains(trimmed),
                      !addedTexts.contains(trimmed) else { continue }
                addedTexts.insert(trimmed)
                freshItems.append(ShelfItem(text: trimmed, addedAt: now))
            }
        }

        guard !freshItems.isEmpty else { return 0 }

        items.insert(contentsOf: freshItems, at: 0)
        if items.count > maxItems {
            let overflow = items.suffix(from: maxItems)
            overflow.filter(\.isFile).forEach { removeShelfCopy(at: $0.url) }
            items.removeLast(items.count - maxItems)
        }
        persist()

        events.post(NotchEvent(
            kind: .shelf,
            title: freshItems.count == 1
                ? freshItems[0].name
                : "\(freshItems.count) items added",
            subtitle: "On the shelf"
        ))
        return freshItems.count
    }

    var hasMissingItems: Bool {
        items.contains { $0.isFile && !$0.existsOnDisk }
    }

    func pruneMissingItems() {
        refreshLocations()
        let missing = items.filter { $0.isFile && !$0.existsOnDisk }
        missing.forEach { removeShelfCopy(at: $0.url) }
        items.removeAll { $0.isFile && !$0.existsOnDisk }
        persist()
    }

    func remove(_ item: ShelfItem) {
        items.removeAll { $0.id == item.id }
        if item.isFile { removeShelfCopy(at: item.url) }
        persist()
    }

    func clear() {
        items.filter(\.isFile).forEach { removeShelfCopy(at: $0.url) }
        items.removeAll()
        persist()
    }

    /// Follows files that moved or were renamed since they were shelved.
    ///
    /// A tile used to keep the path it was dropped with, so moving the file
    /// left it marked missing for good. The bookmark finds it at its new path.
    func refreshLocations() {
        var changed = false
        for index in items.indices where items[index].isFile && !items[index].existsOnDisk {
            guard let bookmark = items[index].bookmark,
                  let (url, fresh) = Self.resolve(bookmark) else { continue }
            items[index].url = url
            items[index].bookmark = fresh
            changed = true
        }
        if changed { persist() }
    }

    // MARK: Persistence

    private func restore() {
        guard let data = defaults?.data(forKey: Self.defaultsKey),
              let stored = try? JSONDecoder().decode([StoredItem].self, from: data) else { return }
        items = stored.compactMap { entry in
            switch entry.kind ?? "file" {
            case "link":
                guard let raw = entry.linkString, let link = URL(string: raw) else { return nil }
                return ShelfItem(link: link, addedAt: entry.addedAt)
            case "text":
                guard let text = entry.textContent, !text.isEmpty else { return nil }
                return ShelfItem(text: text, addedAt: entry.addedAt)
            default:
                guard let bookmarkData = entry.bookmark,
                      let (url, bookmark) = Self.resolve(bookmarkData),
                      FileManager.default.fileExists(atPath: url.path) else { return nil }
                return ShelfItem(url: url, addedAt: entry.addedAt, bookmark: bookmark)
            }
        }
        if items.count != stored.count { persist() }
    }

    private func persist() {
        guard let defaults else { return }
        let stored = items.compactMap { item -> StoredItem? in
            switch item.kind {
            case .file:
                guard let bookmark = item.bookmark ?? Self.bookmark(for: item.url) else { return nil }
                return StoredItem(kind: "file", bookmark: bookmark, addedAt: item.addedAt)
            case let .link(link):
                return StoredItem(kind: "link", linkString: link.absoluteString, addedAt: item.addedAt)
            case let .text(text):
                return StoredItem(kind: "text", textContent: text, addedAt: item.addedAt)
            }
        }
        guard let data = try? JSONEncoder().encode(stored) else { return }
        defaults.set(data, forKey: Self.defaultsKey)
    }

    private static func bookmark(for url: URL) -> Data? {
        try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
    }

    /// The bookmark's file, and the bookmark to keep — a fresh one if the old
    /// had gone stale.
    private static func resolve(_ bookmark: Data) -> (URL, Data)? {
        var isStale = false
        guard let url = try? URL(
            resolvingBookmarkData: bookmark,
            options: [.withoutUI, .withoutMounting],
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        ), !isInTrash(url) else { return nil }
        return (url, isStale ? (Self.bookmark(for: url) ?? bookmark) : bookmark)
    }

    /// A bookmark follows a file into the Trash too. Deleting it in Finder is
    /// a move there, and should take the tile with it.
    static func isInTrash(_ url: URL) -> Bool {
        url.standardizedFileURL.pathComponents.contains { $0 == ".Trash" || $0 == ".Trashes" }
    }

    func reveal(_ item: ShelfItem) {
        switch item.kind {
        case .file:
            NSWorkspace.shared.activateFileViewerSelecting([item.url])
        case let .link(link):
            NSWorkspace.shared.open(link)
        case .text:
            copyContent(item)
        }
    }

    var existingURLs: [URL] {
        items.filter { $0.isFile && $0.existsOnDisk }.map(\.url)
    }

    static var isAirDropAvailable: Bool {
        NSSharingService(named: .sendViaAirDrop) != nil
    }

    /// Opens macOS Quick Look for `item`, letting Left/Right arrows step
    /// through the rest of the shelf's existing files.
    func quickLook(_ item: ShelfItem) {
        guard item.isFile else { return }
        refreshLocations()
        guard let current = items.first(where: { $0.id == item.id }),
              current.existsOnDisk else { return }
        let urls = existingURLs
        let index = urls.firstIndex(of: current.url) ?? 0
        ShelfQuickLook.shared.preview(urls: urls, startingAt: index)
    }

    /// Sends one item directly to AirDrop when available.
    @discardableResult
    func airDrop(_ item: ShelfItem) -> Bool {
        guard item.isFile else { return false }
        refreshLocations()
        guard let current = items.first(where: { $0.id == item.id }),
              current.existsOnDisk else { return false }
        return airDrop(urls: [current.url])
    }

    /// Sends one or more existing files directly to AirDrop.
    @discardableResult
    func airDrop(urls: [URL]) -> Bool {
        let valid = urls.filter { FileManager.default.fileExists(atPath: $0.path) }
        guard !valid.isEmpty,
              let service = NSSharingService(named: .sendViaAirDrop),
              service.canPerform(withItems: valid) else { return false }
        NSApp.activate(ignoringOtherApps: true)
        service.perform(withItems: valid)
        return true
    }

    /// Opens the macOS system Share Sheet (AirDrop, Mail, Messages, Notes,
    /// extensions) anchored under the pointer inside the visible notch panel.
    func share(urls: [URL], from anchorView: NSView? = nil) {
        refreshLocations()
        let valid = urls.filter { FileManager.default.fileExists(atPath: $0.path) }
        guard !valid.isEmpty else { return }
        share(items: valid, from: anchorView)
    }

    func share(_ item: ShelfItem, from anchorView: NSView? = nil) {
        switch item.kind {
        case .file:
            share(urls: [item.url], from: anchorView)
        case let .link(link):
            share(items: [link], from: anchorView)
        case let .text(text):
            share(items: [text], from: anchorView)
        }
    }

    private func share(items shareItems: [Any], from anchorView: NSView? = nil) {
        guard !shareItems.isEmpty else { return }
        let targetView = anchorView
            ?? NSApp.windows.first(where: { $0 is NotchPanel && $0.isVisible })?.contentView
            ?? NSApp.keyWindow?.contentView
        guard let targetView, let window = targetView.window else {
            if let urls = shareItems as? [URL] { _ = airDrop(urls: urls) }
            return
        }

        let windowPoint = window.convertPoint(fromScreen: NSEvent.mouseLocation)
        let viewPoint = targetView.convert(windowPoint, from: nil)
        let clamped = NSPoint(
            x: min(max(viewPoint.x, 8), max(targetView.bounds.width - 8, 8)),
            y: min(max(viewPoint.y, 8), max(targetView.bounds.height - 8, 8))
        )
        let picker = NSSharingServicePicker(items: shareItems)
        picker.show(
            relativeTo: NSRect(origin: clamped, size: NSSize(width: 1, height: 1)),
            of: targetView,
            preferredEdge: .minY
        )
    }

    func copyPath(_ item: ShelfItem, pasteboard: NSPasteboard = .general) {
        copyContent(item, pasteboard: pasteboard)
    }

    func copyContent(_ item: ShelfItem, pasteboard: NSPasteboard = .general) {
        pasteboard.clearContents()
        switch item.kind {
        case .file:
            pasteboard.setString(item.url.path, forType: .string)
        case let .link(link):
            pasteboard.setString(link.absoluteString, forType: .string)
        case let .text(text):
            pasteboard.setString(text, forType: .string)
        }
    }

    @discardableResult
    func copyCleanLink(_ item: ShelfItem, pasteboard: NSPasteboard = .general) -> String? {
        guard let cleaned = item.cleanedLinkURL else { return nil }
        pasteboard.clearContents()
        pasteboard.setString(cleaned, forType: .string)
        return cleaned
    }

    /// Resolves file/image drops as URLs (kept for callers & tests expecting `[URL]`).
    func resolve(providers: [NSItemProvider]) async -> [URL] {
        let payloads = await resolvePayloads(providers: providers)
        return payloads.compactMap { payload in
            if case let .file(url) = payload { return url }
            return nil
        }
    }

    /// Resolves files, screenshots, web links, and text selections out of a drop.
    func resolvePayloads(providers: [NSItemProvider]) async -> [ShelfDropPayload] {
        var payloads: [ShelfDropPayload] = []
        for provider in providers {
            if let url = await Self.loadFileURL(from: provider) {
                payloads.append(.file(url))
            } else if let url = await Self.materializeImage(from: provider) {
                payloads.append(.file(url))
            } else if let link = await Self.loadWebURL(from: provider) {
                payloads.append(.link(link))
            } else if let text = await Self.loadPlainText(from: provider) {
                if let link = Self.parseWebURL(from: text) {
                    payloads.append(.link(link))
                } else {
                    payloads.append(.text(text))
                }
            }
        }
        return payloads
    }

    private static func loadWebURL(from provider: NSItemProvider) async -> URL? {
        guard provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) else {
            return nil
        }
        if let url = await withCheckedContinuation({ continuation in
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                continuation.resume(returning: url)
            }
        }), let web = validatedWebURL(url) {
            return web
        }
        return await withCheckedContinuation { continuation in
            provider.loadItem(forTypeIdentifier: UTType.url.identifier, options: nil) { item, _ in
                let candidate: URL?
                switch item {
                case let value as URL: candidate = value
                case let value as NSURL: candidate = value as URL
                case let data as Data: candidate = Self.decodeURL(data)
                case let string as String: candidate = URL(string: string)
                default: candidate = nil
                }
                continuation.resume(returning: candidate.flatMap(Self.validatedWebURL))
            }
        }
    }

    private static func loadPlainText(from provider: NSItemProvider) async -> String? {
        let typeIdentifier: String?
        if provider.hasItemConformingToTypeIdentifier(UTType.utf8PlainText.identifier) {
            typeIdentifier = UTType.utf8PlainText.identifier
        } else if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
            typeIdentifier = UTType.plainText.identifier
        } else {
            typeIdentifier = nil
        }
        guard let typeIdentifier else { return nil }

        if let text = await withCheckedContinuation({ continuation in
            _ = provider.loadObject(ofClass: NSString.self) { object, _ in
                continuation.resume(returning: object as? String)
            }
        }) {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { return trimmed }
        }

        return await withCheckedContinuation { continuation in
            provider.loadItem(forTypeIdentifier: typeIdentifier, options: nil) { item, _ in
                let raw: String?
                switch item {
                case let string as String: raw = string
                case let data as Data: raw = String(data: data, encoding: .utf8)
                default: raw = nil
                }
                let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines)
                continuation.resume(returning: (trimmed?.isEmpty == false) ? trimmed : nil)
            }
        }
    }

    nonisolated static func validatedWebURL(_ url: URL) -> URL? {
        guard let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = url.host, !host.isEmpty else { return nil }
        return url
    }

    nonisolated static func parseWebURL(from text: String) -> URL? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              !trimmed.contains(where: \.isWhitespace),
              let url = URL(string: trimmed) else { return nil }
        return validatedWebURL(url)
    }

    private static func loadFileURL(from provider: NSItemProvider) async -> URL? {
        guard provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) else {
            return nil
        }

        if let url = await withCheckedContinuation({ continuation in
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                continuation.resume(returning: url)
            }
        }) {
            return url
        }

        // Some Finder extensions vend the file-url representation as encoded
        // data or NSURL instead of a Swift URL object.
        return await withCheckedContinuation { continuation in
            provider.loadItem(
                forTypeIdentifier: UTType.fileURL.identifier,
                options: nil
            ) { item, _ in
                let url: URL?
                switch item {
                case let value as URL:
                    url = value
                case let value as NSURL:
                    url = value as URL
                case let data as Data:
                    url = Self.decodeURL(data)
                case let string as String:
                    url = URL(string: string) ?? URL(fileURLWithPath: string)
                default:
                    url = nil
                }
                continuation.resume(returning: url)
            }
        }
    }

    nonisolated private static func decodeURL(_ data: Data) -> URL? {
        guard let string = String(data: data, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
              !string.isEmpty else { return nil }
        return URL(string: string) ?? URL(fileURLWithPath: string)
    }

    /// Turns an image-only drag (notably the floating macOS screenshot
    /// thumbnail) into a file of the shelf's own so the rest of it can keep its
    /// URL-based model and drag the item back out normally.
    private static func materializeImage(from provider: NSItemProvider) async -> URL? {
        guard let identifier = preferredImageIdentifier(from: provider) else { return nil }
        guard let data = await withCheckedContinuation({ continuation in
            provider.loadDataRepresentation(forTypeIdentifier: identifier) { data, _ in
                continuation.resume(returning: data)
            }
        }), !data.isEmpty else { return nil }

        let type = UTType(identifier)
        let fileExtension = type?.preferredFilenameExtension ?? "png"
        let directory = copiesDirectory
        let filename = "Screenshot-\(UUID().uuidString.prefix(8)).\(fileExtension)"
        let url = directory.appendingPathComponent(filename)

        do {
            try FileManager.default.createDirectory(
                at: directory,
                withIntermediateDirectories: true
            )
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            Log.shelf.error("Could not materialize dropped image: \(error.localizedDescription)")
            return nil
        }
    }

    private static func preferredImageIdentifier(from provider: NSItemProvider) -> String? {
        let identifiers = provider.registeredTypeIdentifiers.filter {
            UTType($0)?.conforms(to: .image) == true
        }
        return identifiers.first(where: { $0 == UTType.png.identifier })
            ?? identifiers.first(where: { $0 == UTType.jpeg.identifier })
            ?? identifiers.first
    }

    private func removeShelfCopy(at url: URL) {
        guard Self.isShelfCopy(url) else { return }
        try? FileManager.default.removeItem(at: url)
    }

    /// Whether the file is one the shelf made itself, and so is the shelf's
    /// to delete when its tile goes.
    static func isShelfCopy(_ url: URL) -> Bool {
        let directory = copiesDirectory.standardizedFileURL.path
        let candidate = url.standardizedFileURL.path
        return candidate.hasPrefix(directory + "/")
    }
}

/// Drives macOS's shared `QLPreviewPanel` for shelf files. Registered via both
/// `NotchPanel` and `AppDelegate` so Quick Look works reliably even when the
/// non-activating notch panel is not the key window.
@MainActor
final class ShelfQuickLook: NSObject, QLPreviewPanelDataSource, QLPreviewPanelDelegate {

    static let shared = ShelfQuickLook()

    private(set) var urls: [URL] = []
    private(set) var currentIndex = 0

    func preview(urls: [URL], startingAt index: Int = 0) {
        let valid = urls.filter { FileManager.default.fileExists(atPath: $0.path) }
        guard !valid.isEmpty else { return }

        self.urls = valid
        self.currentIndex = min(max(index, 0), valid.count - 1)

        guard let panel = QLPreviewPanel.shared() else { return }
        NSApp.activate(ignoringOtherApps: true)
        panel.dataSource = self
        panel.delegate = self
        panel.reloadData()
        panel.currentPreviewItemIndex = self.currentIndex
        if !panel.isVisible {
            panel.makeKeyAndOrderFront(nil)
        }
    }

    func beginControl(_ panel: QLPreviewPanel) {
        panel.dataSource = self
        panel.delegate = self
        panel.reloadData()
        if !urls.isEmpty {
            panel.currentPreviewItemIndex = min(currentIndex, urls.count - 1)
        }
    }

    func endControl(_ panel: QLPreviewPanel) {
        if panel.dataSource === self { panel.dataSource = nil }
        if panel.delegate === self { panel.delegate = nil }
    }

    // MARK: QLPreviewPanelDataSource

    nonisolated func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int {
        MainActor.assumeIsolated { urls.count }
    }

    nonisolated func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> (any QLPreviewItem)! {
        let url: URL? = MainActor.assumeIsolated {
            guard urls.indices.contains(index) else { return nil }
            return urls[index]
        }
        return url as NSURL?
    }
}
