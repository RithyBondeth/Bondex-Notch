import XCTest
@testable import BondexNotch

@MainActor
final class CustomActionServiceTests: XCTestCase {

    func testApplicationActionUsesBundleIdentifierAndFallbackPath() {
        var opened: (String?, String)?
        let service = CustomActionService(
            openApplication: { bundleIdentifier, path in
                opened = (bundleIdentifier, path)
                return true
            },
            runShortcut: { _ in false }
        )
        let action = CustomAction(
            title: "Calculator",
            target: .application(
                bundleIdentifier: "com.apple.calculator",
                path: "/System/Applications/Calculator.app"
            )
        )

        service.perform(action) { _ in nil }

        XCTAssertEqual(opened?.0, "com.apple.calculator")
        XCTAssertEqual(opened?.1, "/System/Applications/Calculator.app")
        XCTAssertEqual(
            service.feedback,
            CustomActionFeedback(message: "Opened Calculator", isError: false)
        )
    }

    func testApplicationFallbackRejectsArbitraryFiles() {
        XCTAssertNil(CustomActionService.fallbackApplicationURL(for: ""))
        XCTAssertNil(CustomActionService.fallbackApplicationURL(for: "/tmp/report.pdf"))
        XCTAssertNil(CustomActionService.fallbackApplicationURL(for: "/tmp/Fake.app"))
        XCTAssertNotNil(CustomActionService.fallbackApplicationURL(
            for: "/System/Applications/Calculator.app"
        ))
    }

    func testShortcutNameIsPassedAsOneArgumentWithoutShellParsing() {
        let name = "Morning; touch /tmp/should-not-run"
        var received: String?
        let service = CustomActionService(
            openApplication: { _, _ in false },
            runShortcut: {
                received = $0
                return true
            }
        )

        service.perform(
            CustomAction(title: "Morning", target: .appleShortcut(name: name))
        ) { _ in nil }

        XCTAssertEqual(received, name)
        XCTAssertEqual(CustomActionService.shortcutArguments(for: name), ["run", name])
    }

    func testWidgetActionReportsItsNewState() {
        let service = CustomActionService(
            openApplication: { _, _ in false },
            runShortcut: { _ in false }
        )
        var toggled: NotchTab?

        service.perform(
            CustomAction(title: "System", target: .toggleWidget(.system))
        ) { tab in
            toggled = tab
            return false
        }

        XCTAssertEqual(toggled, .system)
        XCTAssertEqual(
            service.feedback,
            CustomActionFeedback(message: "System disabled", isError: false)
        )
    }

    func testOpenURLValidationAndExecution() {
        var openedURL: URL?
        let service = CustomActionService(
            openApplication: { _, _ in false },
            runShortcut: { _ in false },
            openURL: { url in
                openedURL = url
                return true
            }
        )

        XCTAssertEqual(
            CustomActionService.validatedWebURL(from: "github.com/RithyBondeth")?.absoluteString,
            "https://github.com/RithyBondeth"
        )
        XCTAssertEqual(CustomActionService.displayHost(for: "https://www.github.com/foo"), "github.com")
        XCTAssertNil(CustomActionService.validatedWebURL(from: "file:///etc/passwd"))
        XCTAssertNil(CustomActionService.validatedWebURL(from: "javascript:alert(1)"))
        XCTAssertNil(CustomActionService.validatedWebURL(from: "not a url"))

        service.perform(
            CustomAction(title: "GitHub", target: .openURL("github.com"))
        ) { _ in nil }

        XCTAssertEqual(openedURL?.absoluteString, "https://github.com")
        XCTAssertEqual(
            service.feedback,
            CustomActionFeedback(message: "Opened GitHub", isError: false)
        )
    }

    func testKeepAwakeActionTogglesAndReportsState() {
        let service = CustomActionService(
            openApplication: { _, _ in false },
            runShortcut: { _ in false }
        )
        var awake = false

        service.perform(
            CustomAction(title: "Keep Awake", target: .keepAwake),
            toggleWidget: { _ in nil },
            toggleKeepAwake: {
                awake.toggle()
                return awake
            }
        )
        XCTAssertTrue(awake)
        XCTAssertEqual(
            service.feedback,
            CustomActionFeedback(message: "Keep Awake on", isError: false)
        )

        service.perform(
            CustomAction(title: "Keep Awake", target: .keepAwake),
            toggleWidget: { _ in nil },
            toggleKeepAwake: {
                awake.toggle()
                return awake
            }
        )
        XCTAssertFalse(awake)
        XCTAssertEqual(
            service.feedback,
            CustomActionFeedback(message: "Keep Awake off", isError: false)
        )
    }

    func testAllTargetKindsRoundTripThroughPreferences() throws {
        let actions = [
            CustomAction(
                title: "Notes",
                target: .application(
                    bundleIdentifier: "com.apple.Notes",
                    path: "/System/Applications/Notes.app"
                )
            ),
            CustomAction(title: "Log water", target: .appleShortcut(name: "Log water")),
            CustomAction(title: "Music", target: .toggleWidget(.music)),
            CustomAction(title: "GitHub", target: .openURL("https://github.com")),
            CustomAction(title: "Keep Awake", target: .keepAwake)
        ]
        var preferences = Preferences()
        preferences.customActions = actions

        let data = try JSONEncoder().encode(preferences)
        let decoded = try JSONDecoder().decode(Preferences.self, from: data)

        XCTAssertEqual(decoded.customActions, actions)
    }
}
