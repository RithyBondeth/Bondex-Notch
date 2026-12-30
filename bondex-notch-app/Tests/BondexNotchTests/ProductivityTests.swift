import Foundation
import EventKit
import XCTest
@testable import BondexNotch

@MainActor
final class FocusTimerTests: XCTestCase {

    private var suiteName: String!
    private var defaults: UserDefaults!

    override func setUp() async throws {
        suiteName = "com.bondex.notch.tests.focus.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        suiteName = nil
    }

    func testStartPauseResumeAndCancel() {
        let timer = FocusTimerService(defaults: defaults, events: EventCenter())

        timer.start(minutes: 25)
        XCTAssertTrue(timer.snapshot.isRunning)
        XCTAssertEqual(timer.snapshot.duration, 25 * 60, accuracy: 0.01)

        timer.pause()
        XCTAssertEqual(timer.snapshot.phase, .paused)
        XCTAssertGreaterThan(timer.snapshot.remaining, 0)

        timer.resume()
        XCTAssertTrue(timer.snapshot.isRunning)

        timer.cancel()
        XCTAssertEqual(timer.snapshot.phase, .idle)
        XCTAssertFalse(timer.snapshot.isActive)
    }

    func testDurationIsClampedToSafeBounds() {
        let timer = FocusTimerService(defaults: defaults, events: EventCenter())
        timer.start(minutes: 0)
        XCTAssertEqual(timer.snapshot.duration, 60, accuracy: 0.01)

        timer.start(minutes: 999)
        XCTAssertEqual(timer.snapshot.duration, 180 * 60, accuracy: 0.01)
        timer.cancel()
    }

    func testPausedTimerRestoresAfterRestart() {
        let original = FocusTimerService(defaults: defaults, events: EventCenter())
        original.start(minutes: 25)
        original.pause()

        let restored = FocusTimerService(defaults: defaults, events: EventCenter())
        XCTAssertEqual(restored.snapshot.phase, .paused)
        XCTAssertEqual(restored.snapshot.duration, 25 * 60, accuracy: 0.01)
        XCTAssertGreaterThan(restored.snapshot.remaining, 0)

        restored.cancel()
    }

    func testRunningTimerRestoresFromItsEndDate() {
        defaults.set(
            Date().addingTimeInterval(10 * 60),
            forKey: "com.bondex.notch.focus.endDate"
        )
        defaults.set(25 * 60.0, forKey: "com.bondex.notch.focus.duration")

        let restored = FocusTimerService(defaults: defaults, events: EventCenter())
        XCTAssertTrue(restored.snapshot.isRunning)
        XCTAssertEqual(restored.snapshot.duration, 25 * 60, accuracy: 0.01)
        XCTAssertGreaterThan(restored.snapshot.remaining, 9 * 60)

        restored.cancel()
    }
}

@MainActor
final class UpcomingMeetingTests: XCTestCase {

    func testMeetingBecomesCompactTenMinutesBeforeStart() {
        let now = Date()
        let meeting = UpcomingMeeting(
            id: "review",
            title: "Review",
            startDate: now.addingTimeInterval(9 * 60),
            endDate: now.addingTimeInterval(69 * 60),
            joinURL: nil
        )
        XCTAssertTrue(meeting.startsSoon(at: now))
        XCTAssertEqual(meeting.relativeString(at: now), "In 9 min")
    }

    func testDistantMeetingStaysOutOfCompactNotch() {
        let now = Date()
        let meeting = UpcomingMeeting(
            id: "later",
            title: "Later",
            startDate: now.addingTimeInterval(90 * 60),
            endDate: now.addingTimeInterval(120 * 60),
            joinURL: nil
        )
        XCTAssertFalse(meeting.startsSoon(at: now))
        XCTAssertTrue(meeting.isRelevantToHome(at: now))
    }

    func testSupportedMeetingLinkIsExtractedFromLocation() {
        let event = EKEvent(eventStore: EKEventStore())
        event.location = "Join at https://meet.google.com/abc-defg-hij"

        XCTAssertEqual(
            UpcomingMeetingService.joinURL(for: event)?.absoluteString,
            "https://meet.google.com/abc-defg-hij"
        )
    }

    func testLookalikeMeetingHostIsRejected() {
        let event = EKEvent(eventStore: EKEventStore())
        event.location = "https://meet.google.com.example.com/steal"

        XCTAssertNil(UpcomingMeetingService.joinURL(for: event))
    }

    func testExpandedMeetingProvidersAndSlackHuddlesAreRecognised() throws {
        for raw in [
            "https://us05web.zoom.us/j/123456",
            "https://agency.zoomgov.com/j/987654",
            "https://meet.google.com/abc-defg-hij",
            "https://teams.microsoft.com/l/meetup-join/123",
            "https://teams.live.com/meet/938472",
            "https://company.webex.com/meet/alex",
            "https://facetime.apple.com/join#v=1",
            "https://whereby.com/standup",
            "https://meet.jit.si/BondexStandup",
            "https://cal.com/video/abc",
            "https://around.co/r/design",
            "https://app.gather.town/app/123/office",
            "https://app.slack.com/huddle/T123/C456"
        ] {
            let url = try XCTUnwrap(URL(string: raw))
            XCTAssertTrue(UpcomingMeetingService.isMeetingURL(url), "\(raw) should match")
        }

        // Ordinary Slack channel/message URLs and lookalikes must stay rejected.
        for raw in [
            "https://app.slack.com/client/T123/C456",
            "https://team.slack.com/archives/C123",
            "https://notzoomgov.com/j/123",
            "https://evil-whereby.com/room",
            "ftp://meet.google.com/abc"
        ] {
            let url = try XCTUnwrap(URL(string: raw))
            XCTAssertFalse(UpcomingMeetingService.isMeetingURL(url), "\(raw) should not match")
        }
    }

    func testCalendarFilteringExcludesSelectedCalendarsOnly() {
        let now = Date()
        let work = UpcomingMeeting(
            id: "1", title: "Standup",
            startDate: now.addingTimeInterval(600),
            endDate: now.addingTimeInterval(1_800),
            joinURL: nil, calendarID: "cal-work"
        )
        let holidays = UpcomingMeeting(
            id: "2", title: "Holiday",
            startDate: now.addingTimeInterval(1_200),
            endDate: now.addingTimeInterval(2_400),
            joinURL: nil, calendarID: "cal-holidays"
        )
        let untagged = UpcomingMeeting(
            id: "3", title: "Quick chat",
            startDate: now.addingTimeInterval(2_000),
            endDate: now.addingTimeInterval(2_600),
            joinURL: nil, calendarID: nil
        )

        let filtered = UpcomingMeetingService.filterMeetings(
            [work, holidays, untagged],
            excluding: ["cal-holidays"]
        )
        XCTAssertEqual(filtered.map(\.id), ["1", "3"])
    }

    func testHexColorConversionProducesSRGBHex() {
        let red = CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)
        XCTAssertEqual(UpcomingMeetingService.hexColor(from: red), "FF0000")
        XCTAssertNil(UpcomingMeetingService.hexColor(from: nil))
    }
}

@MainActor
final class KeepAwakeServiceTests: XCTestCase {

    func testEnableToggleAndReleaseAssertionLifecycle() {
        let tracker = AssertionTracker()
        let events = EventCenter()
        let service = KeepAwakeService(
            events: events,
            acquireAssertion: { tracker.acquire() },
            releaseAssertion: { tracker.release($0) }
        )

        XCTAssertFalse(service.isActive)
        XCTAssertTrue(service.enable())
        XCTAssertTrue(service.isActive)
        XCTAssertEqual(tracker.acquiredCount, 1)
        XCTAssertEqual(tracker.releasedIDs, [])

        // Enabling again while active updates duration without leaking a second assertion.
        XCTAssertTrue(service.enable(duration: 300))
        XCTAssertEqual(tracker.acquiredCount, 1)
        XCTAssertNotNil(service.expiresAt)

        XCTAssertFalse(service.toggle())
        XCTAssertFalse(service.isActive)
        XCTAssertNil(service.expiresAt)
        XCTAssertEqual(tracker.releasedIDs, [1])
    }

    func testTimedKeepAwakeDisablesAndReleasesAutomatically() async throws {
        let tracker = AssertionTracker()
        let service = KeepAwakeService(
            acquireAssertion: { tracker.acquire() },
            releaseAssertion: { tracker.release($0) }
        )

        XCTAssertTrue(service.enable(duration: 0.12))
        XCTAssertTrue(service.isActive)

        try await Task.sleep(nanoseconds: 250_000_000)

        XCTAssertFalse(service.isActive)
        XCTAssertEqual(tracker.releasedIDs, [1])
    }

    func testDeinitReleasesHeldAssertion() {
        let tracker = AssertionTracker()
        var service: KeepAwakeService? = KeepAwakeService(
            acquireAssertion: { tracker.acquire() },
            releaseAssertion: { tracker.release($0) }
        )
        XCTAssertTrue(service?.enable() == true)
        XCTAssertEqual(tracker.releasedIDs, [])

        service = nil
        XCTAssertEqual(tracker.releasedIDs, [1])
    }
}

private final class AssertionTracker: @unchecked Sendable {
    private let lock = NSLock()
    private var nextID: UInt32 = 1
    var acquiredCount = 0
    var releasedIDs: [UInt32] = []

    func acquire() -> UInt32? {
        lock.lock()
        defer { lock.unlock() }
        let id = nextID
        nextID += 1
        acquiredCount += 1
        return id
    }

    func release(_ id: UInt32) {
        lock.lock()
        releasedIDs.append(id)
        lock.unlock()
    }
}

@MainActor
final class SystemHUDServiceTests: XCTestCase {

    func testBatteryHUDOnlyAppearsForPowerTransitions() {
        let service = SystemHUDService()
        var presentations: [SystemHUDPresentation] = []
        service.onPresentation = { presentations.append($0) }

        service.updateBattery(SystemSnapshot(
            batteryLevel: 0.72,
            isCharging: false,
            isPluggedIn: false
        ))
        XCTAssertTrue(presentations.isEmpty, "The first sample is only a baseline")

        service.updateBattery(SystemSnapshot(
            batteryLevel: 0.71,
            isCharging: false,
            isPluggedIn: false
        ))
        XCTAssertTrue(presentations.isEmpty, "Routine discharge should stay quiet")

        service.updateBattery(SystemSnapshot(
            batteryLevel: 0.71,
            isCharging: true,
            isPluggedIn: true
        ))
        XCTAssertEqual(
            presentations.last,
            SystemHUDPresentation(kind: .battery, level: 0.71, detail: "Charging")
        )
    }
}

final class FocusTimerCommandTests: XCTestCase {
    func testParsesFocusCommands() {
        XCTAssertEqual(
            FocusTimerCommand.parse(["BondexNotch", "--focus-start", "45"]),
            .command(.start(minutes: 45))
        )
        XCTAssertEqual(
            FocusTimerCommand.parse(["BondexNotch", "--focus-pause"]),
            .command(.pause)
        )
        XCTAssertEqual(
            FocusTimerCommand.parse(["BondexNotch", "--focus-cancel"]),
            .command(.cancel)
        )
    }

    func testRejectsInvalidFocusDuration() {
        guard case .invalid(let flag, _) = FocusTimerCommand.parse([
            "BondexNotch", "--focus-start", "999"
        ]) else {
            return XCTFail("Expected invalid duration")
        }
        XCTAssertEqual(flag, "--focus-start")
    }
}
