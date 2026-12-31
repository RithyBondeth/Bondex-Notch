import AppKit
import SwiftUI
import XCTest
@testable import BondexNotch

final class ThemeStyleTests: XCTestCase {

    func testEveryThemeStyleHasCompleteDistinctMetadataAndValidColors() {
        let styles = Theme.Style.allCases
        XCTAssertEqual(styles.count, 14)
        XCTAssertEqual(Set(styles.map(\.id)).count, styles.count)
        XCTAssertEqual(Set(styles.map(\.displayName)).count, styles.count)
        XCTAssertEqual(Set(styles.map(\.buddySkin)).count, styles.count)

        let pixelStyles = styles.filter(\.isPixelStyle)
        XCTAssertEqual(pixelStyles.count, 4)
        for style in pixelStyles {
            XCTAssertEqual(style.category, .pixel)
            XCTAssertEqual(style.cardStyle, .pixelBlock)
            XCTAssertEqual(style.meterStyle, .pixelBlocks)
            XCTAssertEqual(style.fontDesign, .monospaced)
            XCTAssertNotNil(style.pixelBadgeLabel)
        }

        for style in styles {
            XCTAssertFalse(style.displayName.isEmpty)
            XCTAssertFalse(style.tagline.isEmpty)
            XCTAssertFalse(style.systemImage.isEmpty)
            XCTAssertFalse(style.searchKeywords.isEmpty)
            XCTAssertNotNil(
                Color(hexRGB: style.defaultAccentHex),
                "Theme \(style.rawValue) has invalid hex \(style.defaultAccentHex)"
            )
        }

        // Every category has at least two curated choices.
        for category in Theme.StyleCategory.allCases {
            let matching = styles.filter { $0.category == category }
            XCTAssertGreaterThanOrEqual(
                matching.count,
                2,
                "Category \(category.displayName) should have at least 2 styles"
            )
        }
    }

    func testBuddySkinPreferenceResolvesThemeOrExplicitOverride() {
        XCTAssertEqual(Theme.BuddySkinPreference.matchTheme.resolved(for: .obsidian), .terracotta)
        XCTAssertEqual(Theme.BuddySkinPreference.matchTheme.resolved(for: .princess), .royalCrown)
        XCTAssertEqual(Theme.BuddySkinPreference.matchTheme.resolved(for: .reactor), .arcDroid)
        XCTAssertEqual(Theme.BuddySkinPreference.matchTheme.resolved(for: .sakura), .sakuraPot)
        XCTAssertEqual(Theme.BuddySkinPreference.matchTheme.resolved(for: .cyberNeon), .cyberBot)
        XCTAssertEqual(Theme.BuddySkinPreference.matchTheme.resolved(for: .pixelArcade), .pixelPet)
        XCTAssertEqual(Theme.BuddySkinPreference.matchTheme.resolved(for: .pixelPastel), .pixelBunny)
        XCTAssertEqual(Theme.BuddySkinPreference.matchTheme.resolved(for: .pixelPocket), .pixelDino)
        XCTAssertEqual(Theme.BuddySkinPreference.matchTheme.resolved(for: .pixelKingdom), .pixelKnight)

        // Explicit override always takes precedence over the theme style.
        XCTAssertEqual(Theme.BuddySkinPreference.royalCrown.resolved(for: .reactor), .royalCrown)
        XCTAssertEqual(Theme.BuddySkinPreference.arcDroid.resolved(for: .princess), .arcDroid)
    }

    func testLegacyPreferencesDecodeCleanlyToDefaultObsidianTheme() throws {
        let legacyJSON = Data("""
        {
          "accent": "ocean",
          "panelStyle": "glass",
          "panelWidth": 560
        }
        """.utf8)

        let decoded = try XCTUnwrap(SettingsStore.decode(legacyJSON))
        XCTAssertEqual(decoded.themeStyle, .obsidian)
        XCTAssertTrue(decoded.themeDecorationsEnabled)
        XCTAssertEqual(decoded.buddySkinOverride, .matchTheme)
        XCTAssertEqual(decoded.accent, .ocean)
        XCTAssertEqual(decoded.panelStyle, .glass)
        XCTAssertEqual(decoded.panelWidth, 560)
    }
}

@MainActor
final class ThemeStyleIntegrationTests: XCTestCase {

    private var suite: String!
    private var defaults: UserDefaults!

    override func setUp() async throws {
        suite = "com.bondex.notch.tests.theme.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suite)
    }

    func testApplyThemeStyleUpdatesCohesiveDefaultsAndRoundTrips() throws {
        let store = SettingsStore(defaults: defaults)
        XCTAssertEqual(store.effectiveThemeStyle, .obsidian)
        XCTAssertEqual(store.effectiveBuddySkin, .terracotta)

        store.applyThemeStyle(.princess)
        XCTAssertEqual(store.preferences.themeStyle, .princess)
        XCTAssertEqual(store.preferences.accent, .custom)
        XCTAssertEqual(store.preferences.customAccentHex, Theme.Style.princess.defaultAccentHex)
        XCTAssertEqual(store.preferences.panelStyle, .glass)
        XCTAssertEqual(store.preferences.bottomCornerRadius, Theme.Style.princess.defaultBottomCornerRadius)
        XCTAssertEqual(store.preferences.motionSpeed, .calm)
        XCTAssertTrue(store.effectiveTheme.isLightSurface)
        XCTAssertEqual(store.effectiveTheme.cardStyle, .royalGem)
        XCTAssertEqual(store.effectiveBuddySkin, .royalCrown)
        XCTAssertEqual(store.effectiveTheme.motif, .starlight)

        // Turning decorations off hides motifs while preserving the palette.
        store.preferences.themeDecorationsEnabled = false
        XCTAssertEqual(store.effectiveTheme.motif, .none)
        XCTAssertEqual(store.effectiveTheme.style, .princess)

        // Manual buddy skin override persists cleanly across export/import.
        store.preferences.buddySkinOverride = .arcDroid
        XCTAssertEqual(store.effectiveBuddySkin, .arcDroid)

        let exported = try store.exportPreferencesJSON()
        let decoded = try XCTUnwrap(SettingsStore.decode(exported))
        XCTAssertEqual(decoded.themeStyle, .princess)
        XCTAssertFalse(decoded.themeDecorationsEnabled)
        XCTAssertEqual(decoded.buddySkinOverride, .arcDroid)

        // Reset restores the clean Obsidian Pro defaults.
        store.resetAppearance()
        XCTAssertEqual(store.preferences.themeStyle, .obsidian)
        XCTAssertTrue(store.preferences.themeDecorationsEnabled)
        XCTAssertEqual(store.preferences.buddySkinOverride, .matchTheme)
        XCTAssertEqual(store.preferences.accent, .graphite)
        XCTAssertEqual(store.effectiveBuddySkin, .terracotta)
    }

    func testSmartProfileCanOverrideThemeStyleNonDestructively() {
        let store = SettingsStore(defaults: defaults)
        store.applyThemeStyle(.sakura)
        XCTAssertEqual(store.effectiveThemeStyle, .sakura)
        XCTAssertEqual(store.effectiveBuddySkin, .sakuraPot)

        let heroProfile = NotchProfile(
            name: "Hero Gaming",
            systemImage: "gamecontroller.fill",
            enabledTabs: [.home, .system, .buddy],
            themeStyle: .reactor,
            accent: .custom,
            panelStyle: .glass,
            panelWidth: 500
        )
        store.preferences.notchProfiles = [heroProfile]
        store.preferences.selectedProfileID = heroProfile.id
        store.preferences.smartProfileMode = .manual

        let profiles = SmartProfileService(settings: store)
        profiles.refresh()

        XCTAssertEqual(store.effectiveThemeStyle, .reactor)
        XCTAssertEqual(store.effectiveTheme.motif, .hudBrackets)
        XCTAssertEqual(store.effectiveBuddySkin, .arcDroid)

        profiles.turnOff()
        profiles.refresh()

        XCTAssertEqual(store.effectiveThemeStyle, .sakura)
        XCTAssertEqual(store.effectiveBuddySkin, .sakuraPot)
    }

    func testCommandPaletteSearchesAndAppliesThemeStylesByPersonaKeywords() throws {
        let environment = AppEnvironment(
            screen: try XCTUnwrap(NSScreen.main),
            defaults: defaults
        )
        environment.activatesServices = false

        environment.commandPalette.query = "princess"
        let princessCommand = try XCTUnwrap(
            environment.commandPaletteResults.first(where: { $0.action == .applyThemeStyle(.princess) })
        )
        environment.execute(princessCommand)
        XCTAssertEqual(environment.settings.effectiveThemeStyle, .princess)

        environment.commandPalette.query = "avenger"
        let reactorCommand = try XCTUnwrap(
            environment.commandPaletteResults.first(where: { $0.action == .applyThemeStyle(.reactor) })
        )
        environment.execute(reactorCommand)
        XCTAssertEqual(environment.settings.effectiveThemeStyle, .reactor)

        environment.commandPalette.query = "pixel"
        let pixelActions = environment.commandPaletteResults.map(\.action)
        XCTAssertTrue(pixelActions.contains(.applyThemeStyle(.pixelArcade)))
        XCTAssertTrue(pixelActions.contains(.applyThemeStyle(.pixelPastel)))
        XCTAssertTrue(pixelActions.contains(.applyThemeStyle(.pixelPocket)))
        XCTAssertTrue(pixelActions.contains(.applyThemeStyle(.pixelKingdom)))

        let pixelCommand = try XCTUnwrap(
            environment.commandPaletteResults.first(where: { $0.action == .applyThemeStyle(.pixelPastel) })
        )
        environment.execute(pixelCommand)
        XCTAssertEqual(environment.settings.effectiveThemeStyle, .pixelPastel)
        XCTAssertTrue(environment.settings.effectiveTheme.isLightSurface)
        XCTAssertEqual(environment.settings.effectiveTheme.cardStyle, .pixelBlock)
        XCTAssertEqual(environment.settings.effectiveTheme.meterStyle, .pixelBlocks)
        XCTAssertEqual(environment.settings.effectiveBuddySkin, .pixelBunny)

        environment.commandPalette.query = "original"
        let originalCommand = try XCTUnwrap(
            environment.commandPaletteResults.first(where: { $0.action == .applyThemeStyle(.obsidian) })
        )
        environment.execute(originalCommand)
        XCTAssertEqual(environment.settings.effectiveThemeStyle, .obsidian)
        XCTAssertEqual(Theme.Style.obsidian.displayName, "Classic Dark")
    }
}
