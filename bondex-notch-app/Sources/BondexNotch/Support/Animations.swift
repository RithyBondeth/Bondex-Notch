import AppKit
import SwiftUI

/// Motion curves for the panel.
///
/// The expand/collapse curve is the identity of the product, so it is defined in
/// exactly one place and scaled by the user's animation-speed preference.
///
/// These use SwiftUI's `duration`/`bounce` spring form rather than
/// `response`/`dampingFraction`: `duration` is the perceptual settling time, so
/// scaling it by the speed factor changes how fast the panel feels without also
/// changing how much it overshoots.
enum Motion {

    private static var reduceMotion: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    enum Speed: String, CaseIterable, Codable, Identifiable {
        case calm
        case standard
        case snappy

        var id: String { rawValue }

        var displayName: String {
            switch self {
            case .calm: return "Calm"
            case .standard: return "Standard"
            case .snappy: return "Snappy"
            }
        }

        var factor: Double {
            switch self {
            case .calm: return 1.35
            case .standard: return 1.0
            case .snappy: return 0.72
            }
        }
    }

    /// The main open spring. A controlled amount of bounce gives the panel
    /// organic Dynamic-Island physicality sliding out of the notch without
    /// wobbling the top fillets.
    static func panel(_ speed: Speed) -> Animation {
        panelExpand(speed)
    }

    /// Lively liquid spring as the panel unfurls from the notch or widens for
    /// a live peek.
    static func panelExpand(_ speed: Speed) -> Animation {
        if reduceMotion { return .easeOut(duration: 0.12) }
        return .spring(duration: 0.44 * speed.factor, bounce: 0.22)
    }

    /// Crisp, near-critically-damped retract as the panel tucks back into the
    /// hardware notch, eliminating overshoot bounce or edge flicker on close.
    static func panelCollapse(_ speed: Speed) -> Animation {
        if reduceMotion { return .easeOut(duration: 0.10) }
        return .spring(duration: 0.30 * speed.factor, bounce: 0.04)
    }

    /// Content transitions inside the panel — directional tab glides, card
    /// expansions, and panel height settling.
    static func content(_ speed: Speed) -> Animation {
        if reduceMotion { return .easeOut(duration: 0.1) }
        return .spring(duration: 0.30 * speed.factor, bounce: 0.08)
    }

    /// Matched-geometry sliding pills (tab strip and segmented chips): lively
    /// enough to feel liquid, crisp enough to land cleanly on rapid clicks.
    static func tabPill(_ speed: Speed) -> Animation {
        if reduceMotion { return .easeOut(duration: 0.1) }
        return .spring(duration: 0.34 * speed.factor, bounce: 0.16)
    }

    /// Numbers, meters, rings, and chart bars gliding to updated values.
    static func value(_ speed: Speed) -> Animation {
        if reduceMotion { return .linear(duration: 0.08) }
        return .spring(duration: 0.46 * speed.factor, bounce: 0.04)
    }

    /// Tactile button, tile, and artwork press/state springs.
    static var interactive: Animation {
        if reduceMotion { return .linear(duration: 0.08) }
        return .spring(duration: 0.24, bounce: 0.26)
    }

    /// Slow ambient color crossfades (album-art tint, attention glow).
    static var ambient: Animation {
        if reduceMotion { return .linear(duration: 0.12) }
        return .easeInOut(duration: 0.52)
    }

    /// Hover affordances inside the panel. Critically damped spring so pointer
    /// sweeps feel silky without bouncing.
    static var hover: Animation {
        if reduceMotion { return .linear(duration: 0.08) }
        return .spring(duration: 0.18, bounce: 0.0)
    }
}
