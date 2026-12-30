import Foundation
import IOKit.pwr_mgt

enum KeepAwakeDuration: Equatable, Identifiable, CaseIterable {
    case indefinite
    case minutes(Int)

    static let allCases: [KeepAwakeDuration] = [
        .indefinite,
        .minutes(15),
        .minutes(30),
        .minutes(60),
        .minutes(120)
    ]

    var id: String {
        switch self {
        case .indefinite: return "indefinite"
        case let .minutes(m): return "\(m)m"
        }
    }

    var title: String {
        switch self {
        case .indefinite: return "Indefinitely"
        case let .minutes(m) where m < 60: return "\(m) minutes"
        case let .minutes(m) where m == 60: return "1 hour"
        case let .minutes(m): return "\(m / 60) hours"
        }
    }

    var seconds: TimeInterval? {
        switch self {
        case .indefinite: return nil
        case let .minutes(m): return TimeInterval(m * 60)
        }
    }
}

/// Prevents the Mac display from idling to sleep using IOKit's public
/// `IOPMAssertionCreateWithName` API (the same mechanism as `caffeinate -d`).
///
/// Requires zero macOS permissions and guarantees the assertion is released
/// when disabled, expired, or when Bondex quits.
@MainActor
final class KeepAwakeService: ObservableObject {

    typealias AssertionAcquirer = @Sendable () -> UInt32?
    typealias AssertionReleaser = @Sendable (UInt32) -> Void

    @Published private(set) var isActive = false
    @Published private(set) var expiresAt: Date?

    private let acquireAssertion: AssertionAcquirer
    private let releaseAssertion: AssertionReleaser
    private let clock: @Sendable () -> Date
    private let events: EventCenter?
    private let holder = AssertionHolder()
    private var expiryTimer: Timer?

    convenience init(events: EventCenter? = nil) {
        self.init(
            events: events,
            acquireAssertion: KeepAwakeService.createSystemAssertion,
            releaseAssertion: KeepAwakeService.releaseSystemAssertion,
            clock: Date.init
        )
    }

    init(
        events: EventCenter? = nil,
        acquireAssertion: @escaping AssertionAcquirer,
        releaseAssertion: @escaping AssertionReleaser,
        clock: @escaping @Sendable () -> Date = Date.init
    ) {
        self.events = events
        self.acquireAssertion = acquireAssertion
        self.releaseAssertion = releaseAssertion
        self.clock = clock
    }

    deinit {
        if let id = holder.take() {
            releaseAssertion(id)
        }
    }

    @discardableResult
    func enable(duration: TimeInterval? = nil) -> Bool {
        if holder.id == nil {
            guard let id = acquireAssertion() else { return false }
            holder.set(id)
        }

        expiryTimer?.invalidate()
        expiryTimer = nil

        if let duration, duration > 0 {
            let deadline = clock().addingTimeInterval(duration)
            expiresAt = deadline
            let timer = Timer(timeInterval: duration, repeats: false) { [weak self] _ in
                onMainActor { self?.disable(silent: false, reason: "Keep Awake finished") }
            }
            timer.tolerance = min(duration * 0.05, 5)
            RunLoop.main.add(timer, forMode: .common)
            expiryTimer = timer
        } else {
            expiresAt = nil
        }

        let wasActive = isActive
        isActive = true
        if !wasActive {
            let subtitle = expiresAt.map { "For \(Self.durationLabel(from: clock(), to: $0))" }
                ?? "Display won’t sleep"
            events?.post(NotchEvent(
                kind: .system,
                title: "Keep Awake on",
                subtitle: subtitle
            ))
        }
        return true
    }

    func disable(silent: Bool = false, reason: String? = nil) {
        expiryTimer?.invalidate()
        expiryTimer = nil
        let hadAssertion = holder.take().map { id -> Bool in
            releaseAssertion(id)
            return true
        } ?? false
        let wasActive = isActive || hadAssertion
        isActive = false
        expiresAt = nil
        if wasActive, !silent {
            events?.post(NotchEvent(
                kind: .system,
                title: reason ?? "Keep Awake off",
                subtitle: "Normal sleep restored"
            ))
        }
    }

    @discardableResult
    func toggle(duration: TimeInterval? = nil) -> Bool {
        if isActive {
            disable()
            return false
        } else {
            return enable(duration: duration)
        }
    }

    func statusLabel(at now: Date = Date()) -> String {
        guard isActive else { return "Off" }
        guard let expiresAt else { return "On" }
        let remaining = max(expiresAt.timeIntervalSince(now), 0)
        guard remaining > 0 else { return "Off" }
        return remaining.countdownString
    }

    private nonisolated static func durationLabel(from start: Date, to end: Date) -> String {
        max(end.timeIntervalSince(start), 60).countdownString
    }

    private nonisolated static func createSystemAssertion() -> UInt32? {
        var assertionID: IOPMAssertionID = 0
        let result = IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            "Bondex Notch Keep Awake" as CFString,
            &assertionID
        )
        guard result == kIOReturnSuccess else {
            Log.app.error("Failed to create Keep Awake assertion (IOReturn \(result))")
            return nil
        }
        return assertionID
    }

    private nonisolated static func releaseSystemAssertion(_ id: UInt32) {
        _ = IOPMAssertionRelease(IOPMAssertionID(id))
    }
}

/// Thread-safe box so `deinit` can release any active IOKit power assertion
/// cleanly under Swift 6 strict concurrency.
private final class AssertionHolder: @unchecked Sendable {
    private let lock = NSLock()
    private var value: UInt32?

    var id: UInt32? {
        lock.lock()
        defer { lock.unlock() }
        return value
    }

    func set(_ newValue: UInt32) {
        lock.lock()
        value = newValue
        lock.unlock()
    }

    func take() -> UInt32? {
        lock.lock()
        defer { lock.unlock() }
        let current = value
        value = nil
        return current
    }
}
