import Foundation
import UserNotifications

/// Where clicking one of Bondex's own macOS notifications should take the user.
enum NotificationTarget: Equatable, Sendable {
    case openTab(NotchTab)
    case agentAttention(AgentKind)
    case agentFinished(AgentKind)

    private static let kindKey = "bondex.target.kind"
    private static let valueKey = "bondex.target.value"

    var userInfo: [AnyHashable: Any] {
        switch self {
        case let .openTab(tab):
            return [Self.kindKey: "tab", Self.valueKey: tab.rawValue]
        case let .agentAttention(agent):
            return [Self.kindKey: "agentAttention", Self.valueKey: agent.id]
        case let .agentFinished(agent):
            return [Self.kindKey: "agentFinished", Self.valueKey: agent.id]
        }
    }

    init?(userInfo: [AnyHashable: Any]) {
        guard let kind = userInfo[Self.kindKey] as? String,
              let value = userInfo[Self.valueKey] as? String
        else { return nil }
        switch kind {
        case "tab":
            guard let tab = NotchTab(rawValue: value) else { return nil }
            self = .openTab(tab)
        case "agentAttention":
            guard let agent = AgentKind(name: value) else { return nil }
            self = .agentAttention(agent)
        case "agentFinished":
            guard let agent = AgentKind(name: value) else { return nil }
            self = .agentFinished(agent)
        default:
            return nil
        }
    }
}

/// Bridges Bondex's own notifications to and from Notification Center.
///
/// Deliberate limitation: macOS exposes no public API for reading *other*
/// applications' notifications — `UNUserNotificationCenter` is scoped to the
/// calling process, and the Notification Center database is SIP-protected. The
/// Activity widget is therefore a feed of what Bondex itself observes (media,
/// downloads, power, shelf) rather than a mirror of system notifications.
/// This class handles the part that *is* supported: posting Bondex alerts and
/// folding them back into the same feed.
@MainActor
final class NotificationService: NSObject, ObservableObject {

    @Published private(set) var authorizationStatus: UNAuthorizationStatus = .notDetermined

    /// Called on the main actor when the user clicks one of Bondex's
    /// notifications in Notification Center.
    var onOpenTarget: ((NotificationTarget) -> Void)?

    private let events: EventCenter

    /// `UNUserNotificationCenter.current()` raises `NSInternalInconsistencyException`
    /// when the process has no app bundle proxy — which is the case for the bare
    /// SwiftPM executable, `xctest`, and `--render-previews`. Checking both the
    /// bundle identifier and `.app` bundle extension keeps those paths safe, and
    /// the rest of the class degrades to feed-only.
    private lazy var center: UNUserNotificationCenter? = {
        guard Bundle.main.bundleIdentifier != nil,
              Bundle.main.bundleURL.pathExtension == "app" else {
            Log.app.notice("No app bundle; notification posting disabled")
            return nil
        }
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        return center
    }()

    init(events: EventCenter) {
        self.events = events
        super.init()
    }

    func start() {
        Task { await refreshStatus() }
    }

    func requestAuthorization() {
        guard let center else { return }
        Task {
            do {
                _ = try await center.requestAuthorization(options: [.alert, .sound])
            } catch {
                Log.app.error("Notification authorization failed: \(error.localizedDescription)")
            }
            await refreshStatus()
        }
    }

    private func refreshStatus() async {
        guard let center else { return }
        let status: UNAuthorizationStatus = await withCheckedContinuation { continuation in
            center.getNotificationSettings { settings in
                continuation.resume(returning: settings.authorizationStatus)
            }
        }
        authorizationStatus = status
    }

    /// Post an alert *and* record it in the in-app feed, so the two never drift.
    func post(
        title: String,
        subtitle: String? = nil,
        body: String,
        kind: NotchEvent.Kind = .app,
        target: NotificationTarget? = nil
    ) {
        events.post(NotchEvent(kind: kind, title: title, subtitle: body))
        deliver(title: title, subtitle: subtitle, body: body, target: target)
    }

    /// A macOS notification only, for things the feed already has.
    ///
    /// Asks for permission the first time it is needed rather than at launch:
    /// the first agent left waiting is the moment the prompt explains itself.
    func deliver(
        title: String,
        subtitle: String? = nil,
        body: String,
        target: NotificationTarget? = nil
    ) {
        guard let center else { return }
        Task {
            if authorizationStatus == .notDetermined {
                _ = try? await center.requestAuthorization(options: [.alert, .sound])
                await refreshStatus()
            }
            guard authorizationStatus == .authorized else { return }
            let content = UNMutableNotificationContent()
            content.title = title
            if let subtitle, !subtitle.isEmpty { content.subtitle = subtitle }
            content.body = body
            content.sound = .default
            if let target { content.userInfo = target.userInfo }
            try? await center.add(UNNotificationRequest(
                identifier: UUID().uuidString,
                content: content,
                trigger: nil
            ))
        }
    }

    func handleNotificationOpen(_ target: NotificationTarget) {
        onOpenTarget?(target)
    }
}

extension NotificationService: UNUserNotificationCenterDelegate {

    /// Bondex is a background agent, so its own alerts should still appear
    /// while it is "frontmost".
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier else { return }
        let target = NotificationTarget(
            userInfo: response.notification.request.content.userInfo
        ) ?? .openTab(.home)
        await MainActor.run {
            self.handleNotificationOpen(target)
        }
    }
}
