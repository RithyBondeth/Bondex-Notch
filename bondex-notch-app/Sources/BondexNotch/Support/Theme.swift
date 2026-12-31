import AppKit
import SwiftUI

/// Visual vocabulary and full-notch Theme Style system for Bondex Notch.
///
/// Themes transform the entire notch surface: panel material and polarity
/// (dark stealth/neon/armor worlds as well as luminous pastel/pearl/metallic
/// light worlds), procedural backdrop textures & animations, custom card
/// geometry, tab bar chrome, buttons, meters, and matching Wellness Buddy skins.
enum Theme {

    // MARK: Palette

    enum Accent: String, CaseIterable, Codable, Identifiable, Sendable {
        case graphite
        case ocean
        case sunset
        case forest
        case violet
        case custom

        var id: String { rawValue }

        var displayName: String {
            switch self {
            case .graphite: return "Graphite"
            case .ocean: return "Ocean"
            case .sunset: return "Sunset"
            case .forest: return "Forest"
            case .violet: return "Violet"
            case .custom: return "Custom"
            }
        }

        var color: Color {
            switch self {
            case .graphite: return Color(red: 0.78, green: 0.80, blue: 0.83)
            case .ocean: return Color(red: 0.29, green: 0.62, blue: 0.98)
            case .sunset: return Color(red: 0.99, green: 0.45, blue: 0.34)
            case .forest: return Color(red: 0.32, green: 0.80, blue: 0.55)
            case .violet: return Color(red: 0.68, green: 0.47, blue: 0.98)
            case .custom: return .white
            }
        }
    }

    enum PanelStyle: String, CaseIterable, Codable, Identifiable, Sendable {
        case black
        case gradient
        case glass
        case tinted

        var id: String { rawValue }

        var displayName: String {
            switch self {
            case .black: return "Pure black"
            case .gradient: return "Soft gradient"
            case .glass: return "Liquid glass"
            case .tinted: return "Accent tint"
            }
        }
    }

    // MARK: Curated Theme Styles

    struct RGB: Equatable, Sendable {
        let r: Double
        let g: Double
        let b: Double

        var color: Color { Color(red: r, green: g, blue: b) }

        func adjusted(by delta: Double) -> Color {
            Color(
                red: min(max(r + delta, 0), 1),
                green: min(max(g + delta, 0), 1),
                blue: min(max(b + delta, 0), 1)
            )
        }
    }

    enum StyleCategory: String, CaseIterable, Codable, Identifiable, Sendable {
        case minimal
        case pixel
        case hero
        case royal
        case cozy

        var id: String { rawValue }

        var displayName: String {
            switch self {
            case .minimal: return "Minimal & Pro"
            case .pixel: return "Pixel & 8-Bit"
            case .hero: return "Hero & Sci-Fi"
            case .royal: return "Royal & Aesthetic"
            case .cozy: return "Cozy & Nature"
            }
        }

        var systemImage: String {
            switch self {
            case .minimal: return "circle.lefthalf.filled"
            case .pixel: return "gamecontroller.fill"
            case .hero: return "bolt.shield.fill"
            case .royal: return "sparkles"
            case .cozy: return "leaf.fill"
            }
        }
    }

    /// Surface architecture & geometry for cards inside the expanded notch.
    enum CardStyle: String, CaseIterable, Codable, Identifiable, Sendable {
        case standard
        case chamferedHUD
        case cyberCut
        case pixelBlock
        case tactical
        case royalGem
        case pillowySoft
        case editorialLuxury
        case crystalline

        var id: String { rawValue }

        var cornerRadius: CGFloat {
            switch self {
            case .standard: return 13
            case .chamferedHUD: return 8
            case .cyberCut: return 9
            case .pixelBlock: return 2
            case .tactical: return 6
            case .royalGem: return 17
            case .pillowySoft: return 19
            case .editorialLuxury: return 11
            case .crystalline: return 15
            }
        }

        var tabTrayRadius: CGFloat {
            switch self {
            case .pixelBlock: return 2
            case .chamferedHUD, .cyberCut, .tactical: return 7
            case .royalGem, .pillowySoft: return 15
            case .editorialLuxury: return 9
            case .standard, .crystalline: return 11
            }
        }

        var tabTileRadius: CGFloat {
            switch self {
            case .pixelBlock: return 1.5
            case .chamferedHUD, .cyberCut, .tactical: return 5
            case .royalGem, .pillowySoft: return 12
            case .editorialLuxury: return 7
            case .standard, .crystalline: return 8
            }
        }
    }

    enum MeterStyle: String, CaseIterable, Codable, Identifiable, Sendable {
        case smooth
        case segmentedHUD
        case dualNeon
        case royalShimmer
        case pixelBlocks

        var id: String { rawValue }
    }

    enum Motif: String, CaseIterable, Codable, Identifiable, Sendable {
        case none
        case metallicSheen
        case hudBrackets
        case stealthChevrons
        case neonPulse
        case pixelArcade
        case pixelPastel
        case pixelPocket
        case pixelKingdom
        case starlight
        case sakuraPetals
        case champagneGlow
        case organicAura
        case fireflies

        var id: String { rawValue }
    }

    enum BuddySkin: String, CaseIterable, Codable, Identifiable, Sendable {
        case terracotta
        case slate
        case arcDroid
        case stealthBot
        case cyberBot
        case pixelPet
        case pixelBunny
        case pixelDino
        case pixelKnight
        case royalCrown
        case sakuraPot
        case roseCeramic
        case matchaPot
        case enchantedSprout

        var id: String { rawValue }

        var displayName: String {
            switch self {
            case .terracotta: return "Classic Sprout"
            case .slate: return "Titanium Eucalyptus"
            case .arcDroid: return "Reactor Droid"
            case .stealthBot: return "Shadow Sentinel"
            case .cyberBot: return "Cyber Neon Bot"
            case .pixelPet: return "8-Bit Pixel Pet"
            case .pixelBunny: return "Pixel Pastel Bunny"
            case .pixelDino: return "Pocket Pixel Dino"
            case .pixelKnight: return "Pixel Slime Knight"
            case .royalCrown: return "Starlight Tiara"
            case .sakuraPot: return "Sakura Kitty"
            case .roseCeramic: return "Champagne Blossom"
            case .matchaPot: return "Matcha Sprout"
            case .enchantedSprout: return "Enchanted Sprout"
            }
        }
    }

    enum BuddySkinPreference: String, CaseIterable, Codable, Identifiable, Sendable {
        case matchTheme
        case terracotta
        case slate
        case arcDroid
        case stealthBot
        case cyberBot
        case pixelPet
        case pixelBunny
        case pixelDino
        case pixelKnight
        case royalCrown
        case sakuraPot
        case roseCeramic
        case matchaPot
        case enchantedSprout

        var id: String { rawValue }

        var displayName: String {
            switch self {
            case .matchTheme: return "Match theme style"
            case .terracotta: return BuddySkin.terracotta.displayName
            case .slate: return BuddySkin.slate.displayName
            case .arcDroid: return BuddySkin.arcDroid.displayName
            case .stealthBot: return BuddySkin.stealthBot.displayName
            case .cyberBot: return BuddySkin.cyberBot.displayName
            case .pixelPet: return BuddySkin.pixelPet.displayName
            case .pixelBunny: return BuddySkin.pixelBunny.displayName
            case .pixelDino: return BuddySkin.pixelDino.displayName
            case .pixelKnight: return BuddySkin.pixelKnight.displayName
            case .royalCrown: return BuddySkin.royalCrown.displayName
            case .sakuraPot: return BuddySkin.sakuraPot.displayName
            case .roseCeramic: return BuddySkin.roseCeramic.displayName
            case .matchaPot: return BuddySkin.matchaPot.displayName
            case .enchantedSprout: return BuddySkin.enchantedSprout.displayName
            }
        }

        func resolved(for style: Theme.Style) -> BuddySkin {
            switch self {
            case .matchTheme: return style.buddySkin
            case .terracotta: return .terracotta
            case .slate: return .slate
            case .arcDroid: return .arcDroid
            case .stealthBot: return .stealthBot
            case .cyberBot: return .cyberBot
            case .pixelPet: return .pixelPet
            case .pixelBunny: return .pixelBunny
            case .pixelDino: return .pixelDino
            case .pixelKnight: return .pixelKnight
            case .royalCrown: return .royalCrown
            case .sakuraPot: return .sakuraPot
            case .roseCeramic: return .roseCeramic
            case .matchaPot: return .matchaPot
            case .enchantedSprout: return .enchantedSprout
            }
        }
    }

    struct Palette: Equatable, Sendable {
        let panelTop: RGB
        let panelMid: RGB
        let panelBottom: RGB
        let glassTop: RGB
        let glassMid: RGB
        let glassBottom: RGB
        let cardRaised: RGB
        let cardElevated: RGB
        let cardFloor: RGB
        let secondaryAccent: RGB
        let tabTrayTint: RGB
        let primaryInk: RGB
        let secondaryInk: RGB
    }

    enum Style: String, CaseIterable, Codable, Identifiable, Sendable {
        case obsidian
        case titanium
        case pixelArcade
        case pixelPastel
        case pixelPocket
        case pixelKingdom
        case reactor
        case shadowKnight
        case cyberNeon
        case princess
        case sakura
        case roseGold
        case matcha
        case enchanted

        var id: String { rawValue }

        var isPixelStyle: Bool {
            category == .pixel
        }

        var pixelBadgeLabel: String? {
            switch self {
            case .pixelArcade, .pixelPastel, .pixelPocket: return "8-BIT"
            case .pixelKingdom: return "16-BIT"
            default: return nil
            }
        }

        var displayName: String {
            switch self {
            case .obsidian: return "Classic Dark"
            case .titanium: return "Titanium Silver"
            case .pixelArcade: return "Pixel Arcade"
            case .pixelPastel: return "Pixel Pastel"
            case .pixelPocket: return "Pixel Pocket"
            case .pixelKingdom: return "Pixel Kingdom"
            case .reactor: return "Reactor HUD"
            case .shadowKnight: return "Shadow Knight"
            case .cyberNeon: return "Cyber Neon"
            case .princess: return "Starlight Princess"
            case .sakura: return "Sakura Dream"
            case .roseGold: return "Champagne Rose"
            case .matcha: return "Matcha Cream"
            case .enchanted: return "Enchanted Forest"
            }
        }

        var tagline: String {
            switch self {
            case .obsidian: return "Original stealth black notch that melts into the bezel"
            case .titanium: return "Brushed CNC silver-titanium & machined bevels"
            case .pixelArcade: return "Midnight 8-bit arcade, CRT scanlines & retro sprites"
            case .pixelPastel: return "Kawaii pastel pixel clouds, rainbow & berry hearts"
            case .pixelPocket: return "Retro backlit dot-matrix LCD, D-pad & power LED"
            case .pixelKingdom: return "16-bit RPG quest gold, pixel castle & voxel meadow"
            case .reactor: return "Crimson-gold armor, Arc Reactor HUD & chamfer plates"
            case .shadowKnight: return "3D carbon-fiber stealth weave & signal-amber crest"
            case .cyberNeon: return "Synthwave sunset grid, circuit traces & neon rim"
            case .princess: return "Rose-pearl silk, royal gold tiara filigree & stars"
            case .sakura: return "Blossom branches, drifting petals & strawberry cream"
            case .roseGold: return "Champagne marble silk, Art Deco rose-gold & serif"
            case .matcha: return "Kyoto oat-cream, bamboo leaves & golden kintsugi"
            case .enchanted: return "Northern Lights emerald aurora, ferns & fireflies"
            }
        }

        var category: StyleCategory {
            switch self {
            case .obsidian, .titanium: return .minimal
            case .pixelArcade, .pixelPastel, .pixelPocket, .pixelKingdom: return .pixel
            case .reactor, .shadowKnight, .cyberNeon: return .hero
            case .princess, .sakura, .roseGold: return .royal
            case .matcha, .enchanted: return .cozy
            }
        }

        var isLightSurface: Bool {
            switch self {
            case .titanium, .pixelPastel, .pixelPocket, .princess, .sakura, .roseGold, .matcha: return true
            case .obsidian, .pixelArcade, .pixelKingdom, .reactor, .shadowKnight, .cyberNeon, .enchanted: return false
            }
        }

        var cardStyle: CardStyle {
            switch self {
            case .obsidian, .titanium: return .standard
            case .pixelArcade, .pixelPastel, .pixelPocket, .pixelKingdom: return .pixelBlock
            case .reactor: return .chamferedHUD
            case .shadowKnight: return .tactical
            case .cyberNeon: return .cyberCut
            case .princess: return .royalGem
            case .sakura, .matcha: return .pillowySoft
            case .roseGold: return .editorialLuxury
            case .enchanted: return .crystalline
            }
        }

        var meterStyle: MeterStyle {
            switch self {
            case .reactor, .shadowKnight: return .segmentedHUD
            case .cyberNeon: return .dualNeon
            case .pixelArcade, .pixelPastel, .pixelPocket, .pixelKingdom: return .pixelBlocks
            case .princess, .roseGold: return .royalShimmer
            default: return .smooth
            }
        }

        var fontDesign: Font.Design {
            switch self {
            case .pixelArcade, .pixelPastel, .pixelPocket, .pixelKingdom: return .monospaced
            case .princess, .sakura, .matcha, .enchanted: return .rounded
            case .roseGold: return .serif
            case .obsidian, .titanium, .reactor, .shadowKnight, .cyberNeon: return .default
            }
        }

        var systemImage: String {
            switch self {
            case .obsidian: return "moon.stars.fill"
            case .titanium: return "shield.lefthalf.filled"
            case .pixelArcade: return "gamecontroller.fill"
            case .pixelPastel: return "heart.square.fill"
            case .pixelPocket: return "dpad.fill"
            case .pixelKingdom: return "crown.fill"
            case .reactor: return "bolt.circle.fill"
            case .shadowKnight: return "shield.fill"
            case .cyberNeon: return "sparkles.tv.fill"
            case .princess: return "crown.fill"
            case .sakura: return "camera.macro"
            case .roseGold: return "sparkle"
            case .matcha: return "cup.and.saucer.fill"
            case .enchanted: return "leaf.fill"
            }
        }

        var searchKeywords: [String] {
            switch self {
            case .obsidian:
                return ["default", "original", "classic", "dark", "obsidian", "minimal", "stealth", "black", "pro", "men"]
            case .titanium:
                return ["silver", "titanium", "apple", "light", "aluminum", "pro", "metal", "men"]
            case .pixelArcade:
                return ["pixel", "retro", "8bit", "8-bit", "arcade", "game", "boy", "neon", "tamagotchi"]
            case .pixelPastel:
                return ["pixel", "pastel", "kawaii", "cute", "pink", "8bit", "8-bit", "girl", "bunny", "rainbow", "light"]
            case .pixelPocket:
                return ["pixel", "pocket", "retro", "handheld", "lcd", "dot-matrix", "8bit", "8-bit", "classic", "olive", "green", "dino", "light"]
            case .pixelKingdom:
                return ["pixel", "kingdom", "16bit", "16-bit", "rpg", "voxel", "castle", "knight", "fantasy", "adventure", "gold", "boy", "girl"]
            case .reactor:
                return ["avenger", "hero", "iron", "stark", "hud", "sci-fi", "armor", "gold", "cyan", "boy", "superhero"]
            case .shadowKnight:
                return ["dark", "knight", "hero", "bat", "stealth", "carbon", "amber", "boy", "men"]
            case .cyberNeon:
                return ["gamer", "neon", "arcade", "cyberpunk", "synthwave", "magenta", "cyan", "boy", "stream"]
            case .princess:
                return ["princess", "royal", "crown", "tiara", "pink", "pastel", "fairy", "girl", "starlight", "pearl", "light"]
            case .sakura:
                return ["sakura", "blossom", "pink", "kawaii", "cute", "pastel", "girl", "cozy", "anime", "light"]
            case .roseGold:
                return ["rose", "gold", "champagne", "luxury", "chic", "women", "elegant", "silk", "pearl", "light"]
            case .matcha:
                return ["matcha", "cafe", "cozy", "green", "sage", "cream", "aesthetic", "calm", "women", "girl", "light"]
            case .enchanted:
                return ["forest", "emerald", "fantasy", "magic", "firefly", "nature", "green"]
            }
        }

        var defaultAccent: Accent {
            self == .obsidian ? .graphite : .custom
        }

        var defaultAccentHex: String {
            switch self {
            case .obsidian: return "C7CCD4"
            case .titanium: return "2F5FA8"
            case .pixelArcade: return "4CFF9E"
            case .pixelPastel: return "E43D8E"
            case .pixelPocket: return "2A6A38"
            case .pixelKingdom: return "F5C942"
            case .reactor: return "35E8FF"
            case .shadowKnight: return "F5B82E"
            case .cyberNeon: return "00F0FF"
            case .princess: return "D9368B"
            case .sakura: return "E64C82"
            case .roseGold: return "B66A52"
            case .matcha: return "3A7B49"
            case .enchanted: return "3CE8A5"
            }
        }

        var defaultAccentColor: Color {
            if self == .obsidian { return Accent.graphite.color }
            return Color(hexRGB: defaultAccentHex) ?? Accent.graphite.color
        }

        var secondaryAccentColor: Color { palette.secondaryAccent.color }

        /// Foreground ink on filled accent buttons (`isProminent: true`).
        var prominentForeground: Color {
            isLightSurface ? .white : .black
        }

        var defaultPanelStyle: PanelStyle {
            switch self {
            case .obsidian, .shadowKnight, .pixelArcade, .pixelPastel, .pixelPocket, .pixelKingdom, .sakura:
                return .gradient
            case .titanium, .reactor, .cyberNeon, .princess, .roseGold, .matcha, .enchanted:
                return .glass
            }
        }

        var defaultBottomCornerRadius: Double {
            switch self {
            case .obsidian: return Double(Theme.bottomRadius)
            case .titanium: return 19
            case .pixelArcade, .pixelPastel, .pixelPocket, .pixelKingdom: return 10
            case .reactor: return 12
            case .shadowKnight: return 12
            case .cyberNeon: return 13
            case .princess: return 29
            case .sakura: return 31
            case .roseGold: return 23
            case .matcha: return 26
            case .enchanted: return 24
            }
        }

        var defaultFlareRadius: Double {
            switch self {
            case .obsidian: return Double(Theme.flareRadius)
            case .titanium: return 11
            case .pixelArcade, .pixelPastel, .pixelPocket, .pixelKingdom: return 6
            case .reactor: return 8
            case .shadowKnight: return 8
            case .cyberNeon: return 9
            case .princess: return 15
            case .sakura: return 15
            case .roseGold: return 12
            case .matcha: return 13
            case .enchanted: return 12
            }
        }

        var defaultMotionSpeed: Motion.Speed {
            switch self {
            case .obsidian, .titanium, .roseGold: return .standard
            case .pixelArcade, .pixelPocket, .pixelKingdom, .reactor, .shadowKnight, .cyberNeon: return .snappy
            case .pixelPastel, .princess, .sakura, .matcha, .enchanted: return .calm
            }
        }

        var motif: Motif {
            switch self {
            case .obsidian: return .none
            case .titanium: return .metallicSheen
            case .pixelArcade: return .pixelArcade
            case .pixelPastel: return .pixelPastel
            case .pixelPocket: return .pixelPocket
            case .pixelKingdom: return .pixelKingdom
            case .reactor: return .hudBrackets
            case .shadowKnight: return .stealthChevrons
            case .cyberNeon: return .neonPulse
            case .princess: return .starlight
            case .sakura: return .sakuraPetals
            case .roseGold: return .champagneGlow
            case .matcha: return .organicAura
            case .enchanted: return .fireflies
            }
        }

        var buddySkin: BuddySkin {
            switch self {
            case .obsidian: return .terracotta
            case .titanium: return .slate
            case .pixelArcade: return .pixelPet
            case .pixelPastel: return .pixelBunny
            case .pixelPocket: return .pixelDino
            case .pixelKingdom: return .pixelKnight
            case .reactor: return .arcDroid
            case .shadowKnight: return .stealthBot
            case .cyberNeon: return .cyberBot
            case .princess: return .royalCrown
            case .sakura: return .sakuraPot
            case .roseGold: return .roseCeramic
            case .matcha: return .matchaPot
            case .enchanted: return .enchantedSprout
            }
        }

        var palette: Palette {
            switch self {
            case .obsidian:
                return Palette(
                    panelTop: RGB(r: 0.000, g: 0.000, b: 0.000),
                    panelMid: RGB(r: 0.000, g: 0.000, b: 0.000),
                    panelBottom: RGB(r: 0.006, g: 0.007, b: 0.010),
                    glassTop: RGB(r: 0.000, g: 0.000, b: 0.000),
                    glassMid: RGB(r: 0.008, g: 0.009, b: 0.014),
                    glassBottom: RGB(r: 0.018, g: 0.021, b: 0.030),
                    cardRaised: RGB(r: 0.075, g: 0.075, b: 0.080),
                    cardElevated: RGB(r: 0.040, g: 0.040, b: 0.044),
                    cardFloor: RGB(r: 0.022, g: 0.022, b: 0.026),
                    secondaryAccent: RGB(r: 0.78, g: 0.80, b: 0.83),
                    tabTrayTint: RGB(r: 0.00, g: 0.00, b: 0.00),
                    primaryInk: RGB(r: 1.00, g: 1.00, b: 1.00),
                    secondaryInk: RGB(r: 0.78, g: 0.80, b: 0.84)
                )
            case .titanium:
                // Crisp CNC-milled Apple Silver / Natural Titanium bright metallic surface.
                return Palette(
                    panelTop: RGB(r: 0.910, g: 0.928, b: 0.952),
                    panelMid: RGB(r: 0.855, g: 0.882, b: 0.916),
                    panelBottom: RGB(r: 0.790, g: 0.824, b: 0.870),
                    glassTop: RGB(r: 0.925, g: 0.942, b: 0.965),
                    glassMid: RGB(r: 0.865, g: 0.892, b: 0.926),
                    glassBottom: RGB(r: 0.805, g: 0.840, b: 0.888),
                    cardRaised: RGB(r: 0.985, g: 0.992, b: 1.000),
                    cardElevated: RGB(r: 0.945, g: 0.960, b: 0.980),
                    cardFloor: RGB(r: 0.900, g: 0.924, b: 0.954),
                    secondaryAccent: RGB(r: 0.48, g: 0.57, b: 0.70),
                    tabTrayTint: RGB(r: 0.72, g: 0.77, b: 0.84),
                    primaryInk: RGB(r: 0.08, g: 0.11, b: 0.16),
                    secondaryInk: RGB(r: 0.25, g: 0.31, b: 0.40)
                )
            case .reactor:
                // Bold brushed crimson-titanium armor & holographic cyan Stark-inspired HUD.
                return Palette(
                    panelTop: RGB(r: 0.340, g: 0.045, b: 0.068),
                    panelMid: RGB(r: 0.220, g: 0.032, b: 0.056),
                    panelBottom: RGB(r: 0.115, g: 0.028, b: 0.062),
                    glassTop: RGB(r: 0.365, g: 0.052, b: 0.075),
                    glassMid: RGB(r: 0.235, g: 0.038, b: 0.064),
                    glassBottom: RGB(r: 0.125, g: 0.036, b: 0.078),
                    cardRaised: RGB(r: 0.175, g: 0.075, b: 0.105),
                    cardElevated: RGB(r: 0.112, g: 0.045, b: 0.070),
                    cardFloor: RGB(r: 0.065, g: 0.028, b: 0.048),
                    secondaryAccent: RGB(r: 0.98, g: 0.77, b: 0.26),
                    tabTrayTint: RGB(r: 0.08, g: 0.02, b: 0.03),
                    primaryInk: RGB(r: 1.00, g: 0.98, b: 0.96),
                    secondaryInk: RGB(r: 0.84, g: 0.88, b: 0.92)
                )
            case .shadowKnight:
                // Stealth carbon-fiber weave with sharp steel bevels & signal-amber accents.
                return Palette(
                    panelTop: RGB(r: 0.105, g: 0.112, b: 0.132),
                    panelMid: RGB(r: 0.072, g: 0.076, b: 0.092),
                    panelBottom: RGB(r: 0.055, g: 0.056, b: 0.068),
                    glassTop: RGB(r: 0.120, g: 0.128, b: 0.150),
                    glassMid: RGB(r: 0.084, g: 0.090, b: 0.108),
                    glassBottom: RGB(r: 0.062, g: 0.064, b: 0.076),
                    cardRaised: RGB(r: 0.165, g: 0.172, b: 0.195),
                    cardElevated: RGB(r: 0.112, g: 0.118, b: 0.136),
                    cardFloor: RGB(r: 0.075, g: 0.080, b: 0.092),
                    secondaryAccent: RGB(r: 0.62, g: 0.68, b: 0.78),
                    tabTrayTint: RGB(r: 0.03, g: 0.035, b: 0.045),
                    primaryInk: RGB(r: 0.98, g: 0.98, b: 1.00),
                    secondaryInk: RGB(r: 0.76, g: 0.79, b: 0.85)
                )
            case .cyberNeon:
                // Deep synthwave indigo-violet with glowing electric cyan & hot magenta neon.
                return Palette(
                    panelTop: RGB(r: 0.115, g: 0.042, b: 0.275),
                    panelMid: RGB(r: 0.082, g: 0.030, b: 0.210),
                    panelBottom: RGB(r: 0.185, g: 0.042, b: 0.305),
                    glassTop: RGB(r: 0.128, g: 0.048, b: 0.295),
                    glassMid: RGB(r: 0.092, g: 0.035, b: 0.230),
                    glassBottom: RGB(r: 0.205, g: 0.050, b: 0.325),
                    cardRaised: RGB(r: 0.170, g: 0.090, b: 0.340),
                    cardElevated: RGB(r: 0.105, g: 0.052, b: 0.235),
                    cardFloor: RGB(r: 0.062, g: 0.028, b: 0.155),
                    secondaryAccent: RGB(r: 1.00, g: 0.16, b: 0.60),
                    tabTrayTint: RGB(r: 0.04, g: 0.01, b: 0.12),
                    primaryInk: RGB(r: 0.97, g: 0.99, b: 1.00),
                    secondaryInk: RGB(r: 0.82, g: 0.78, b: 0.96)
                )
            case .pixelArcade:
                // Classic 8-bit/16-bit midnight arcade navy, neon mint & coin gold.
                return Palette(
                    panelTop: RGB(r: 0.082, g: 0.072, b: 0.220),
                    panelMid: RGB(r: 0.108, g: 0.092, b: 0.295),
                    panelBottom: RGB(r: 0.152, g: 0.118, b: 0.382),
                    glassTop: RGB(r: 0.090, g: 0.080, b: 0.240),
                    glassMid: RGB(r: 0.120, g: 0.102, b: 0.320),
                    glassBottom: RGB(r: 0.165, g: 0.128, b: 0.405),
                    cardRaised: RGB(r: 0.168, g: 0.148, b: 0.410),
                    cardElevated: RGB(r: 0.118, g: 0.102, b: 0.305),
                    cardFloor: RGB(r: 0.078, g: 0.066, b: 0.215),
                    secondaryAccent: RGB(r: 1.00, g: 0.85, b: 0.24),
                    tabTrayTint: RGB(r: 0.045, g: 0.038, b: 0.145),
                    primaryInk: RGB(r: 0.97, g: 1.00, b: 0.98),
                    secondaryInk: RGB(r: 0.76, g: 0.84, b: 1.00)
                )
            case .pixelPastel:
                // Kawaii pastel cotton-candy pixel sky, berry pink & mint aqua.
                return Palette(
                    panelTop: RGB(r: 1.000, g: 0.935, b: 0.975),
                    panelMid: RGB(r: 0.950, g: 0.918, b: 1.000),
                    panelBottom: RGB(r: 0.875, g: 0.962, b: 1.000),
                    glassTop: RGB(r: 1.000, g: 0.948, b: 0.982),
                    glassMid: RGB(r: 0.960, g: 0.932, b: 1.000),
                    glassBottom: RGB(r: 0.892, g: 0.970, b: 1.000),
                    cardRaised: RGB(r: 1.000, g: 0.992, b: 0.998),
                    cardElevated: RGB(r: 0.994, g: 0.962, b: 0.986),
                    cardFloor: RGB(r: 0.972, g: 0.922, b: 0.968),
                    secondaryAccent: RGB(r: 0.22, g: 0.77, b: 0.69),
                    tabTrayTint: RGB(r: 0.86, g: 0.72, b: 0.88),
                    primaryInk: RGB(r: 0.24, g: 0.10, b: 0.28),
                    secondaryInk: RGB(r: 0.46, g: 0.24, b: 0.48)
                )
            case .pixelPocket:
                // Nostalgic backlit dot-matrix sage-olive handheld LCD screen.
                return Palette(
                    panelTop: RGB(r: 0.872, g: 0.912, b: 0.708),
                    panelMid: RGB(r: 0.808, g: 0.864, b: 0.602),
                    panelBottom: RGB(r: 0.735, g: 0.804, b: 0.520),
                    glassTop: RGB(r: 0.885, g: 0.922, b: 0.730),
                    glassMid: RGB(r: 0.822, g: 0.876, b: 0.625),
                    glassBottom: RGB(r: 0.752, g: 0.818, b: 0.545),
                    cardRaised: RGB(r: 0.924, g: 0.952, b: 0.818),
                    cardElevated: RGB(r: 0.875, g: 0.914, b: 0.735),
                    cardFloor: RGB(r: 0.815, g: 0.866, b: 0.642),
                    secondaryAccent: RGB(r: 0.44, g: 0.56, b: 0.20),
                    tabTrayTint: RGB(r: 0.60, g: 0.69, b: 0.42),
                    primaryInk: RGB(r: 0.08, g: 0.20, b: 0.10),
                    secondaryInk: RGB(r: 0.20, g: 0.36, b: 0.19)
                )
            case .pixelKingdom:
                // 16-bit fantasy RPG twilight indigo, quest gold & emerald meadow.
                return Palette(
                    panelTop: RGB(r: 0.070, g: 0.112, b: 0.268),
                    panelMid: RGB(r: 0.105, g: 0.172, b: 0.368),
                    panelBottom: RGB(r: 0.075, g: 0.215, b: 0.255),
                    glassTop: RGB(r: 0.080, g: 0.125, b: 0.290),
                    glassMid: RGB(r: 0.118, g: 0.188, b: 0.390),
                    glassBottom: RGB(r: 0.086, g: 0.232, b: 0.276),
                    cardRaised: RGB(r: 0.135, g: 0.215, b: 0.420),
                    cardElevated: RGB(r: 0.095, g: 0.158, b: 0.335),
                    cardFloor: RGB(r: 0.062, g: 0.105, b: 0.245),
                    secondaryAccent: RGB(r: 0.30, g: 0.89, b: 0.55),
                    tabTrayTint: RGB(r: 0.045, g: 0.078, b: 0.195),
                    primaryInk: RGB(r: 0.99, g: 0.98, b: 0.93),
                    secondaryInk: RGB(r: 0.78, g: 0.86, b: 0.98)
                )
            case .princess:
                // Luminous pearl-rose & royal lavender silk + brushed royal gold filigree!
                return Palette(
                    panelTop: RGB(r: 0.992, g: 0.902, b: 0.955),
                    panelMid: RGB(r: 0.968, g: 0.825, b: 0.922),
                    panelBottom: RGB(r: 0.930, g: 0.768, b: 0.910),
                    glassTop: RGB(r: 0.996, g: 0.920, b: 0.965),
                    glassMid: RGB(r: 0.976, g: 0.848, b: 0.936),
                    glassBottom: RGB(r: 0.942, g: 0.788, b: 0.922),
                    cardRaised: RGB(r: 1.000, g: 0.978, b: 0.992),
                    cardElevated: RGB(r: 0.992, g: 0.940, b: 0.974),
                    cardFloor: RGB(r: 0.970, g: 0.892, b: 0.948),
                    secondaryAccent: RGB(r: 0.86, g: 0.64, b: 0.18),
                    tabTrayTint: RGB(r: 0.86, g: 0.64, b: 0.79),
                    primaryInk: RGB(r: 0.22, g: 0.07, b: 0.18),
                    secondaryInk: RGB(r: 0.44, g: 0.20, b: 0.36)
                )
            case .sakura:
                // Bright dreamy strawberry-milk & cherry-blossom cream frosted silk.
                return Palette(
                    panelTop: RGB(r: 1.000, g: 0.935, b: 0.955),
                    panelMid: RGB(r: 0.996, g: 0.868, b: 0.912),
                    panelBottom: RGB(r: 0.985, g: 0.795, b: 0.862),
                    glassTop: RGB(r: 1.000, g: 0.948, b: 0.966),
                    glassMid: RGB(r: 0.998, g: 0.884, b: 0.924),
                    glassBottom: RGB(r: 0.988, g: 0.818, b: 0.878),
                    cardRaised: RGB(r: 1.000, g: 0.986, b: 0.991),
                    cardElevated: RGB(r: 0.998, g: 0.952, b: 0.968),
                    cardFloor: RGB(r: 0.988, g: 0.912, b: 0.938),
                    secondaryAccent: RGB(r: 1.00, g: 0.56, b: 0.71),
                    tabTrayTint: RGB(r: 0.92, g: 0.70, b: 0.78),
                    primaryInk: RGB(r: 0.25, g: 0.10, b: 0.16),
                    secondaryInk: RGB(r: 0.48, g: 0.24, b: 0.33)
                )
            case .roseGold:
                // Warm frosted champagne-ivory & satin blush luxury editorial surface.
                return Palette(
                    panelTop: RGB(r: 0.982, g: 0.952, b: 0.932),
                    panelMid: RGB(r: 0.952, g: 0.896, b: 0.862),
                    panelBottom: RGB(r: 0.915, g: 0.835, b: 0.790),
                    glassTop: RGB(r: 0.988, g: 0.962, b: 0.944),
                    glassMid: RGB(r: 0.960, g: 0.908, b: 0.876),
                    glassBottom: RGB(r: 0.925, g: 0.850, b: 0.808),
                    cardRaised: RGB(r: 1.000, g: 0.990, b: 0.982),
                    cardElevated: RGB(r: 0.982, g: 0.954, b: 0.936),
                    cardFloor: RGB(r: 0.954, g: 0.912, b: 0.884),
                    secondaryAccent: RGB(r: 0.80, g: 0.58, b: 0.44),
                    tabTrayTint: RGB(r: 0.82, g: 0.72, b: 0.66),
                    primaryInk: RGB(r: 0.19, g: 0.12, b: 0.10),
                    secondaryInk: RGB(r: 0.42, g: 0.30, b: 0.25)
                )
            case .matcha:
                // Warm oat-milk cream & ceremonial matcha-sage ceramic calm.
                return Palette(
                    panelTop: RGB(r: 0.958, g: 0.964, b: 0.918),
                    panelMid: RGB(r: 0.902, g: 0.936, b: 0.858),
                    panelBottom: RGB(r: 0.832, g: 0.895, b: 0.785),
                    glassTop: RGB(r: 0.966, g: 0.972, b: 0.932),
                    glassMid: RGB(r: 0.915, g: 0.946, b: 0.872),
                    glassBottom: RGB(r: 0.848, g: 0.908, b: 0.802),
                    cardRaised: RGB(r: 0.992, g: 0.995, b: 0.978),
                    cardElevated: RGB(r: 0.956, g: 0.972, b: 0.934),
                    cardFloor: RGB(r: 0.914, g: 0.944, b: 0.882),
                    secondaryAccent: RGB(r: 0.56, g: 0.68, b: 0.44),
                    tabTrayTint: RGB(r: 0.74, g: 0.82, b: 0.68),
                    primaryInk: RGB(r: 0.11, g: 0.19, b: 0.13),
                    secondaryInk: RGB(r: 0.28, g: 0.40, b: 0.30)
                )
            case .enchanted:
                // Lush moonlit emerald aurora with glowing firefly gold & jade crystal.
                return Palette(
                    panelTop: RGB(r: 0.032, g: 0.175, b: 0.155),
                    panelMid: RGB(r: 0.028, g: 0.138, b: 0.128),
                    panelBottom: RGB(r: 0.052, g: 0.228, b: 0.188),
                    glassTop: RGB(r: 0.038, g: 0.195, b: 0.172),
                    glassMid: RGB(r: 0.035, g: 0.155, b: 0.145),
                    glassBottom: RGB(r: 0.062, g: 0.248, b: 0.206),
                    cardRaised: RGB(r: 0.085, g: 0.255, b: 0.220),
                    cardElevated: RGB(r: 0.052, g: 0.180, b: 0.156),
                    cardFloor: RGB(r: 0.032, g: 0.115, b: 0.102),
                    secondaryAccent: RGB(r: 0.98, g: 0.84, b: 0.42),
                    tabTrayTint: RGB(r: 0.015, g: 0.08, b: 0.07),
                    primaryInk: RGB(r: 0.96, g: 1.00, b: 0.98),
                    secondaryInk: RGB(r: 0.72, g: 0.89, b: 0.84)
                )
            }
        }
    }

    /// Resolved visual configuration injected into the notch view hierarchy via
    /// `@Environment(\.notchTheme)` so every card, list row, media backdrop,
    /// button, tab bar, and meter adapts automatically.
    struct Resolved: Equatable, Sendable {
        let style: Style
        let accent: Color
        let decorationsEnabled: Bool

        static let obsidian = Resolved(
            style: .obsidian,
            accent: Accent.graphite.color,
            decorationsEnabled: true
        )

        var palette: Palette { style.palette }
        var isLightSurface: Bool { style.isLightSurface }
        var colorScheme: ColorScheme { isLightSurface ? .light : .dark }
        var secondaryAccent: Color { style.secondaryAccentColor }
        var motif: Motif { decorationsEnabled ? style.motif : .none }
        var cardStyle: CardStyle { style.cardStyle }
        var meterStyle: MeterStyle { style.meterStyle }
        var fontDesign: Font.Design { style.fontDesign }
        var prominentForeground: Color { style.prominentForeground }

        var primaryInk: Color { palette.primaryInk.color }
        var secondaryInk: Color { palette.secondaryInk.color }
        var tertiaryInk: Color {
            palette.secondaryInk.color.opacity(isLightSurface ? 0.78 : 0.74)
        }

        var controlFill: Color {
            isLightSurface
                ? palette.primaryInk.color.opacity(0.08)
                : Color.white.opacity(0.075)
        }

        var controlFillHover: Color {
            isLightSurface
                ? palette.primaryInk.color.opacity(0.15)
                : Color.white.opacity(0.16)
        }

        var controlStroke: Color {
            isLightSurface
                ? secondaryAccent.opacity(0.32)
                : (style == .obsidian ? Color.white.opacity(0.11) : secondaryAccent.opacity(0.24))
        }

        var trackFill: Color {
            isLightSurface
                ? palette.primaryInk.color.opacity(0.13)
                : Color.white.opacity(0.12)
        }

        var cardRaisedColor: Color {
            let delta = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
                ? (isLightSurface ? 0.02 : 0.075) : 0
            return palette.cardRaised.adjusted(by: delta)
        }

        var cardElevatedColor: Color {
            let delta = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
                ? (isLightSurface ? 0.02 : 0.065) : 0
            return palette.cardElevated.adjusted(by: delta)
        }

        var cardFloorColor: Color {
            let delta = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
                ? (isLightSurface ? -0.02 : 0.035) : 0
            return palette.cardFloor.adjusted(by: delta)
        }

        var cardBorderHighlight: Color {
            style == .obsidian ? Color.white : secondaryAccent
        }

        var cardShadowColor: Color {
            if isLightSurface {
                return palette.primaryInk.color.opacity(0.13)
            }
            return Color.black.opacity(0.32)
        }
    }

    // MARK: Adaptive Surfaces & Ink Tokens

    /// Dynamically adapts to `.environment(\.colorScheme, ...)` so every widget
    /// across the app flips automatically between luminous dark-mode typography
    /// and crisp high-contrast ink on bright pastel/pearl/metallic themes.
    private static func dynamicColor(
        dark: NSColor,
        light: NSColor
    ) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let match = appearance.bestMatch(from: [.darkAqua, .aqua])
            return match == .aqua ? light : dark
        })
    }

    static let surface = Color.black

    static var surfaceElevated: Color {
        let highContrast = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        return dynamicColor(
            dark: NSColor(white: highContrast ? 0.16 : 0.085, alpha: 1),
            light: NSColor(white: highContrast ? 0.99 : 0.96, alpha: 0.88)
        )
    }

    static var surfaceRaised: Color {
        let highContrast = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        return dynamicColor(
            dark: NSColor(white: highContrast ? 0.22 : 0.135, alpha: 1),
            light: NSColor(white: 1.0, alpha: highContrast ? 0.98 : 0.94)
        )
    }

    static var hairline: Color {
        let highContrast = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        return dynamicColor(
            dark: NSColor(white: 1.0, alpha: highContrast ? 0.32 : 0.16),
            light: NSColor(red: 0.22, green: 0.14, blue: 0.20, alpha: highContrast ? 0.28 : 0.15)
        )
    }

    static var primaryText: Color {
        dynamicColor(
            dark: NSColor(white: 1.0, alpha: 1.0),
            light: NSColor(red: 0.16, green: 0.09, blue: 0.14, alpha: 0.96)
        )
    }

    static var secondaryText: Color {
        let highContrast = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        return dynamicColor(
            dark: NSColor(white: 1.0, alpha: highContrast ? 0.86 : 0.68),
            light: NSColor(red: 0.26, green: 0.16, blue: 0.23, alpha: highContrast ? 0.86 : 0.72)
        )
    }

    /// Small captions use this color, so it stays above normal-text contrast
    /// instead of acting like decorative chrome.
    static var tertiaryText: Color {
        let highContrast = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        return dynamicColor(
            dark: NSColor(white: 1.0, alpha: highContrast ? 0.78 : 0.56),
            light: NSColor(red: 0.32, green: 0.21, blue: 0.28, alpha: highContrast ? 0.78 : 0.60)
        )
    }

    static var controlFill: Color {
        dynamicColor(
            dark: NSColor(white: 1.0, alpha: 0.075),
            light: NSColor(red: 0.18, green: 0.10, blue: 0.16, alpha: 0.085)
        )
    }

    static var controlFillHover: Color {
        dynamicColor(
            dark: NSColor(white: 1.0, alpha: 0.15),
            light: NSColor(red: 0.18, green: 0.10, blue: 0.16, alpha: 0.155)
        )
    }

    static var controlStroke: Color {
        dynamicColor(
            dark: NSColor(white: 1.0, alpha: 0.11),
            light: NSColor(red: 0.22, green: 0.12, blue: 0.18, alpha: 0.16)
        )
    }

    static var trackFill: Color {
        dynamicColor(
            dark: NSColor(white: 1.0, alpha: 0.12),
            light: NSColor(red: 0.20, green: 0.11, blue: 0.17, alpha: 0.14)
        )
    }

    /// An agent waiting on you. Amber: urgent enough to catch the eye beside
    /// the menu bar, without the alarm of red, and distinct from every agent's
    /// own tint.
    static let attention = Color(red: 1.0, green: 0.72, blue: 0.22)
    static let bluetoothTint = Color(red: 0.26, green: 0.56, blue: 0.98)
    static let focusModeTint = Color(red: 0.56, green: 0.42, blue: 0.96)
    static let chargingTint = Color(red: 0.22, green: 0.76, blue: 0.46)
    static let brightnessTint = Color(red: 0.96, green: 0.68, blue: 0.18)
    static let micMutedTint = Color(red: 0.95, green: 0.30, blue: 0.32)

    static func systemHUDTint(for hud: SystemHUDPresentation) -> Color {
        switch hud.kind {
        case .battery where hud.clampedLevel < 0.15 && !hud.isActive:
            return Color(red: 0.95, green: 0.30, blue: 0.32)
        case .battery:
            return hud.isActive ? chargingTint : Color(red: 0.26, green: 0.74, blue: 0.48)
        case .brightness, .keyboardBrightness:
            return brightnessTint
        case .volume:
            return hud.isMuted ? secondaryText : primaryText
        case .bluetooth:
            return hud.isActive ? bluetoothTint : secondaryText
        case .focusMode:
            return hud.isActive ? focusModeTint : secondaryText
        case .capsLock:
            return hud.isActive ? primaryText : secondaryText
        case .keepAwake:
            return hud.isActive ? attention : secondaryText
        case .microphone:
            return hud.isMuted ? micMutedTint : chargingTint
        }
    }

    // MARK: Panel Fills, Rims & Glows

    /// Full-surface vibrant fill for the notch shell.
    ///
    /// For Obsidian Pro, the top edge stays pure black to melt seamlessly into
    /// the hardware bezel. For expressive themes, the signature material fills
    /// the entire notch wings and body while `NotchRootView` frames the physical
    /// black camera cutout cleanly at top-center.
    static func panelFill(
        style: PanelStyle,
        accent: Color,
        opacity: Double,
        theme: Style = .obsidian,
        isFloating: Bool = false
    ) -> AnyShapeStyle {
        let palette = theme.palette
        if NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency {
            return AnyShapeStyle(theme == .obsidian ? Color.black : palette.panelMid.color)
        }
        let opacity = min(max(opacity, 0.65), 1)
        let topColor = (theme == .obsidian && !isFloating) ? Color.black : palette.panelTop.color

        switch style {
        case .black:
            if theme == .obsidian {
                return AnyShapeStyle(Color.black.opacity(opacity))
            }
            return AnyShapeStyle(LinearGradient(
                stops: [
                    .init(color: palette.panelTop.color.opacity(opacity), location: 0),
                    .init(color: palette.panelBottom.color.opacity(opacity), location: 1)
                ],
                startPoint: .top,
                endPoint: .bottom
            ))
        case .gradient:
            if theme == .obsidian {
                return AnyShapeStyle(LinearGradient(
                    stops: [
                        .init(color: topColor.opacity(opacity), location: 0),
                        .init(color: palette.panelMid.color.opacity(opacity), location: 0.50),
                        .init(color: palette.panelBottom.color.opacity(opacity), location: 1)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                ))
            }
            return AnyShapeStyle(LinearGradient(
                stops: [
                    .init(color: topColor.opacity(opacity), location: 0),
                    .init(color: palette.panelMid.color.opacity(opacity), location: 0.44),
                    .init(color: palette.panelBottom.color.opacity(opacity), location: 1)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ))
        case .glass:
            if theme == .obsidian {
                return AnyShapeStyle(LinearGradient(
                    stops: [
                        .init(color: palette.glassTop.color.opacity(isFloating ? opacity * 0.84 : min(opacity * 0.94, 0.96)), location: 0),
                        .init(color: palette.glassMid.color.opacity(opacity * 0.78), location: 0.48),
                        .init(color: palette.glassBottom.color.opacity(opacity * 0.72), location: 1)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                ))
            }
            let topAlpha = opacity * 0.88
            let midAlpha = theme.isLightSurface ? opacity * 0.84 : opacity * 0.82
            let botAlpha = theme.isLightSurface ? opacity * 0.82 : opacity * 0.78
            return AnyShapeStyle(LinearGradient(
                stops: [
                    .init(color: palette.glassTop.color.opacity(topAlpha), location: 0),
                    .init(color: palette.glassMid.color.opacity(midAlpha), location: 0.48),
                    .init(color: palette.glassBottom.color.opacity(botAlpha), location: 1)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ))
        case .tinted:
            return AnyShapeStyle(LinearGradient(
                stops: [
                    .init(color: topColor.opacity(opacity), location: 0),
                    .init(color: palette.panelMid.color.opacity(opacity), location: theme == .obsidian ? 0.34 : 0.38),
                    .init(color: accent.opacity((theme == .obsidian ? 0.15 : 0.28) * opacity), location: 1)
                ],
                startPoint: .top,
                endPoint: .bottom
            ))
        }
    }

    /// Rim light along the panel's outer silhouette, tuned for Classic Dark as
    /// well as expressive dark neon/armor and bright pearl/gold/pastel worlds.
    static func panelRim(
        strength: Double,
        tint: Color? = nil,
        secondaryTint: Color? = nil,
        isFloating: Bool = false,
        isGlass: Bool = false,
        isLightSurface: Bool = false
    ) -> AnyShapeStyle {
        let strength = min(max(strength, 0), 1)
        let primary = tint ?? Color.white
        let glassBoost = isGlass ? 1.28 : 1.0

        // Original Classic Dark subtle obsidian glass rim.
        if !isLightSurface && secondaryTint == nil {
            if isFloating {
                return AnyShapeStyle(LinearGradient(
                    stops: [
                        .init(color: Color.white.opacity(min(0.30 * strength * glassBoost, 0.55)), location: 0),
                        .init(color: primary.opacity(min(0.14 * strength * glassBoost, 0.34)), location: 0.45),
                        .init(color: Color.white.opacity(min(0.16 * strength * glassBoost, 0.38)), location: 0.85),
                        .init(color: primary.opacity(min(0.24 * strength * glassBoost, 0.45)), location: 1)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                ))
            }
            return AnyShapeStyle(LinearGradient(
                stops: [
                    .init(color: .clear, location: 0),
                    .init(color: .white.opacity(0.025 * strength * glassBoost), location: 0.34),
                    .init(color: Color.white.opacity(min(0.11 * strength * glassBoost, 0.24)), location: 0.86),
                    .init(color: primary.opacity(min(0.16 * strength * glassBoost, 0.32)), location: 1)
                ],
                startPoint: .top,
                endPoint: .bottom
            ))
        }

        let secondary = secondaryTint ?? Color.white
        let themedGlassBoost = isGlass ? 1.25 : 1.0

        if isLightSurface {
            return AnyShapeStyle(LinearGradient(
                stops: [
                    .init(color: Color.white.opacity(min(0.85 * strength, 0.95)), location: 0),
                    .init(color: secondary.opacity(min(0.55 * strength, 0.78)), location: 0.45),
                    .init(color: primary.opacity(min(0.50 * strength, 0.72)), location: 1)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ))
        }

        if isFloating {
            return AnyShapeStyle(LinearGradient(
                stops: [
                    .init(color: secondary.opacity(min(0.45 * strength * themedGlassBoost, 0.80)), location: 0),
                    .init(color: primary.opacity(min(0.32 * strength * themedGlassBoost, 0.65)), location: 0.45),
                    .init(color: secondary.opacity(min(0.38 * strength * themedGlassBoost, 0.72)), location: 0.85),
                    .init(color: primary.opacity(min(0.52 * strength * themedGlassBoost, 0.85)), location: 1)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ))
        }

        return AnyShapeStyle(LinearGradient(
            stops: [
                .init(color: secondary.opacity(min(0.34 * strength * themedGlassBoost, 0.62)), location: 0),
                .init(color: secondary.opacity(min(0.32 * strength * themedGlassBoost, 0.68)), location: 0.46),
                .init(color: primary.opacity(min(0.45 * strength * themedGlassBoost, 0.78)), location: 0.84),
                .init(color: primary.opacity(min(0.58 * strength * themedGlassBoost, 0.88)), location: 1)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        ))
    }

    /// Soft top-edge glass specular sheen layered inside the panel when Liquid
    /// Glass is active, giving the silhouette tangible optical depth.
    static func panelSpecularSheen(
        accent: Color,
        secondary: Color? = nil,
        isFloating: Bool,
        isLightSurface: Bool = false
    ) -> AnyShapeStyle {
        if !isLightSurface && secondary == nil {
            return AnyShapeStyle(LinearGradient(
                stops: [
                    .init(color: Color.white.opacity(isFloating ? 0.14 : 0.06), location: 0),
                    .init(color: accent.opacity(0.05), location: 0.18),
                    .init(color: .clear, location: 0.44)
                ],
                startPoint: .top,
                endPoint: .bottom
            ))
        }
        let edgeHighlight = isLightSurface ? Color.white : (secondary ?? Color.white)
        let topAlpha: Double = isLightSurface ? 0.42 : (isFloating ? 0.16 : 0.08)
        return AnyShapeStyle(LinearGradient(
            stops: [
                .init(color: edgeHighlight.opacity(topAlpha), location: 0),
                .init(color: accent.opacity(isLightSurface ? 0.08 : 0.06), location: 0.22),
                .init(color: .clear, location: 0.48)
            ],
            startPoint: .top,
            endPoint: .bottom
        ))
    }

    /// Ambient focal pool of colour inside the expanded panel.
    static func panelGlow(
        accent: Color,
        secondary: Color? = nil,
        isLightSurface: Bool = false
    ) -> AnyShapeStyle {
        if !isLightSurface && secondary == nil {
            return AnyShapeStyle(RadialGradient(
                stops: [
                    .init(color: accent.opacity(0.08), location: 0),
                    .init(color: accent.opacity(0.03), location: 0.38),
                    .init(color: accent.opacity(0.008), location: 0.72),
                    .init(color: .clear, location: 1)
                ],
                center: UnitPoint(x: 0.5, y: 0.14),
                startRadius: 0,
                endRadius: 280
            ))
        }
        let mid = secondary ?? accent
        let coreOpacity: Double = isLightSurface ? 0.16 : 0.26
        let midOpacity: Double = isLightSurface ? 0.08 : 0.12
        return AnyShapeStyle(RadialGradient(
            stops: [
                .init(color: accent.opacity(coreOpacity), location: 0),
                .init(color: mid.opacity(midOpacity), location: 0.40),
                .init(color: accent.opacity(0.03), location: 0.72),
                .init(color: .clear, location: 1)
            ],
            center: UnitPoint(x: 0.5, y: 0.04),
            startRadius: 0,
            endRadius: 320
        ))
    }

    /// Horizontal aura for active peek strips (media, HUD, attention).
    static func peekAmbientGlow(accent: Color, secondary: Color? = nil) -> AnyShapeStyle {
        if secondary == nil {
            return AnyShapeStyle(LinearGradient(
                stops: [
                    .init(color: accent.opacity(0.055), location: 0),
                    .init(color: accent.opacity(0.012), location: 0.28),
                    .init(color: .clear, location: 0.50),
                    .init(color: accent.opacity(0.012), location: 0.72),
                    .init(color: accent.opacity(0.055), location: 1)
                ],
                startPoint: .leading,
                endPoint: .trailing
            ))
        }
        let trailing = secondary ?? accent
        return AnyShapeStyle(LinearGradient(
            stops: [
                .init(color: accent.opacity(0.22), location: 0),
                .init(color: accent.opacity(0.07), location: 0.32),
                .init(color: .clear, location: 0.50),
                .init(color: trailing.opacity(0.07), location: 0.68),
                .init(color: trailing.opacity(0.22), location: 1)
            ],
            startPoint: .leading,
            endPoint: .trailing
        ))
    }

    // MARK: Metrics

    /// Concave fillet where the panel meets the top edge of the screen.
    static let flareRadius: CGFloat = 11
    /// Convex radius on the two bottom corners.
    static let bottomRadius: CGFloat = 20
    static let peekBottomRadius: CGFloat = 15
    static let collapsedBottomRadius: CGFloat = 10

    static let contentPadding: CGFloat = 14
    /// Card padding on the Home tab, which stacks two rows where the other tabs
    /// have one.
    static let compactCardPadding: CGFloat = 8
    static let widgetSpacing: CGFloat = 8

    enum TextSize {
        /// Badges, tags, the smallest annotations.
        static let micro: CGFloat = 8.5
        /// Secondary lines: subtitles, counts, timestamps, list headers.
        static let caption: CGFloat = 9.5
        /// Row titles and inline controls.
        static let footnote: CGFloat = 10.5
        /// Card titles and primary values.
        static let body: CGFloat = 11.5
        /// The largest text in the panel: player titles, the palette field.
        static let title: CGFloat = 13
    }

    enum Radius {
        /// Cards: a widget's own surface.
        static let card: CGFloat = 13
        /// Rows inside a list, and tiles.
        static let row: CGFloat = 10
        /// Small controls and thumbnails inside a row.
        static let control: CGFloat = 7
    }
}

// MARK: - Custom Architectural Card Shape

/// Renders theme-specific card geometry — continuous rounded glass, 45°
/// chamfered octagonal HUD plates, asymmetric cyber cuts, or pillowy soft gems.
struct NotchCardShape: InsettableShape {
    let style: Theme.CardStyle
    var insetAmount: CGFloat = 0

    func inset(by amount: CGFloat) -> NotchCardShape {
        var copy = self
        copy.insetAmount += amount
        return copy
    }

    func path(in rect: CGRect) -> Path {
        let box = rect.insetBy(dx: insetAmount, dy: insetAmount)
        guard box.width > 0, box.height > 0 else { return Path() }

        switch style {
        case .chamferedHUD:
            let cut = min(8, box.width * 0.16, box.height * 0.28)
            var p = Path()
            p.move(to: CGPoint(x: box.minX + cut, y: box.minY))
            p.addLine(to: CGPoint(x: box.maxX - cut, y: box.minY))
            p.addLine(to: CGPoint(x: box.maxX, y: box.minY + cut))
            p.addLine(to: CGPoint(x: box.maxX, y: box.maxY - cut))
            p.addLine(to: CGPoint(x: box.maxX - cut, y: box.maxY))
            p.addLine(to: CGPoint(x: box.minX + cut, y: box.maxY))
            p.addLine(to: CGPoint(x: box.minX, y: box.maxY - cut))
            p.addLine(to: CGPoint(x: box.minX, y: box.minY + cut))
            p.closeSubpath()
            return p

        case .cyberCut:
            // Asymmetric high-energy cyber bevel: dramatic cut on top-left & bottom-right.
            let cut = min(10, box.width * 0.18, box.height * 0.32)
            let small: CGFloat = 3
            var p = Path()
            p.move(to: CGPoint(x: box.minX + cut, y: box.minY))
            p.addLine(to: CGPoint(x: box.maxX - small, y: box.minY))
            p.addLine(to: CGPoint(x: box.maxX, y: box.minY + small))
            p.addLine(to: CGPoint(x: box.maxX, y: box.maxY - cut))
            p.addLine(to: CGPoint(x: box.maxX - cut, y: box.maxY))
            p.addLine(to: CGPoint(x: box.minX + small, y: box.maxY))
            p.addLine(to: CGPoint(x: box.minX, y: box.maxY - small))
            p.addLine(to: CGPoint(x: box.minX, y: box.minY + cut))
            p.closeSubpath()
            return p

        case .pixelBlock:
            // Authentic 8-bit 2-step pixel-notched staircase corners.
            let p1: CGFloat = min(3.5, box.width * 0.08, box.height * 0.12)
            let p2: CGFloat = p1 * 2
            var p = Path()
            p.move(to: CGPoint(x: box.minX + p2, y: box.minY))
            p.addLine(to: CGPoint(x: box.maxX - p2, y: box.minY))
            p.addLine(to: CGPoint(x: box.maxX - p2, y: box.minY + p1))
            p.addLine(to: CGPoint(x: box.maxX - p1, y: box.minY + p1))
            p.addLine(to: CGPoint(x: box.maxX - p1, y: box.minY + p2))
            p.addLine(to: CGPoint(x: box.maxX, y: box.minY + p2))
            p.addLine(to: CGPoint(x: box.maxX, y: box.maxY - p2))
            p.addLine(to: CGPoint(x: box.maxX - p1, y: box.maxY - p2))
            p.addLine(to: CGPoint(x: box.maxX - p1, y: box.maxY - p1))
            p.addLine(to: CGPoint(x: box.maxX - p2, y: box.maxY - p1))
            p.addLine(to: CGPoint(x: box.maxX - p2, y: box.maxY))
            p.addLine(to: CGPoint(x: box.minX + p2, y: box.maxY))
            p.addLine(to: CGPoint(x: box.minX + p2, y: box.maxY - p1))
            p.addLine(to: CGPoint(x: box.minX + p1, y: box.maxY - p1))
            p.addLine(to: CGPoint(x: box.minX + p1, y: box.maxY - p2))
            p.addLine(to: CGPoint(x: box.minX, y: box.maxY - p2))
            p.addLine(to: CGPoint(x: box.minX, y: box.minY + p2))
            p.addLine(to: CGPoint(x: box.minX + p1, y: box.minY + p2))
            p.addLine(to: CGPoint(x: box.minX + p1, y: box.minY + p1))
            p.addLine(to: CGPoint(x: box.minX + p2, y: box.minY + p1))
            p.closeSubpath()
            return p

        default:
            let radius = max(style.cornerRadius - insetAmount * 0.5, 2)
            return RoundedRectangle(cornerRadius: radius, style: .continuous).path(in: box)
        }
    }
}

// MARK: - Color Hex Helpers

extension Color {
    init?(hexRGB: String) {
        let value = hexRGB.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        guard value.count == 6, let rgb = UInt64(value, radix: 16) else { return nil }
        self.init(
            red: Double((rgb >> 16) & 0xFF) / 255,
            green: Double((rgb >> 8) & 0xFF) / 255,
            blue: Double(rgb & 0xFF) / 255
        )
    }

    var hexRGB: String? {
        guard let color = NSColor(self).usingColorSpace(.sRGB) else { return nil }
        return String(
            format: "%02X%02X%02X",
            Int((color.redComponent * 255).rounded()),
            Int((color.greenComponent * 255).rounded()),
            Int((color.blueComponent * 255).rounded())
        )
    }
}

extension View {
    /// Fades a horizontally-clipped run of text out at both ends, so an
    /// overflowing title dissolves instead of being chopped off mid-glyph.
    func edgeFade(_ width: CGFloat = 12) -> some View {
        mask(
            HStack(spacing: 0) {
                LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing)
                    .frame(width: width)
                Rectangle()
                LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(width: width)
            }
        )
    }
}

// MARK: - Environment & Card / Row Surfaces

private struct NotchThemeKey: EnvironmentKey {
    static let defaultValue: Theme.Resolved = .obsidian
}

extension EnvironmentValues {
    var notchTheme: Theme.Resolved {
        get { self[NotchThemeKey.self] }
        set { self[NotchThemeKey.self] = newValue }
    }
}

extension View {
    /// Standard card treatment inside the expanded panel: adapts its shape,
    /// surface fill, inner architectural trim, bevel highlight, and shadow to
    /// the active Theme Style.
    func notchCard(padding: CGFloat = 10, tint: Color? = nil) -> some View {
        modifier(NotchCardSurfaceModifier(padding: padding, tint: tint))
    }
}

private struct NotchCardSurfaceModifier: ViewModifier {
    @Environment(\.notchTheme) private var theme
    let padding: CGFloat
    let tint: Color?

    func body(content: Content) -> some View {
        let shape = NotchCardShape(style: theme.cardStyle)
        content
            .padding(padding)
            .background { cardBackground(shape: shape) }
            .overlay {
                NotchCardBorderChrome(theme: theme, tint: tint)
                    .allowsHitTesting(false)
            }
            .shadow(
                color: theme.cardShadowColor,
                radius: theme.isLightSurface ? 10 : 12,
                y: theme.isLightSurface ? 3 : 4
            )
    }

    private func cardBackground(shape: NotchCardShape) -> some View {
        ZStack {
            shape.fill(
                LinearGradient(
                    stops: [
                        .init(color: theme.cardRaisedColor.opacity(theme.isLightSurface ? 0.94 : 0.88), location: 0),
                        .init(color: theme.cardElevatedColor.opacity(theme.isLightSurface ? 0.92 : 0.96), location: 0.50),
                        .init(color: theme.cardFloorColor.opacity(theme.isLightSurface ? 0.90 : 0.98), location: 1)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )

            if let tint {
                shape.fill(
                    RadialGradient(
                        stops: [
                            .init(color: tint.opacity(theme.isLightSurface ? 0.14 : 0.22), location: 0),
                            .init(color: tint.opacity(theme.isLightSurface ? 0.04 : 0.06), location: 0.52),
                            .init(color: .clear, location: 1)
                        ],
                        center: UnitPoint(x: 0.14, y: 0.14),
                        startRadius: 4,
                        endRadius: 240
                    )
                )
            } else if theme.style != .obsidian {
                shape.fill(
                    RadialGradient(
                        stops: [
                            .init(color: theme.accent.opacity(theme.isLightSurface ? 0.09 : 0.12), location: 0),
                            .init(color: .clear, location: 1)
                        ],
                        center: UnitPoint(x: 0.12, y: 0.10),
                        startRadius: 2,
                        endRadius: 190
                    )
                )
            }

            // Sculpted specular catch-light along upper edge.
            shape.fill(
                LinearGradient(
                    stops: [
                        .init(color: Color.white.opacity(theme.isLightSurface ? 0.62 : 0.075), location: 0),
                        .init(color: .clear, location: 0.34)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
        }
    }
}

/// Shared bespoke architectural border, inner filigree, and corner micro-detail
/// overlay applied uniformly across both standard cards (`notchCard`) and media
/// cards (`notchMediaCard`).
struct NotchCardBorderChrome: View {
    let theme: Theme.Resolved
    var tint: Color? = nil

    var body: some View {
        let shape = NotchCardShape(style: theme.cardStyle)
        let primaryEdge = tint ?? theme.accent
        let secondaryEdge = theme.secondaryAccent

        switch theme.cardStyle {
        case .chamferedHUD:
            // Reactor HUD: brushed crimson-gold armor bevel + glowing arc-cyan corner reticles + top status bar.
            ZStack {
                shape.strokeBorder(
                    LinearGradient(
                        colors: [
                            secondaryEdge.opacity(0.76),
                            primaryEdge.opacity(0.62),
                            secondaryEdge.opacity(0.38)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.15
                )
                shape.inset(by: 2.2).strokeBorder(
                    primaryEdge.opacity(0.16),
                    lineWidth: 0.55
                )
                HUDCardReticleOverlay(primary: primaryEdge, secondary: secondaryEdge)
            }

        case .cyberCut:
            // Cyber Neon: glowing dual cyan-to-magenta neon rim, left plasma bar & circuit corner nodes.
            ZStack(alignment: .leading) {
                shape.strokeBorder(
                    LinearGradient(
                        colors: [primaryEdge.opacity(0.92), secondaryEdge.opacity(0.88)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.25
                )
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [primaryEdge, secondaryEdge],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: 2.6)
                    .padding(.vertical, 11)
                    .padding(.leading, 1.5)
                    .shadow(color: primaryEdge.opacity(0.85), radius: 4)
                CyberCardCornerNodes(primary: primaryEdge, secondary: secondaryEdge)
            }

        case .pixelBlock:
            // Crisp 8-bit/16-bit retro double-bevel pixel frame with bright corner pixels.
            ZStack {
                shape.strokeBorder(
                    LinearGradient(
                        colors: [primaryEdge.opacity(0.95), secondaryEdge.opacity(0.92)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 2.0
                )
                shape.inset(by: 2.2).strokeBorder(
                    theme.isLightSurface ? Color.white.opacity(0.86) : Color.black.opacity(0.55),
                    lineWidth: 1.0
                )
                PixelCardCornerDots(primary: primaryEdge, secondary: secondaryEdge)
            }

        case .royalGem:
            // Starlight Princess: outer pearl-gold jewel bevel + ornate inner filigree + faceted corner gems.
            ZStack {
                shape.strokeBorder(
                    LinearGradient(
                        stops: [
                            .init(color: Color.white.opacity(0.98), location: 0),
                            .init(color: secondaryEdge.opacity(0.88), location: 0.48),
                            .init(color: primaryEdge.opacity(0.58), location: 1)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.35
                )
                shape.inset(by: 3.0).strokeBorder(
                    LinearGradient(
                        colors: [secondaryEdge.opacity(0.52), primaryEdge.opacity(0.32), secondaryEdge.opacity(0.52)],
                        startPoint: .leading,
                        endPoint: .trailing
                    ),
                    lineWidth: 0.75
                )
                RoyalCardCornerDiamonds(gold: secondaryEdge, rose: primaryEdge, ornate: true)
            }

        case .pillowySoft:
            // Sakura Dream & Matcha Cream: thick frosted ceramic rim + theme-specific botanical corner craft.
            ZStack {
                shape.strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(0.98), secondaryEdge.opacity(0.62)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1.55
                )
                shape.inset(by: 2.4).strokeBorder(
                    theme.style == .matcha
                        ? Color(red: 0.80, green: 0.65, blue: 0.28).opacity(0.36)
                        : Color.white.opacity(0.50),
                    lineWidth: 0.7
                )
                if theme.style == .sakura {
                    SakuraCardCornerPetals(primary: primaryEdge, secondary: secondaryEdge)
                } else if theme.style == .matcha {
                    MatchaCardKintsugiCorners(leaf: primaryEdge)
                }
            }

        case .editorialLuxury:
            // Champagne Rose: Art Deco double rose-gold hairline frame with stepped corner filigree & diamonds.
            ZStack {
                shape.strokeBorder(
                    LinearGradient(
                        colors: [secondaryEdge.opacity(0.92), primaryEdge.opacity(0.64), secondaryEdge.opacity(0.78)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.2
                )
                shape.inset(by: 3.0).strokeBorder(
                    secondaryEdge.opacity(0.44),
                    lineWidth: 0.7
                )
                RoyalCardCornerDiamonds(gold: secondaryEdge, rose: primaryEdge, ornate: false)
            }

        case .tactical:
            // Shadow Knight: machined gunmetal armor bevel + micro-rivets + glowing signal-amber beacon rail.
            ZStack(alignment: .topLeading) {
                shape.strokeBorder(
                    LinearGradient(
                        colors: [secondaryEdge.opacity(0.72), Color.white.opacity(0.18), secondaryEdge.opacity(0.38)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.15
                )
                shape.inset(by: 2.0).strokeBorder(
                    Color.black.opacity(0.42),
                    lineWidth: 0.7
                )
                Capsule()
                    .fill(primaryEdge.opacity(0.96))
                    .frame(width: 26, height: 2.2)
                    .padding(.leading, 8)
                    .padding(.top, 0.5)
                    .shadow(color: primaryEdge.opacity(0.65), radius: 3)
                TacticalCardRivets(steel: secondaryEdge, amber: primaryEdge)
            }

        case .crystalline:
            // Enchanted Forest: bioluminescent emerald & moonlight-gold crystal rim + corner woodland vines.
            ZStack {
                shape.strokeBorder(
                    LinearGradient(
                        colors: [primaryEdge.opacity(0.84), secondaryEdge.opacity(0.68), primaryEdge.opacity(0.36)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.2
                )
                shape.inset(by: 2.4).strokeBorder(
                    secondaryEdge.opacity(0.24),
                    lineWidth: 0.65
                )
                EnchantedCardCornerVines(emerald: primaryEdge, gold: secondaryEdge)
            }

        case .standard:
            let rimLead: Color = tint ?? (theme.isLightSurface ? Color.white : theme.cardBorderHighlight)
            let rimOpacity: Double = theme.isLightSurface
                ? 0.96
                : (tint == nil ? 0.16 : 0.34)
            ZStack {
                shape.strokeBorder(
                    LinearGradient(
                        stops: [
                            .init(color: rimLead.opacity(rimOpacity), location: 0),
                            .init(color: (theme.isLightSurface ? secondaryEdge : Color.white).opacity(theme.isLightSurface ? 0.48 : 0.07), location: 0.38),
                            .init(color: Theme.hairline.opacity(theme.isLightSurface ? 0.84 : 0.32), location: 1)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: theme.isLightSurface ? 1.2 : 0.8
                )
                if theme.style == .titanium {
                    shape.inset(by: 1.6).strokeBorder(
                        Color.white.opacity(0.76),
                        lineWidth: 0.65
                    )
                    TitaniumCardMachinedPins(steel: secondaryEdge, cobalt: primaryEdge)
                }
            }
        }
    }
}

/// Precision HUD corner reticles & telemetry notches etched onto all four
/// chamfered corners of Reactor HUD armor plates.
struct HUDCardReticleOverlay: View {
    let primary: Color
    let secondary: Color

    var body: some View {
        Canvas { context, size in
            let cut: CGFloat = min(8, size.width * 0.16, size.height * 0.28)
            var cyan = Path()
            // Top-left & bottom-right arc-cyan reticles
            cyan.move(to: CGPoint(x: 1, y: cut + 7))
            cyan.addLine(to: CGPoint(x: 1, y: cut))
            cyan.addLine(to: CGPoint(x: cut, y: 1))
            cyan.addLine(to: CGPoint(x: cut + 11, y: 1))

            cyan.move(to: CGPoint(x: size.width - 1, y: size.height - cut - 7))
            cyan.addLine(to: CGPoint(x: size.width - 1, y: size.height - cut))
            cyan.addLine(to: CGPoint(x: size.width - cut, y: size.height - 1))
            cyan.addLine(to: CGPoint(x: size.width - cut - 11, y: size.height - 1))

            context.stroke(
                cyan,
                with: .color(primary.opacity(0.96)),
                style: StrokeStyle(lineWidth: 1.65, lineCap: .round, lineJoin: .round)
            )

            // Top-right & bottom-left brushed gold armor chamfers
            var gold = Path()
            gold.move(to: CGPoint(x: size.width - cut - 9, y: 1))
            gold.addLine(to: CGPoint(x: size.width - cut, y: 1))
            gold.addLine(to: CGPoint(x: size.width - 1, y: cut))
            gold.addLine(to: CGPoint(x: size.width - 1, y: cut + 6))

            gold.move(to: CGPoint(x: 1, y: size.height - cut - 6))
            gold.addLine(to: CGPoint(x: 1, y: size.height - cut))
            gold.addLine(to: CGPoint(x: cut, y: size.height - 1))
            gold.addLine(to: CGPoint(x: cut + 9, y: size.height - 1))

            context.stroke(
                gold,
                with: .color(secondary.opacity(0.92)),
                style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round)
            )

            // Subtle top-center gold telemetry bar on wider plates.
            if size.width > 160 {
                let mid = size.width / 2
                var ticks = Path()
                ticks.move(to: CGPoint(x: mid - 12, y: 1.2))
                ticks.addLine(to: CGPoint(x: mid + 12, y: 1.2))
                context.stroke(ticks, with: .color(secondary.opacity(0.75)), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
            }
        }
    }
}

/// Glowing neon PCB circuit corner nodes for Cyber Neon cards.
struct CyberCardCornerNodes: View {
    let primary: Color
    let secondary: Color

    var body: some View {
        Canvas { context, size in
            let pts: [(CGPoint, Color)] = [
                (CGPoint(x: size.width - 7, y: 5.5), primary),
                (CGPoint(x: 7, y: size.height - 5.5), secondary),
                (CGPoint(x: size.width - 9, y: size.height - 5.5), secondary)
            ]
            for (pt, color) in pts {
                context.fill(
                    Path(ellipseIn: CGRect(x: pt.x - 1.6, y: pt.y - 1.6, width: 3.2, height: 3.2)),
                    with: .color(color.opacity(0.92))
                )
            }
            if size.width > 160 {
                var dash = Path()
                dash.move(to: CGPoint(x: size.width - 28, y: 1.2))
                dash.addLine(to: CGPoint(x: size.width - 10, y: 1.2))
                context.stroke(dash, with: .color(secondary.opacity(0.85)), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
            }
        }
    }
}

/// Crisp 8-bit highlight pixel dots anchored inside Pixel card corners.
struct PixelCardCornerDots: View {
    let primary: Color
    let secondary: Color

    var body: some View {
        Canvas { context, size in
            let s: CGFloat = 3
            let pts: [(CGPoint, Color)] = [
                (CGPoint(x: 5, y: 5), primary),
                (CGPoint(x: size.width - 8, y: 5), secondary),
                (CGPoint(x: 5, y: size.height - 8), secondary),
                (CGPoint(x: size.width - 8, y: size.height - 8), primary)
            ]
            for (pt, color) in pts {
                context.fill(Path(CGRect(x: pt.x, y: pt.y, width: s, height: s)), with: .color(color.opacity(0.9)))
            }
        }
    }
}

/// Faceted diamond corner studs & delicate gold filigree accents for Royal Gem
/// and Editorial Luxury cards.
struct RoyalCardCornerDiamonds: View {
    let gold: Color
    let rose: Color
    var ornate: Bool = false

    var body: some View {
        Canvas { context, size in
            let pts = [
                CGPoint(x: 7.5, y: 7.5),
                CGPoint(x: size.width - 7.5, y: 7.5),
                CGPoint(x: 7.5, y: size.height - 7.5),
                CGPoint(x: size.width - 7.5, y: size.height - 7.5)
            ]
            for pt in pts {
                let r: CGFloat = ornate ? 2.7 : 2.3
                var d = Path()
                d.move(to: CGPoint(x: pt.x, y: pt.y - r))
                d.addLine(to: CGPoint(x: pt.x + r, y: pt.y))
                d.addLine(to: CGPoint(x: pt.x, y: pt.y + r))
                d.addLine(to: CGPoint(x: pt.x - r, y: pt.y))
                d.closeSubpath()
                context.fill(d, with: .color(gold.opacity(0.86)))
                if ornate {
                    context.fill(
                        Path(ellipseIn: CGRect(x: pt.x - 0.9, y: pt.y - 0.9, width: 1.8, height: 1.8)),
                        with: .color(Color.white.opacity(0.92))
                    )
                }
            }
            if size.width > 160 {
                // Subtle top-center royal pearl/diamond clasp on wide cards.
                let cx = size.width / 2
                let r: CGFloat = 2.6
                var topGem = Path()
                topGem.move(to: CGPoint(x: cx, y: 1.8 - r * 0.5))
                topGem.addLine(to: CGPoint(x: cx + r, y: 1.8 + r * 0.5))
                topGem.addLine(to: CGPoint(x: cx, y: 1.8 + r * 1.5))
                topGem.addLine(to: CGPoint(x: cx - r, y: 1.8 + r * 0.5))
                topGem.closeSubpath()
                context.fill(topGem, with: .color(ornate ? rose.opacity(0.75) : gold.opacity(0.82)))
            }
        }
    }
}

/// Delicate blush-pink corner sakura petals tucked onto Sakura Dream cards.
struct SakuraCardCornerPetals: View {
    let primary: Color
    let secondary: Color

    var body: some View {
        Canvas { context, size in
            let spots: [(CGPoint, Double)] = [
                (CGPoint(x: 9, y: 9), -0.7),
                (CGPoint(x: size.width - 9, y: 9), 0.7),
                (CGPoint(x: size.width - 9, y: size.height - 9), 2.4)
            ]
            for (pt, rot) in spots {
                var pc = context
                pc.translateBy(x: pt.x, y: pt.y)
                pc.rotate(by: .radians(rot))
                var petal = Path()
                petal.move(to: CGPoint(x: 0, y: 2.6))
                petal.addCurve(to: CGPoint(x: -0.7, y: -2.2), control1: CGPoint(x: -2.4, y: 1.0), control2: CGPoint(x: -2.0, y: -1.4))
                petal.addLine(to: CGPoint(x: 0, y: -1.3))
                petal.addLine(to: CGPoint(x: 0.7, y: -2.2))
                petal.addCurve(to: CGPoint(x: 0, y: 2.6), control1: CGPoint(x: 2.0, y: -1.4), control2: CGPoint(x: 2.4, y: 1.0))
                petal.closeSubpath()
                pc.fill(petal, with: .color(secondary.opacity(0.85)))
                pc.fill(Path(ellipseIn: CGRect(x: -0.7, y: -0.4, width: 1.4, height: 1.4)), with: .color(primary.opacity(0.65)))
            }
        }
    }
}

/// Golden kintsugi ceramic corner hairline seams for Matcha Cream cards.
struct MatchaCardKintsugiCorners: View {
    let leaf: Color

    var body: some View {
        Canvas { context, size in
            let gold = Color(red: 0.80, green: 0.64, blue: 0.25)
            var vein = Path()
            vein.move(to: CGPoint(x: size.width - 20, y: 2.2))
            vein.addQuadCurve(to: CGPoint(x: size.width - 9, y: 8.5), control: CGPoint(x: size.width - 13, y: 3.5))
            vein.addQuadCurve(to: CGPoint(x: size.width - 2.5, y: 18), control: CGPoint(x: size.width - 5, y: 12))
            context.stroke(vein, with: .color(gold.opacity(0.75)), style: StrokeStyle(lineWidth: 1.0, lineCap: .round))

            // Subtle sage dew-dot on opposite lower corner.
            context.fill(
                Path(ellipseIn: CGRect(x: 7.5, y: size.height - 10.5, width: 3.0, height: 3.0)),
                with: .color(leaf.opacity(0.55))
            )
            context.fill(
                Path(ellipseIn: CGRect(x: 12.2, y: size.height - 8.5, width: 2.0, height: 2.0)),
                with: .color(gold.opacity(0.65))
            )
        }
    }
}

/// Bioluminescent emerald botanical curls & golden firefly dew-dots for Enchanted Forest cards.
struct EnchantedCardCornerVines: View {
    let emerald: Color
    let gold: Color

    var body: some View {
        Canvas { context, size in
            for (cx, cy, dx, dy) in [
                (CGFloat(4.5), CGFloat(4.5), CGFloat(1), CGFloat(1)),
                (size.width - 4.5, CGFloat(4.5), CGFloat(-1), CGFloat(1)),
                (CGFloat(4.5), size.height - 4.5, CGFloat(1), CGFloat(-1)),
                (size.width - 4.5, size.height - 4.5, CGFloat(-1), CGFloat(-1))
            ] {
                var curl = Path()
                curl.move(to: CGPoint(x: cx, y: cy + dy * 10))
                curl.addQuadCurve(to: CGPoint(x: cx + dx * 10, y: cy), control: CGPoint(x: cx, y: cy))
                context.stroke(curl, with: .color(emerald.opacity(0.72)), style: StrokeStyle(lineWidth: 1.05, lineCap: .round))
                context.fill(
                    Path(ellipseIn: CGRect(x: cx + dx * 3.5 - 1.2, y: cy + dy * 3.5 - 1.2, width: 2.4, height: 2.4)),
                    with: .color(gold.opacity(0.88))
                )
            }
        }
    }
}

/// Precision CNC-machined micro fasteners & specular index dot for Titanium Silver cards.
struct TitaniumCardMachinedPins: View {
    let steel: Color
    let cobalt: Color

    var body: some View {
        Canvas { context, size in
            let pts = [
                CGPoint(x: 6.5, y: 6.5),
                CGPoint(x: size.width - 6.5, y: 6.5),
                CGPoint(x: 6.5, y: size.height - 6.5),
                CGPoint(x: size.width - 6.5, y: size.height - 6.5)
            ]
            for pt in pts {
                context.fill(
                    Path(ellipseIn: CGRect(x: pt.x - 1.8, y: pt.y - 1.8, width: 3.6, height: 3.6)),
                    with: .color(steel.opacity(0.42))
                )
                context.stroke(
                    Path(ellipseIn: CGRect(x: pt.x - 1.8, y: pt.y - 1.8, width: 3.6, height: 3.6)),
                    with: .color(.white.opacity(0.88)),
                    style: StrokeStyle(lineWidth: 0.55)
                )
            }
            if size.width > 160 {
                context.fill(
                    Path(roundedRect: CGRect(x: size.width / 2 - 7, y: 1.0, width: 14, height: 1.6), cornerRadius: 0.8),
                    with: .color(cobalt.opacity(0.55))
                )
            }
        }
    }
}

/// Machined stealth micro-rivets & angular corner bolts tucked inside Shadow Knight cards.
struct TacticalCardRivets: View {
    let steel: Color
    var amber: Color = Color(red: 0.96, green: 0.72, blue: 0.18)

    var body: some View {
        Canvas { context, size in
            let pts = [
                CGPoint(x: size.width - 6.5, y: 6.5),
                CGPoint(x: 6.5, y: size.height - 6.5),
                CGPoint(x: size.width - 6.5, y: size.height - 6.5)
            ]
            for pt in pts {
                context.fill(
                    Path(ellipseIn: CGRect(x: pt.x - 1.6, y: pt.y - 1.6, width: 3.2, height: 3.2)),
                    with: .color(steel.opacity(0.75))
                )
                context.fill(
                    Path(ellipseIn: CGRect(x: pt.x - 0.6, y: pt.y - 0.6, width: 1.2, height: 1.2)),
                    with: .color(Color.black.opacity(0.65))
                )
            }
            // Subtle bottom-right amber micro-notch.
            var notch = Path()
            notch.move(to: CGPoint(x: size.width - 14, y: size.height - 1.2))
            notch.addLine(to: CGPoint(x: size.width - 5, y: size.height - 1.2))
            context.stroke(notch, with: .color(amber.opacity(0.75)), style: StrokeStyle(lineWidth: 1.5, lineCap: .square))
        }
    }
}

extension View {
    /// A row inside a list tab: flatter than a card, with tactile hover brightening
    /// and theme-aware surface polarity & geometry.
    func notchRow() -> some View {
        modifier(NotchRowSurfaceModifier())
    }
}

private struct NotchRowSurfaceModifier: ViewModifier {
    @Environment(\.notchTheme) private var theme
    @State private var isHovering = false

    func body(content: Content) -> some View {
        let radius = max(theme.cardStyle.tabTileRadius + 1, 5)
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let borderTop = theme.isLightSurface
            ? Color.white
            : (theme.style == .obsidian ? Color.white : theme.secondaryAccent)
        content
            .padding(.vertical, 6)
            .padding(.horizontal, 9)
            .background(
                shape.fill(
                    isHovering
                        ? theme.cardRaisedColor.opacity(theme.isLightSurface ? 0.96 : 0.88)
                        : theme.cardElevatedColor.opacity(theme.isLightSurface ? 0.82 : 0.92)
                )
            )
            .overlay(
                shape.strokeBorder(
                    LinearGradient(
                        colors: [
                            borderTop.opacity(theme.isLightSurface ? (isHovering ? 0.95 : 0.72) : (isHovering ? 0.28 : 0.14)),
                            theme.secondaryAccent.opacity(isHovering ? 0.30 : 0.12)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: theme.isLightSurface ? 0.85 : 0.7
                )
            )
            .onHover { isHovering = $0 }
            .animation(Motion.hover, value: isHovering)
    }
}

/// The count-and-actions line above a list.
struct NotchListHeader<Actions: View>: View {
    let title: String
    @ViewBuilder var actions: () -> Actions

    init(_ title: String, @ViewBuilder actions: @escaping () -> Actions) {
        self.title = title
        self.actions = actions
    }

    var body: some View {
        HStack(spacing: 10) {
            Text(title)
                .font(.system(size: Theme.TextSize.caption, weight: .semibold))
                .foregroundStyle(Theme.tertiaryText)
            Spacer(minLength: 6)
            actions()
        }
    }
}

extension NotchListHeader where Actions == EmptyView {
    init(_ title: String) {
        self.init(title) { EmptyView() }
    }
}

/// A text-only action in a list header: "Clear", "Search".
struct NotchTextButton: View {
    let title: String
    var tint: Color = Theme.secondaryText
    let action: () -> Void

    @State private var isHovering = false

    init(_ title: String, tint: Color = Theme.secondaryText, action: @escaping () -> Void) {
        self.title = title
        self.tint = tint
        self.action = action
    }

    var body: some View {
        Button(title, action: action)
            .buttonStyle(.plain)
            .font(.system(size: Theme.TextSize.caption, weight: .medium))
            .foregroundStyle(isHovering ? Theme.primaryText : tint)
            .onHover { isHovering = $0 }
            .animation(Motion.hover, value: isHovering)
    }
}

extension View {
    /// Draws a text field's placeholder in the panel's own text colour.
    func notchPlaceholder(_ placeholder: String, isShown: Bool, font: Font) -> some View {
        background(alignment: .leading) {
            if isShown {
                Text(placeholder)
                    .font(font)
                    .foregroundStyle(Theme.tertiaryText)
                    .lineLimit(1)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }
}
