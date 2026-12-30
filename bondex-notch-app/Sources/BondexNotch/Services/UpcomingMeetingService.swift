import AppKit
import EventKit
import Foundation

struct CalendarSummary: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let sourceTitle: String
    let colorHex: String?
}

struct UpcomingMeeting: Identifiable, Equatable {
    let id: String
    let title: String
    let startDate: Date
    let endDate: Date
    let joinURL: URL?
    var calendarID: String? = nil
    var calendarTitle: String? = nil
    var calendarColorHex: String? = nil

    func startsSoon(at date: Date = Date()) -> Bool {
        let interval = startDate.timeIntervalSince(date)
        return endDate > date && interval <= 10 * 60 && interval >= -5 * 60
    }

    func isRelevantToHome(at date: Date = Date()) -> Bool {
        endDate > date && startDate.timeIntervalSince(date) <= 2 * 60 * 60
    }

    func relativeString(at date: Date = Date()) -> String {
        let seconds = Int(startDate.timeIntervalSince(date))
        if seconds <= 0 { return "Now" }
        if seconds < 60 { return "In <1 min" }
        return "In \(Int(ceil(Double(seconds) / 60))) min"
    }

    var startTimeString: String {
        startDate.formatted(date: .omitted, time: .shortened)
    }
}

/// Reads upcoming timed calendar events and keeps event details on device.
/// Calendar access is opt-in and the service is stopped entirely when the
/// meeting widget is disabled.
@MainActor
final class UpcomingMeetingService: ObservableObject {

    @Published private(set) var meeting: UpcomingMeeting?
    /// Remaining timed events on today's calendar, filtered by `excludedCalendarIDs`.
    @Published private(set) var upcomingToday: [UpcomingMeeting] = []
    /// Event calendars available on this Mac once access is granted, for Settings filtering.
    @Published private(set) var availableCalendars: [CalendarSummary] = []
    @Published private(set) var authorizationStatus: EKAuthorizationStatus =
        EKEventStore.authorizationStatus(for: .event)

    var excludedCalendarIDs: Set<String> = [] {
        didSet {
            guard excludedCalendarIDs != oldValue, timer != nil else { return }
            refresh()
        }
    }

    private let store = EKEventStore()
    private var timer: Timer?

    /// Idempotent. Restarting cleared the meeting before re-reading it, which
    /// blinked the compact meeting peek on every preference change.
    func start() {
        guard timer == nil else { return }
        refresh()
        let timer = Timer(timeInterval: 30, repeats: true) { [weak self] _ in
            onMainActor { self?.refresh() }
        }
        timer.tolerance = 5
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        meeting = nil
        upcomingToday = []
    }

    func requestAuthorization() {
        store.requestFullAccessToEvents { [weak self] _, error in
            if let error {
                Log.app.error("Calendar authorization failed: \(error.localizedDescription)")
            }
            onMainActor {
                guard let self else { return }
                self.authorizationStatus = EKEventStore.authorizationStatus(for: .event)
                self.refresh()
            }
        }
    }

    func join(_ meeting: UpcomingMeeting) {
        guard let url = meeting.joinURL else { return }
        NSWorkspace.shared.open(url)
    }

    /// Deterministic data for the offscreen renderer; never called by the app.
    func seedForPreview(
        _ meeting: UpcomingMeeting?,
        upcomingToday: [UpcomingMeeting] = []
    ) {
        self.meeting = meeting
        if !upcomingToday.isEmpty {
            self.upcomingToday = upcomingToday
        } else if let meeting {
            self.upcomingToday = [meeting]
        } else {
            self.upcomingToday = []
        }
    }

    private func refresh() {
        authorizationStatus = EKEventStore.authorizationStatus(for: .event)
        guard authorizationStatus == .fullAccess else {
            meeting = nil
            upcomingToday = []
            availableCalendars = []
            return
        }

        let allCalendars = store.calendars(for: .event)
        let summaries = allCalendars
            .map { calendar in
                CalendarSummary(
                    id: calendar.calendarIdentifier,
                    title: calendar.title,
                    sourceTitle: calendar.source?.title ?? "",
                    colorHex: Self.hexColor(from: calendar.cgColor)
                )
            }
            .sorted { lhs, rhs in
                if lhs.sourceTitle != rhs.sourceTitle {
                    return lhs.sourceTitle.localizedCaseInsensitiveCompare(rhs.sourceTitle) == .orderedAscending
                }
                return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
            }
        if summaries != availableCalendars {
            availableCalendars = summaries
        }

        let includedCalendars = allCalendars.filter {
            !excludedCalendarIDs.contains($0.calendarIdentifier)
        }
        guard !includedCalendars.isEmpty else {
            meeting = nil
            upcomingToday = []
            return
        }

        let now = Date()
        let calendar = Calendar.current
        let endOfToday = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))
            ?? now.addingTimeInterval(24 * 60 * 60)
        let searchEnd = max(endOfToday, now.addingTimeInterval(24 * 60 * 60))

        let predicate = store.predicateForEvents(
            withStart: now.addingTimeInterval(-5 * 60),
            end: searchEnd,
            calendars: includedCalendars
        )
        let candidates = store.events(matching: predicate)
            .filter { !$0.isAllDay && $0.endDate > now }
        let event = Self.preferredEvent(
            in: candidates.map { (start: $0.startDate, end: $0.endDate) },
            now: now
        ).map { candidates[$0] }

        let next = event.map(Self.meeting(from:))
        // Republished on every refresh on purpose: the compact "In 7 min" text
        // is computed when the view renders, and this is what re-renders it.
        meeting = next

        let todayEvents = candidates
            .filter { $0.startDate < endOfToday }
            .sorted { $0.startDate < $1.startDate }
            .prefix(8)
            .map(Self.meeting(from:))
        upcomingToday = Array(todayEvents)
    }

    private static func meeting(from event: EKEvent) -> UpcomingMeeting {
        UpcomingMeeting(
            id: event.eventIdentifier
                ?? "\(event.title ?? "")|\(event.startDate.timeIntervalSince1970)",
            title: event.title?.trimmingCharacters(in: .whitespacesAndNewlines)
                .nilIfEmpty ?? "Untitled meeting",
            startDate: event.startDate,
            endDate: event.endDate,
            joinURL: Self.joinURL(for: event),
            calendarID: event.calendar?.calendarIdentifier,
            calendarTitle: event.calendar?.title,
            calendarColorHex: event.calendar.flatMap { Self.hexColor(from: $0.cgColor) }
        )
    }

    /// Filters meetings against the user's excluded calendar IDs.
    nonisolated static func filterMeetings(
        _ meetings: [UpcomingMeeting],
        excluding excludedIDs: Set<String>
    ) -> [UpcomingMeeting] {
        guard !excludedIDs.isEmpty else { return meetings }
        return meetings.filter { meeting in
            guard let calendarID = meeting.calendarID else { return true }
            return !excludedIDs.contains(calendarID)
        }
    }

    nonisolated static func hexColor(from cgColor: CGColor?) -> String? {
        guard let cgColor,
              let rgb = cgColor.converted(
                  to: CGColorSpace(name: CGColorSpace.sRGB)!,
                  intent: .defaultIntent,
                  options: nil
              ),
              let components = rgb.components,
              components.count >= 3
        else { return nil }
        let r = Int((min(max(components[0], 0), 1) * 255).rounded())
        let g = Int((min(max(components[1], 0), 1) * 255).rounded())
        let b = Int((min(max(components[2], 0), 1) * 255).rounded())
        return String(format: "%02X%02X%02X", r, g, b)
    }

    /// Which of the day's remaining timed events to surface.
    ///
    /// Not simply the earliest start: a long block that began an hour ago (an
    /// afternoon "focus" event, or a meeting that overran) would otherwise hide
    /// the meeting that starts in five minutes for as long as it lasted, since
    /// it sorts first and is too old to count as starting soon. An event that
    /// started at most five minutes ago, or has yet to start, wins; one already
    /// well under way is shown only when nothing else is coming.
    nonisolated static func preferredEvent(
        in events: [(start: Date, end: Date)],
        now: Date
    ) -> Int? {
        let ordered = events.indices
            .filter { events[$0].end > now }
            .sorted { events[$0].start < events[$1].start }
        let recentCutoff = now.addingTimeInterval(-5 * 60)
        return ordered.first { events[$0].start >= recentCutoff } ?? ordered.first
    }

    /// Cached once rather than rebuilt inside every 30-second calendar refresh.
    private static let linkDetector: NSDataDetector? = try? NSDataDetector(
        types: NSTextCheckingResult.CheckingType.link.rawValue
    )

    private static let meetingHosts: [String] = [
        "zoom.us",
        "zoomgov.com",
        "meet.google.com",
        "teams.microsoft.com",
        "teams.live.com",
        "webex.com",
        "facetime.apple.com",
        "whereby.com",
        "meet.jit.si",
        "cal.com",
        "around.co",
        "gather.town"
    ]

    /// Internal so meeting-link extraction can be verified without requesting
    /// access to the user's real calendar in tests.
    static func joinURL(for event: EKEvent) -> URL? {
        if let url = event.url, isWebURL(url) { return url }

        guard let detector = linkDetector else { return nil }
        for text in [event.location, event.notes].compactMap({ $0 }) {
            let range = NSRange(text.startIndex..., in: text)
            let urls = detector.matches(in: text, range: range).compactMap(\.url)
            if let url = urls.first(where: isMeetingURL) { return url }
        }
        return nil
    }

    private static func isWebURL(_ url: URL) -> Bool {
        url.scheme == "https" || url.scheme == "http"
    }

    static func isMeetingURL(_ url: URL) -> Bool {
        guard isWebURL(url), let host = url.host?.lowercased() else { return false }
        if meetingHosts.contains(where: { host == $0 || host.hasSuffix(".\($0)") }) {
            return true
        }
        if (host == "app.slack.com" || host.hasSuffix(".slack.com")),
           url.path.lowercased().hasPrefix("/huddle") {
            return true
        }
        return false
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
