import Foundation

/// The three sizes the panel can take.
enum NotchState: Equatable {
    /// Exactly the hardware notch. Invisible on a notched Mac.
    case collapsed
    /// A wider pill that reports one live thing (now playing, a download, a drop target).
    case peek
    /// The full widget surface.
    case expanded

    var isExpanded: Bool { self == .expanded }
}

/// What a peek is currently reporting, which is what decides how wide it is.
///
/// Separate cases rather than a `hasBanner` flag, because each needs genuinely
/// different room: artwork and an equaliser are small and fixed, live progress
/// needs readable text, a banner needs a line or two, and an agent strip grows
/// with every agent that starts working.
enum PeekContent: Equatable {
    /// A short-lived hardware control such as volume or display brightness.
    case systemHUD
    case privacy
    case focus
    case meeting
    /// The wellness buddy asking for a break.
    case buddy
    case media
    case live
    /// - Parameters:
    ///   - agents: how many distinct agents are working, each bringing its own
    ///     mark and clock.
    ///   - needsAttention: whether any working agent is waiting on user input
    ///     (widens the strip only while "Needs you" is shown).
    case agent(agents: Int, needsAttention: Bool = false)
    case banner
}

/// Standing live activities that can run concurrently and compete for the
/// compact notch peek. Users can pin any active source directly from the
/// expanded notch without opening Settings.
enum LivePeekSource: String, CaseIterable, Identifiable, Equatable {
    case media
    case agent
    case focus
    case meeting
    case buddy
    case live

    var id: String { rawValue }

    var title: String {
        switch self {
        case .media: return "Playing"
        case .agent: return "Agents"
        case .focus: return "Focus"
        case .meeting: return "Meeting"
        case .buddy: return "Buddy"
        case .live: return "Live"
        }
    }

    var systemImage: String {
        switch self {
        case .media: return "music.note"
        case .agent: return RobotGlyph.symbolName
        case .focus: return "timer"
        case .meeting: return "calendar.badge.clock"
        case .buddy: return "leaf.fill"
        case .live: return "waveform.path.ecg"
        }
    }
}

/// The values shown beside the notch when a hardware control or system toggle
/// changes.
struct SystemHUDPresentation: Equatable {
    enum Kind: Equatable {
        case volume
        case brightness
        case keyboardBrightness
        case battery
        case bluetooth
        case focusMode
        case capsLock
        case keepAwake
        case microphone
    }

    var kind: Kind
    var level: Double = 0
    var isMuted = false
    /// Used by binary/status HUDs (Bluetooth connected, DND on, Caps Lock on,
    /// Charging active, Keep Awake on).
    var isActive = true
    var detail: String? = nil
    /// Optional SF Symbol override (e.g. `airpodspro` for a Bluetooth device).
    var symbolName: String? = nil

    var clampedLevel: Double { min(max(level, 0), 1) }

    var percentage: Int { Int((clampedLevel * 100).rounded()) }

    /// Whether this HUD displays a continuous level bar rather than a binary
    /// status readout.
    var showsLevelRail: Bool {
        switch kind {
        case .volume, .brightness, .keyboardBrightness, .battery: return true
        case .bluetooth, .focusMode, .capsLock, .keepAwake, .microphone: return false
        }
    }
}

/// Which widget the expanded panel is showing.
enum NotchTab: String, CaseIterable, Codable, Identifiable {
    case home
    case agents
    case capture
    case shortcuts
    case music
    case system
    case buddy
    case live
    case files
    case activity
    case clipboard
    case shelf

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: return "Home"
        case .agents: return "Agents"
        case .capture: return "Capture"
        case .shortcuts: return "Shortcuts"
        case .music: return "Music"
        case .system: return "System"
        case .buddy: return "Buddy"
        case .live: return "Live"
        case .files: return "Files"
        case .activity: return "Activity"
        case .clipboard: return "Clipboard"
        case .shelf: return "Shelf"
        }
    }

    var systemImage: String {
        switch self {
        case .home: return "square.grid.2x2.fill"
        case .agents: return RobotGlyph.symbolName
        case .capture: return "square.and.pencil"
        case .shortcuts: return "bolt.square.fill"
        case .music: return "music.note"
        case .system: return "gauge.medium"
        case .buddy: return "leaf.fill"
        case .live: return "waveform.path.ecg"
        case .files: return "arrow.down.circle.fill"
        case .activity: return "bell.fill"
        case .clipboard: return "doc.on.clipboard.fill"
        case .shelf: return "tray.full.fill"
        }
    }

    /// The tallest this tab's widget area may grow, or nil for no cap.
    ///
    /// Every tab is as tall as its content, so the panel never reserves room for
    /// the tallest one. The list tabs stop at this height and scroll beyond it,
    /// so a long history cannot push the panel past its ceiling. They used to be
    /// held at exactly this height, on the theory that a list changing size as
    /// items arrived would be distracting — but items arrive while the panel is
    /// closed (you copy, download and capture in other apps), and the fixed
    /// height mostly showed two rows floating in a list-sized gap.
    var widgetHeight: CGFloat? {
        switch self {
        case .home, .agents, .music, .system, .buddy: return nil
        case .capture, .shortcuts: return 132
        case .live: return 132
        case .files, .activity, .clipboard, .shelf: return 132
        }
    }
}
