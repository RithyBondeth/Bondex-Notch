import AppKit
import ImageIO
import Foundation
import UniformTypeIdentifiers

/// Automatically clears macOS's system clipboard after a chosen period while
/// keeping Bondex Notch's in-memory session history intact.
enum ClipboardAutoClear: String, CaseIterable, Codable, Identifiable, Sendable {
    case off
    case after1Minute
    case after5Minutes
    case after15Minutes
    case onSleepOrLock

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .off: return "Off"
        case .after1Minute: return "After 1 minute"
        case .after5Minutes: return "After 5 minutes"
        case .after15Minutes: return "After 15 minutes"
        case .onSleepOrLock: return "On sleep or screen lock"
        }
    }

    var delaySeconds: TimeInterval? {
        switch self {
        case .after1Minute: return 60
        case .after5Minutes: return 300
        case .after15Minutes: return 900
        case .off, .onSleepOrLock: return nil
        }
    }
}

/// Pure tracking-parameter sanitizer for copied web links.
enum ClipboardURLCleaner {
    private static let exactTrackingKeys: Set<String> = [
        "fbclid", "gclid", "gbraid", "wbraid", "dclid", "msclkid", "yclid",
        "ttclid", "twclid", "li_fat_id", "mc_cid", "mc_eid", "igshid", "igsh",
        "si", "ref_src", "ref_url", "spm", "_hsenc", "_hsmi", "mkt_tok",
        "vero_id", "oly_enc_id", "oly_anon_id", "s_cid", "rb_clickid",
        "wickedid", "epik", "scid", "feature", "pp"
    ]

    /// Strips tracking query parameters from an `http`/`https` URL.
    /// Returns `nil` when the string is not a web URL or already has no
    /// tracking parameters.
    nonisolated static func clean(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              !trimmed.contains(where: \.isWhitespace),
              var components = URLComponents(string: trimmed),
              let scheme = components.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = components.host, !host.isEmpty,
              let queryItems = components.queryItems, !queryItems.isEmpty
        else { return nil }

        let kept = queryItems.filter { !isTrackingParameter($0.name) }
        guard kept.count < queryItems.count else { return nil }

        components.queryItems = kept.isEmpty ? nil : kept
        return components.url?.absoluteString
    }

    nonisolated static func isTrackingParameter(_ name: String) -> Bool {
        let lower = name.lowercased()
        if lower.hasPrefix("utm_") || lower.hasPrefix("mtm_") { return true }
        return exactTrackingKeys.contains(lower)
    }

    /// Strips invisible formatting / zero-width characters and normalizes
    /// rich-text Unicode line separators into plain UTF-8 newlines.
    nonisolated static func normalizePlainText(_ text: String) -> String {
        text
            .replacingOccurrences(of: "\u{2028}", with: "\n")
            .replacingOccurrences(of: "\u{2029}", with: "\n\n")
            .replacingOccurrences(of: "\u{FEFF}", with: "")
            .replacingOccurrences(of: "\u{200B}", with: "")
            .replacingOccurrences(of: "\u{00A0}", with: " ")
    }
}

enum ClipboardContent: Equatable {
    case text(String)
    case image(data: Data, type: NSPasteboard.PasteboardType)
}

struct ClipboardHistoryItem: Identifiable, Equatable {
    let id: UUID
    var content: ClipboardContent
    var copiedAt: Date
    var isPinned: Bool

    init(
        id: UUID = UUID(),
        content: ClipboardContent,
        copiedAt: Date = Date(),
        isPinned: Bool = false
    ) {
        self.id = id
        self.content = content
        self.copiedAt = copiedAt
        self.isPinned = isPinned
    }

    var title: String {
        switch content {
        case let .text(value):
            let oneLine = value
                .components(separatedBy: .whitespacesAndNewlines)
                .filter { !$0.isEmpty }
                .joined(separator: " ")
            return oneLine.isEmpty ? "Text" : oneLine
        case .image:
            return "Image"
        }
    }

    private static func isWebLink(_ value: String) -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              !trimmed.contains(where: \.isWhitespace),
              let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = url.host, !host.isEmpty
        else { return false }
        return true
    }

    var isLink: Bool {
        guard case let .text(value) = content else { return false }
        return Self.isWebLink(value)
    }

    var linkURL: URL? {
        guard case let .text(value) = content, Self.isWebLink(value) else { return nil }
        return URL(string: value.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    /// Non-nil when this item is a web URL carrying removable tracking parameters.
    var cleanedURL: String? {
        guard case let .text(value) = content else { return nil }
        return ClipboardURLCleaner.clean(value)
    }

    var detail: String {
        switch content {
        case let .text(value):
            if Self.isWebLink(value) { return "Link" }
            return "Text · \(value.count) character\(value.count == 1 ? "" : "s")"
        case let .image(data, _):
            return "Image · \(Int64(data.count).formattedBytes)"
        }
    }

    var systemImage: String {
        switch content {
        case let .text(value):
            return Self.isWebLink(value) ? "link" : "text.alignleft"
        case .image:
            return "photo"
        }
    }

    func matches(_ query: String) -> Bool {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return true }
        return title.localizedCaseInsensitiveContains(needle)
            || detail.localizedCaseInsensitiveContains(needle)
    }
}

/// Session-local clipboard history. Nothing captured here is written to disk.
/// Password managers can mark entries as concealed or transient; those entries
/// are deliberately ignored.
/// Whether macOS lets Bondex read what is copied, from macOS 15.4's
/// pasteboard privacy.
enum ClipboardAccess: Equatable {
    /// Reads go through without asking: always the case before macOS 15.4,
    /// and afterwards once the user sets Bondex to Allow.
    case allowed
    /// macOS has not asked yet. The first read raises its alert, and lists
    /// Bondex in System Settings where it can be allowed for good.
    case notYetAsked
    /// macOS asks on every read — for a history that reads on every copy, an
    /// alert each time something is copied.
    case asksEveryTime
    /// The user turned access off.
    case denied

    @MainActor
    static func current(for pasteboard: NSPasteboard) -> ClipboardAccess {
        guard #available(macOS 15.4, *) else { return .allowed }
        switch pasteboard.accessBehavior {
        case .alwaysAllow: return .allowed
        case .default: return .notYetAsked
        case .ask: return .asksEveryTime
        case .alwaysDeny: return .denied
        @unknown default: return .asksEveryTime
        }
    }
}

@MainActor
final class ClipboardHistoryService: ObservableObject {
    @Published private(set) var items: [ClipboardHistoryItem] = []
    @Published private(set) var isPaused = false
    /// Background capture only reads while this is `.allowed`. Otherwise it
    /// watches the change count — which macOS does not treat as reading — and
    /// leaves the contents alone, rather than raise an alert on every copy or
    /// fail silently.
    @Published private(set) var access: ClipboardAccess = .allowed

    private static let ignoredTypes = Set([
        NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType"),
        NSPasteboard.PasteboardType("org.nspasteboard.TransientType"),
        NSPasteboard.PasteboardType("org.nspasteboard.AutoGeneratedType")
    ])
    private static let imageTypes: [NSPasteboard.PasteboardType] = [
        .png,
        NSPasteboard.PasteboardType(UTType.jpeg.identifier),
        .tiff
    ]
    private static let maximumTextLength = 100_000
    private static let maximumImageBytes = 20 * 1_024 * 1_024
    /// Images are kept in memory, and thirty full-screen screenshots of a 5K
    /// display is well over half a gigabyte for a menu-bar utility. Past this
    /// total the oldest unpinned images are let go; text is never evicted for it.
    static let imageBudgetBytes = 80 * 1_024 * 1_024
    nonisolated private static let textTypes: Set<NSPasteboard.PasteboardType> = [
        .string,
        NSPasteboard.PasteboardType("public.utf8-plain-text"),
        .rtf,
        .html
    ]

    private let pasteboard: NSPasteboard
    private let capacity: Int
    private var observedChangeCount: Int
    private var timer: Timer?
    private var autoClearWorkItem: DispatchWorkItem?
    private let thumbnails = NSCache<NSUUID, NSImage>()

    /// Policy controlling automatic clearing of the system pasteboard.
    var autoClearPolicy: ClipboardAutoClear = .off {
        didSet {
            guard autoClearPolicy != oldValue else { return }
            if autoClearPolicy.delaySeconds == nil {
                cancelAutoClearTimer()
            }
        }
    }

    /// When true, newly captured web links with tracking parameters are
    /// automatically sanitized in both history and the system pasteboard.
    var autoCleanCopiedURLs = false

    private let readAccess: @MainActor (NSPasteboard) -> ClipboardAccess

    init(
        pasteboard: NSPasteboard = .general,
        capacity: Int = 30,
        readAccess: @escaping @MainActor (NSPasteboard) -> ClipboardAccess = { ClipboardAccess.current(for: $0) }
    ) {
        self.pasteboard = pasteboard
        self.capacity = max(capacity, 1)
        self.readAccess = readAccess
        self.observedChangeCount = pasteboard.changeCount
    }

    var isEmpty: Bool { items.isEmpty }

    func start(interval: TimeInterval = 0.65) {
        guard timer == nil else { return }
        refreshAccess()
        observedChangeCount = pasteboard.changeCount
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            onMainActor { self?.captureIfChanged() }
        }
        timer.tolerance = min(interval * 0.25, 0.2)
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        cancelAutoClearTimer()
    }

    func refreshAccess() {
        let next = readAccess(pasteboard)
        if next != access { access = next }
    }

    /// Reads the clipboard once, in answer to the user asking for history.
    ///
    /// That read is what makes macOS ask for the first time and list Bondex
    /// under Privacy & Security, where it can be set to Allow — Bondex cannot
    /// be allowed there until it has asked once.
    func requestAccess() {
        _ = pasteboard.types
        _ = pasteboard.string(forType: .string)
        refreshAccess()
        if access == .allowed {
            observedChangeCount = pasteboard.changeCount
            if !isPaused, !containsIgnoredType, let content = readContent() { insert(content) }
        }
    }

    func openPrivacySettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy") else {
            return
        }
        NSWorkspace.shared.open(url)
    }

    func setPaused(_ paused: Bool) {
        guard isPaused != paused else { return }
        isPaused = paused
        // Do not ingest everything copied while capture was paused.
        observedChangeCount = pasteboard.changeCount
    }

    func togglePaused() {
        setPaused(!isPaused)
    }

    /// Public for deterministic tests and for an immediate refresh when the
    /// widget becomes active. Normal capture is driven by the timer.
    func captureIfChanged() {
        let changeCount = pasteboard.changeCount
        guard changeCount != observedChangeCount else { return }
        observedChangeCount = changeCount
        // Checked on every copy: the user may have allowed access in System
        // Settings since the last one.
        refreshAccess()
        guard access == .allowed, !isPaused, !containsIgnoredType else { return }
        guard var content = readContent() else { return }

        if autoCleanCopiedURLs,
           case let .text(raw) = content,
           let cleaned = ClipboardURLCleaner.clean(raw) {
            content = .text(cleaned)
            pasteboard.clearContents()
            pasteboard.setString(cleaned, forType: .string)
            observedChangeCount = pasteboard.changeCount
        }

        insert(content)
        scheduleAutoClearIfNeeded()
    }

    func copy(_ item: ClipboardHistoryItem) {
        pasteboard.clearContents()
        switch item.content {
        case let .text(value):
            pasteboard.setString(value, forType: .string)
        case let .image(data, type):
            pasteboard.setData(data, forType: type)
        }
        observedChangeCount = pasteboard.changeCount
        touch(item.id)
        scheduleAutoClearIfNeeded()
    }

    /// Copies the item's text normalized as pure plain UTF-8 text without
    /// invisible formatting characters or rich pasteboard types.
    @discardableResult
    func copyPlainText(_ item: ClipboardHistoryItem) -> Bool {
        guard case let .text(value) = item.content else { return false }
        let normalized = ClipboardURLCleaner.normalizePlainText(value)
        pasteboard.clearContents()
        pasteboard.setString(normalized, forType: .string)
        observedChangeCount = pasteboard.changeCount
        touch(item.id)
        scheduleAutoClearIfNeeded()
        return true
    }

    /// Copies a link item with tracking parameters stripped, and updates the
    /// saved item so future copies stay clean too.
    @discardableResult
    func copyCleanURL(_ item: ClipboardHistoryItem) -> String? {
        guard let cleaned = item.cleanedURL else { return nil }
        pasteboard.clearContents()
        pasteboard.setString(cleaned, forType: .string)
        observedChangeCount = pasteboard.changeCount
        if let index = items.firstIndex(where: { $0.id == item.id }) {
            items[index].content = .text(cleaned)
            items[index].copiedAt = Date()
            sortItems()
        }
        scheduleAutoClearIfNeeded()
        return cleaned
    }

    /// Clears macOS's system pasteboard without erasing Bondex's saved history.
    func clearSystemPasteboard() {
        cancelAutoClearTimer()
        pasteboard.clearContents()
        observedChangeCount = pasteboard.changeCount
    }

    /// Invoked on display sleep or screen lock when the user has enabled
    /// sleep/lock clipboard auto-clear.
    func handleSleepOrLock() {
        guard autoClearPolicy == .onSleepOrLock else { return }
        clearSystemPasteboard()
    }

    private func scheduleAutoClearIfNeeded() {
        cancelAutoClearTimer()
        guard let delay = autoClearPolicy.delaySeconds else { return }
        let work = DispatchWorkItem { [weak self] in
            self?.clearSystemPasteboard()
        }
        autoClearWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func cancelAutoClearTimer() {
        autoClearWorkItem?.cancel()
        autoClearWorkItem = nil
    }

    func togglePinned(_ item: ClipboardHistoryItem) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[index].isPinned.toggle()
        sortItems()
    }

    func remove(_ item: ClipboardHistoryItem) {
        items.removeAll { $0.id == item.id }
        thumbnails.removeObject(forKey: item.id as NSUUID)
    }

    func clear() {
        items.removeAll()
        thumbnails.removeAllObjects()
    }

    /// A small decoded copy of an image item for its list row.
    ///
    /// Decoding the stored bytes in the row's `body` re-decoded a full-size
    /// image — a screenshot can be tens of megapixels — on every re-render and
    /// every scroll step, for a 25pt square.
    func thumbnail(for item: ClipboardHistoryItem) -> NSImage? {
        guard case let .image(data, _) = item.content else { return nil }
        let key = item.id as NSUUID
        if let cached = thumbnails.object(forKey: key) { return cached }

        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 96
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { return nil }
        let thumbnail = NSImage(
            cgImage: image,
            size: NSSize(width: image.width, height: image.height)
        )
        thumbnails.setObject(thumbnail, forKey: key)
        return thumbnail
    }

    func seedForPreview(_ samples: [ClipboardHistoryItem]) {
        items = samples
        sortItems()
        trimToCapacity()
    }

    private var containsIgnoredType: Bool {
        !Set(pasteboard.types ?? []).isDisjoint(with: Self.ignoredTypes)
    }

    private func readContent() -> ClipboardContent? {
        let types = pasteboard.types ?? []
        // A file copied in Finder carries its icon as a TIFF and its name as
        // text. Neither is what was copied — the file is — and recording the
        // icon as an "Image" entry was just noise.
        guard !types.contains(.fileURL) else { return nil }

        let text = pasteboard.string(forType: .string).flatMap { value -> String? in
            guard !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  value.count <= Self.maximumTextLength else { return nil }
            return value
        }
        if let text, !Self.prefersImage(in: types) { return .text(text) }

        for type in Self.imageTypes {
            if let data = pasteboard.data(forType: type),
               !data.isEmpty,
               data.count <= Self.maximumImageBytes {
                return .image(data: data, type: type)
            }
        }
        return text.map(ClipboardContent.text)
    }

    /// Whether the source app offers an image ahead of any text.
    ///
    /// Pasteboard types are listed in the source's order of preference. Office
    /// and iWork attach a picture of copied text or cells as a courtesy for
    /// apps that cannot read their formats; taking any image first recorded
    /// those copies as "Image" and lost the text. A screenshot or an image
    /// copied from a browser lists the image first, and stays an image.
    nonisolated static func prefersImage(in types: [NSPasteboard.PasteboardType]) -> Bool {
        let imageTypes: Set<NSPasteboard.PasteboardType> = [
            .png, .tiff, NSPasteboard.PasteboardType(UTType.jpeg.identifier)
        ]
        guard let firstImage = types.firstIndex(where: imageTypes.contains) else { return false }
        guard let firstText = types.firstIndex(where: textTypes.contains) else { return true }
        return firstImage < firstText
    }

    private func insert(_ content: ClipboardContent) {
        if let index = items.firstIndex(where: { $0.content == content }) {
            var existing = items.remove(at: index)
            existing.copiedAt = Date()
            items.append(existing)
        } else {
            items.append(ClipboardHistoryItem(content: content))
        }
        sortItems()
        trimToCapacity()
    }

    private func touch(_ id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].copiedAt = Date()
        sortItems()
    }

    private func sortItems() {
        items.sort {
            if $0.isPinned != $1.isPinned { return $0.isPinned }
            return $0.copiedAt > $1.copiedAt
        }
    }

    private func trimToCapacity() {
        if items.count > capacity {
            items.removeLast(items.count - capacity)
        }

        // Newest first, so the walk keeps recent images and drops old ones.
        var imageBytes = 0
        items.removeAll { item in
            guard case let .image(data, _) = item.content else { return false }
            imageBytes += data.count
            return imageBytes > Self.imageBudgetBytes && !item.isPinned
        }
    }
}
