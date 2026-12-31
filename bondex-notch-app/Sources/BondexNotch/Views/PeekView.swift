import SwiftUI

/// The compact state: a strip either side of the notch reporting one live thing.
/// Nothing is ever drawn in the middle, where the hardware notch is.
struct PeekView: View {

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @ObservedObject var environment: AppEnvironment
    @ObservedObject private var notch: NotchViewModel
    @ObservedObject private var settings: SettingsStore
    @ObservedObject private var nowPlaying: NowPlayingService
    @ObservedObject private var agents: AgentActivityService
    @ObservedObject private var liveActivities: LiveActivityService
    @ObservedObject private var focusTimer: FocusTimerService
    @ObservedObject private var meetings: UpcomingMeetingService
    @ObservedObject private var privacyActivity: PrivacyActivityService
    @ObservedObject private var buddy: WellnessBuddyService

    init(environment: AppEnvironment) {
        self.environment = environment
        self.notch = environment.notch
        self.settings = environment.settings
        self.nowPlaying = environment.nowPlaying
        self.agents = environment.agents
        self.liveActivities = environment.liveActivities
        self.focusTimer = environment.focusTimer
        self.meetings = environment.meetings
        self.privacyActivity = environment.privacyActivity
        self.buddy = environment.buddy
    }

    private var accent: Color { settings.effectiveAccentColor }
    private var notchWidth: CGFloat { notch.geometry.notchSize.width }

    /// The agents the peek is reporting: the ones a hook reports working.
    ///
    /// Agents working outrank playback here. Both can be true at once, and the
    /// peek has room for one kind of thing — but music is ambient and lasts for
    /// hours, while an agent working is the transient state you actually want to
    /// know the end of. Playback is one hover away in the panel; the agent, once
    /// it stops, is gone.
    ///
    /// Agents that are merely open never appear here, and concurrent sessions
    /// of the same agent collapse to a single orb + clock in the compact notch
    /// (all individual sessions live in the expanded overlay). Mirrors
    /// `NotchViewModel.workingAgentCount`, which sized the strip.
    private var workingAgents: [AgentActivity] {
        AgentActivityService.compactPeekActivities(from: agents.active)
    }
    private var currentLive: LiveActivity? { liveActivities.active.first }

    /// Each side of the notch gets exactly half of what is left over, so the
    /// gap between them sits precisely over the camera housing.
    ///
    /// The strips used to share the free width by layout priority, which let
    /// the trailing one grow towards the middle and shoved the gap off-centre —
    /// the start of a banner line, or the volume rail, then rendered under the
    /// hardware notch where nobody could see it. Content that does not fit a
    /// wing now truncates inside it instead.
    private var wingWidth: CGFloat {
        notch.geometry.peekWingWidth(forPeekWidth: notch.contentSize.width)
    }

    private var outerWingPadding: CGFloat { 8 }
    /// On Macs with a physical notch, `notchWidth` from macOS's auxiliary areas
    /// already includes safety margin on each side of the camera cutout; adding
    /// extra inner padding pushes compact icons noticeably away from the notch.
    private var innerWingPadding: CGFloat { notch.geometry.hasHardwareNotch ? 0 : 4 }

    /// Compact glyph and logo-stack wings look most balanced centered in their
    /// tight wing rather than pinned to the far outer edge away from the notch.
    private var centersLeadingWing: Bool {
        switch notch.peekContent {
        case .media, .focus, .agent:
            return true
        default:
            return false
        }
    }

    private var centersTrailingWing: Bool {
        notch.peekContent == .media
    }

    var body: some View {
        HStack(spacing: 0) {
            leading
                .padding(.leading, centersLeadingWing ? 0 : outerWingPadding)
                .padding(.trailing, centersLeadingWing ? 0 : innerWingPadding)
                .frame(width: wingWidth, alignment: centersLeadingWing ? .center : .leading)

            // Reserved for the hardware notch. On floating-island external
            // displays there is no physical camera cutout blocking the center,
            // so a media peek can show a crisp centered track title between the
            // artwork and equalizer.
            Group {
                if notch.geometry.isFloatingCapsule,
                   notch.peekContent == .media,
                   let track = nowPlaying.nowPlaying,
                   !track.title.isEmpty {
                    Text(track.title)
                        .font(.system(size: Theme.TextSize.footnote, weight: .semibold))
                        .foregroundStyle(Theme.primaryText.opacity(0.92))
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .padding(.horizontal, 6)
                } else {
                    Color.clear
                }
            }
            .frame(width: notchWidth)

            trailing
                .padding(.leading, centersTrailingWing ? 0 : innerWingPadding)
                .padding(.trailing, centersTrailingWing ? 0 : outerWingPadding)
                .frame(width: wingWidth, alignment: centersTrailingWing ? .center : .trailing)
        }
        // The peek is exactly the notch's height, so centring on the strip is
        // centring on the menu bar.
        .frame(maxHeight: .infinity)
    }

    // MARK: Leading

    /// Driven by `notch.peekContent`, the same decision that sized the strip,
    /// so the two cannot disagree about what the peek is showing.
    @ViewBuilder
    private var leading: some View {
        switch notch.peekContent {
        case .systemHUD:
            if let hud = notch.systemHUD {
                systemHUDIcon(hud)
                    .transition(systemHUDLeadingTransition)
            }
        case .privacy:
            PrivacyActivityMarks(state: privacyActivity.state)
                .accessibilityHidden(true)
                .transition(.scale.combined(with: .opacity))
        case .banner:
            if let banner = notch.banner {
                EventIcon(event: banner, size: 12)
                    .frame(width: 22, height: 22)
                    .background(
                        Circle().fill(banner.tint.opacity(0.16))
                    )
                    .transition(.scale.combined(with: .opacity))
            }
        case .focus:
            ZStack {
                ProgressRing(
                    value: focusTimer.snapshot.progress,
                    tint: accent,
                    lineWidth: 2.2
                )
                Image(systemName: "timer")
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(accent)
            }
            .frame(width: 22, height: 22)
            .accessibilityHidden(true)
            .transition(.scale.combined(with: .opacity))
        case .meeting:
            Image(systemName: "calendar.badge.clock")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color(red: 0.29, green: 0.62, blue: 0.98))
                .frame(width: 22, height: 22)
                .accessibilityHidden(true)
                .transition(.scale.combined(with: .opacity))
        case .buddy:
            BuddyMascot(
                energy: buddy.energy,
                isThirsty: buddy.isThirsty,
                isAnimated: false,
                skin: settings.effectiveBuddySkin
            )
                .frame(width: 24, height: 24)
                .accessibilityHidden(true)
                .transition(.scale.combined(with: .opacity))
        case .live:
            if let activity = currentLive {
                ZStack {
                    Circle().fill(accent.opacity(0.14))
                    if let progress = activity.progress {
                        ProgressRing(value: progress, tint: accent, lineWidth: 2.2)
                            .padding(3)
                    } else {
                        Image(systemName: "waveform.path.ecg")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(accent)
                    }
                }
                .frame(width: 22, height: 22)
                .transition(.scale.combined(with: .opacity))
            }
        case .agent:
            if workingAgents.count <= 1, let only = workingAgents.first {
                AgentOrb(kind: only.kind, size: 21, needsAttention: only.needsAttention)
                    .transition(.scale.combined(with: .opacity))
            } else if !workingAgents.isEmpty {
                AgentLogoStack(agents: workingAgents)
                    .transition(.scale.combined(with: .opacity))
            }
        case .media:
            if let track = nowPlaying.nowPlaying {
                let mediaTint = settings.effectiveThemeStyle == .obsidian
                    ? ArtworkColor.ambientColor(for: track.artwork, fallback: accent)
                    : accent
                ArtworkView(image: track.artwork, cornerRadius: 5, tint: mediaTint)
                    .frame(width: 21, height: 21)
                    .shadow(color: mediaTint.opacity(track.isPlaying ? 0.45 : 0.12), radius: 5)
                    .scaleEffect(track.isPlaying || reduceMotion ? 1 : 0.90)
                    .animation(Motion.interactive, value: track.isPlaying)
                    .transition(.scale.combined(with: .opacity))
            }
        }
    }

    // MARK: Trailing

    @ViewBuilder
    private var trailing: some View {
        switch notch.peekContent {
        case .systemHUD:
            if let hud = notch.systemHUD {
                systemHUDMeter(hud)
                    .transition(systemHUDTrailingTransition)
            }
        case .privacy:
            Text(privacyActivity.state.label)
                .font(.system(size: Theme.TextSize.footnote, weight: .semibold))
                .foregroundStyle(Theme.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .accessibilityLabel("Privacy indicator")
                .accessibilityValue(privacyActivity.state.accessibilityValue)
                .transition(.opacity)
        case .banner:
            if let banner = notch.banner {
                VStack(alignment: .trailing, spacing: 0) {
                    Text(banner.title)
                        .font(.system(size: Theme.TextSize.body, weight: .semibold))
                        .foregroundStyle(Theme.primaryText)
                        .lineLimit(1)
                    if let subtitle = banner.subtitle {
                        Text(subtitle)
                            .font(.system(size: Theme.TextSize.caption))
                            .foregroundStyle(Theme.secondaryText)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: 136, alignment: .trailing)
                .transition(.opacity)
            }
        case .focus:
            Text(focusTimer.snapshot.timeString)
                .font(.system(size: Theme.TextSize.body, weight: .semibold).monospacedDigit())
                .foregroundStyle(Theme.primaryText)
                .contentTransition(.numericText(countsDown: true))
                .animation(Motion.value(settings.motion), value: focusTimer.snapshot.timeString)
                .accessibilityLabel("Focus timer")
                .accessibilityValue(focusTimer.snapshot.timeString + " remaining")
                .transition(.opacity)
        case .meeting:
            if let meeting = meetings.meeting {
                VStack(alignment: .trailing, spacing: 0) {
                    Text(settings.preferences.showMeetingTitlesInPeek
                         ? meeting.title
                         : "Upcoming meeting")
                        .font(.system(size: Theme.TextSize.footnote, weight: .semibold))
                        .foregroundStyle(Theme.primaryText)
                        .lineLimit(1)
                    Text(meeting.relativeString())
                        .font(.system(size: Theme.TextSize.caption, weight: .medium))
                        .foregroundStyle(Theme.secondaryText)
                }
                .frame(maxWidth: 116, alignment: .trailing)
                .accessibilityElement(children: .combine)
                .transition(.opacity)
            }
        case .buddy:
            VStack(alignment: .trailing, spacing: 0) {
                Text("Break time")
                    .font(.system(size: Theme.TextSize.footnote, weight: .semibold))
                    .foregroundStyle(Theme.primaryText)
                Text(BuddyWidget.duration(Int(buddy.activeStretch / 60)))
                    .font(.system(size: Theme.TextSize.caption, weight: .medium).monospacedDigit())
                    .foregroundStyle(Theme.secondaryText)
            }
            .lineLimit(1)
            .frame(maxWidth: 96, alignment: .trailing)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Wellness buddy: time for a break")
            .accessibilityValue("At your Mac for \(BuddyWidget.duration(Int(buddy.activeStretch / 60)))")
            .transition(.opacity)
        case .live:
            if let activity = currentLive {
                VStack(alignment: .trailing, spacing: 0) {
                    Text(activity.title)
                        .font(.system(size: Theme.TextSize.body, weight: .semibold))
                        .foregroundStyle(Theme.primaryText)
                        .lineLimit(1)
                    if let subtitle = activity.subtitle {
                        Text(subtitle)
                            .font(.system(size: Theme.TextSize.caption))
                            .foregroundStyle(Theme.secondaryText)
                            .lineLimit(1)
                    } else if let progress = activity.progress {
                        Text("\(Int(progress * 100))%")
                            .font(.system(size: Theme.TextSize.caption, weight: .medium).monospacedDigit())
                            .foregroundStyle(accent)
                    }
                }
                .frame(maxWidth: 116, alignment: .trailing)
                .transition(.opacity)
            }
        case .agent:
            agentReadout
                .transition(.opacity)
        case .media:
            // Artwork and equaliser only. The title lives one hover away in the
            // expanded panel; putting it here too made the peek a wide slab of
            // text sitting over the menu bar all day.
            if let track = nowPlaying.nowPlaying {
                let mediaTint = settings.effectiveThemeStyle == .obsidian
                    ? ArtworkColor.ambientColor(for: track.artwork, fallback: accent)
                    : accent
                AudioBars(isAnimating: track.isPlaying, tint: mediaTint)
                    .transition(.opacity)
            }
        }
    }

    // MARK: Hardware controls

    /// Both halves emerge from behind the camera, so the HUD feels like the
    /// hardware surface extending rather than content appearing inside a pill.
    private var systemHUDLeadingTransition: AnyTransition {
        if reduceMotion { return .opacity }
        return .move(edge: .trailing).combined(with: .opacity)
    }

    private var systemHUDTrailingTransition: AnyTransition {
        if reduceMotion { return .opacity }
        return .move(edge: .leading).combined(with: .opacity)
    }

    private func systemHUDIcon(_ hud: SystemHUDPresentation) -> some View {
        let tint = systemHUDTint(hud)
        return HStack(spacing: 5) {
            ZStack {
                Circle()
                    .fill(tint.opacity(0.16))
                    .overlay(Circle().strokeBorder(tint.opacity(0.32), lineWidth: 0.7))
                Image(systemName: systemHUDSymbol(hud))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(tint)
                    .contentTransition(.symbolEffect(.replace))
            }
            .frame(width: 22, height: 22)
            .shadow(color: tint.opacity(0.32), radius: 5)

            Text(systemHUDShortTitle(hud))
                .font(.system(size: Theme.TextSize.caption, weight: .semibold))
                .foregroundStyle(Theme.secondaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func systemHUDMeter(_ hud: SystemHUDPresentation) -> some View {
        let tint = systemHUDTint(hud)
        if hud.showsLevelRail {
            HStack(spacing: 6) {
                SystemHUDLevelRail(
                    value: hud.isMuted ? 0 : hud.clampedLevel,
                    tint: tint
                )

                if hud.isMuted {
                    Text("MUTED")
                        .font(.system(size: Theme.TextSize.micro, weight: .bold))
                        .tracking(0.6)
                        .foregroundStyle(Theme.secondaryText)
                        .frame(width: 36, alignment: .trailing)
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: 1) {
                        Text("\(hud.percentage)")
                            .font(.system(size: Theme.TextSize.body, weight: .semibold).monospacedDigit())
                            .contentTransition(.numericText())
                        Text("%")
                            .font(.system(size: Theme.TextSize.micro, weight: .bold))
                            .foregroundStyle(Theme.secondaryText)
                    }
                    .foregroundStyle(hud.kind == .battery && hud.isActive ? tint : Theme.primaryText)
                    .frame(width: 36, alignment: .trailing)
                    .animation(Motion.hover, value: hud.percentage)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(systemHUDAccessibilityLabel(hud))
            .accessibilityValue(hud.isMuted ? "Muted" : "\(hud.percentage) percent")
        } else if hud.kind == .capsLock || hud.kind == .keepAwake || hud.kind == .microphone {
            let badgeText: String = {
                if hud.kind == .capsLock { return hud.isActive ? "ON" : "OFF" }
                if hud.kind == .microphone { return hud.isMuted ? "MUTED" : "LIVE" }
                return hud.isActive ? (hud.detail ?? "ON") : "OFF"
            }()
            let highlightActive = hud.kind == .microphone ? true : hud.isActive
            let tracking: CGFloat = (hud.kind == .capsLock || hud.kind == .microphone) ? 0.6 : 0.2
            let textColor: Color = highlightActive ? tint : Theme.tertiaryText
            let fillColor: Color = highlightActive ? tint.opacity(0.18) : Color.white.opacity(0.08)
            let strokeColor: Color = highlightActive ? tint.opacity(0.38) : Color.white.opacity(0.12)
            let shadowColor: Color = highlightActive ? tint.opacity(0.28) : .clear
            Text(badgeText)
                .font(.system(size: Theme.TextSize.caption, weight: .bold).monospacedDigit())
                .tracking(tracking)
                .foregroundStyle(textColor)
                .padding(.horizontal, 9)
                .padding(.vertical, 3.5)
                .background(Capsule(style: .continuous).fill(fillColor))
                .overlay(Capsule(style: .continuous).strokeBorder(strokeColor, lineWidth: 0.7))
                .shadow(color: shadowColor, radius: 4)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(systemHUDAccessibilityLabel(hud))
                .accessibilityValue(badgeText)
        } else {
            let status = systemHUDStatusLines(hud)
            VStack(alignment: .trailing, spacing: 0.5) {
                Text(status.title)
                    .font(.system(size: Theme.TextSize.footnote, weight: .semibold))
                    .foregroundStyle(Theme.primaryText)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Text(status.subtitle)
                    .font(.system(size: Theme.TextSize.caption, weight: .semibold))
                    .foregroundStyle(hud.isActive ? tint : Theme.tertiaryText)
                    .lineLimit(1)
            }
            .frame(maxWidth: 106, alignment: .trailing)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(status.title)
            .accessibilityValue(status.subtitle)
        }
    }

    private func systemHUDShortTitle(_ hud: SystemHUDPresentation) -> String {
        switch hud.kind {
        case .volume: return hud.isMuted ? "Muted" : "Volume"
        case .brightness: return "Brightness"
        case .keyboardBrightness: return "Keys"
        case .battery: return hud.detail ?? (hud.isActive ? "Charging" : "Battery")
        case .bluetooth: return "Bluetooth"
        case .focusMode: return "Focus"
        case .capsLock: return "Caps Lock"
        case .keepAwake: return "Keep Awake"
        case .microphone: return hud.detail ?? "Microphone"
        }
    }

    private func systemHUDStatusLines(_ hud: SystemHUDPresentation) -> (title: String, subtitle: String) {
        if let detail = hud.detail, detail.contains("\n") {
            let parts = detail.split(separator: "\n", maxSplits: 1).map(String.init)
            if parts.count == 2 {
                return (parts[0], parts[1])
            }
        }
        switch hud.kind {
        case .bluetooth:
            return (hud.detail ?? "Bluetooth", hud.isActive ? "Connected" : "Disconnected")
        case .focusMode:
            return (hud.detail ?? "Do Not Disturb", hud.isActive ? "On" : "Off")
        case .capsLock:
            return ("Caps Lock", hud.isActive ? "On" : "Off")
        case .keepAwake:
            return ("Keep Awake", hud.isActive ? (hud.detail ?? "On") : "Off")
        case .microphone:
            return (hud.detail ?? "Microphone", hud.isMuted ? "Muted" : "Live")
        case .volume, .brightness, .keyboardBrightness, .battery:
            return (systemHUDShortTitle(hud), "\(hud.percentage)%")
        }
    }

    private func systemHUDAccessibilityLabel(_ hud: SystemHUDPresentation) -> String {
        if let detail = hud.detail { return detail }
        switch hud.kind {
        case .volume: return "Volume"
        case .brightness: return "Display brightness"
        case .keyboardBrightness: return "Keyboard brightness"
        case .battery: return "Battery"
        case .bluetooth: return "Bluetooth"
        case .focusMode: return "Do Not Disturb"
        case .capsLock: return "Caps Lock"
        case .keepAwake: return "Keep Awake"
        case .microphone: return "Microphone"
        }
    }

    private func systemHUDSymbol(_ hud: SystemHUDPresentation) -> String {
        if let override = hud.symbolName, !override.isEmpty { return override }
        switch hud.kind {
        case .volume:
            if hud.isMuted || hud.clampedLevel == 0 { return "speaker.slash.fill" }
            if hud.clampedLevel < 0.34 { return "speaker.wave.1.fill" }
            if hud.clampedLevel < 0.67 { return "speaker.wave.2.fill" }
            return "speaker.wave.3.fill"
        case .brightness:
            return hud.clampedLevel < 0.35 ? "sun.min.fill" : "sun.max.fill"
        case .keyboardBrightness: return "keyboard.fill"
        case .battery:
            return hud.isActive ? "bolt.fill" : "battery.100percent"
        case .bluetooth:
            return "dot.radiowaves.left.and.right"
        case .focusMode:
            return hud.isActive ? "moon.fill" : "moon"
        case .capsLock:
            return hud.isActive ? "capslock.fill" : "capslock"
        case .keepAwake:
            return hud.isActive ? "cup.and.saucer.fill" : "cup.and.saucer"
        case .microphone:
            return hud.isMuted ? "mic.slash.fill" : "mic.fill"
        }
    }

    private func systemHUDTint(_ hud: SystemHUDPresentation) -> Color {
        Theme.systemHUDTint(for: hud)
    }

    /// Compact right-wing readout for working agents:
    /// - One agent: its elapsed timer (`Text(_:style: .timer)` so only the
    ///   digits redraw each second with zero view work), or amber `"Needs you"`.
    /// - Two or more agents: a single tidy line (`● 2 active` / `● 3 active`),
    ///   or amber `"Needs you"` if any agent is waiting on the user. Full
    ///   per-agent timelines stay cleanly organized inside the expanded overlay.
    @ViewBuilder
    private var agentReadout: some View {
        let agents = workingAgents
        if let waiting = agents.first(where: \.needsAttention) {
            Text("Needs you")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(Theme.attention)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .accessibilityLabel("\(waiting.kind.displayName) needs you")
                .accessibilityValue(waiting.status ?? "Waiting for your input")
        } else if agents.count == 1, let only = agents.first {
            Text(only.startedAt, style: .timer)
                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                .foregroundStyle(only.kind.tint)
                .lineLimit(1)
                .minimumScaleFactor(0.78)
                .accessibilityLabel(only.kind.displayName)
                .accessibilityValue("Working for \(only.elapsed().clockString)")
        } else if agents.count > 1 {
            let leadTint = agents.first?.kind.tint ?? accent
            let names = agents.map(\.kind.displayName).joined(separator: ", ")
            HStack(spacing: 4.5) {
                Circle()
                    .fill(leadTint)
                    .frame(width: 5, height: 5)
                    .shadow(color: leadTint.opacity(0.55), radius: 2.5)
                Text("\(agents.count) active")
                    .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                    .foregroundStyle(Theme.primaryText.opacity(0.92))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(agents.count) agents active")
            .accessibilityValue(names)
        }
    }
}

/// Overlapping circular logo medallions for 2+ concurrent agents (capped at 3).
/// Each medallion sits on a crisp black cutout circle so overlapping logos stay
/// tidy without competing animated rings.
private struct AgentLogoStack: View {
    let agents: [AgentActivity]

    private var shown: [AgentActivity] { Array(agents.prefix(3)) }

    var body: some View {
        HStack(spacing: -6) {
            ForEach(Array(shown.enumerated()), id: \.element.id) { index, agent in
                let rimColor = agent.needsAttention
                    ? Theme.attention
                    : agent.kind.tint.opacity(0.55)
                ZStack {
                    Circle()
                        .fill(Color.black)
                        .frame(width: 22.5, height: 22.5)
                    Circle()
                        .fill(Color(red: 0.08, green: 0.08, blue: 0.10))
                        .overlay(Circle().fill(agent.kind.tint.opacity(0.16)))
                        .overlay(
                            Circle().strokeBorder(
                                rimColor,
                                lineWidth: agent.needsAttention ? 1.15 : 0.85
                            )
                        )
                        .frame(width: 20, height: 20)
                    PixelMark(kind: agent.kind)
                        .frame(width: 12, height: 12)
                }
                .frame(width: 20, height: 20)
                .zIndex(Double(shown.count - index))
            }
        }
        .accessibilityHidden(true)
    }
}

/// A compact continuous rail with its own value animation. Keeping the fill
/// animation here means rapid hardware-key repeats glide to the next level
/// instead of replacing the whole peek or stepping visibly between samples.
private struct SystemHUDLevelRail: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let value: Double
    let tint: Color

    private let horizontalInset: CGFloat = 1.5

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Theme.trackFill)
                    .overlay(
                        Capsule().stroke(Theme.controlStroke, lineWidth: 0.5)
                    )

                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [tint.opacity(0.68), tint],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: fillWidth(in: contentWidth(proxy.size.width)))
                    .offset(x: horizontalInset)
                    .shadow(color: tint.opacity(0.22), radius: 2.5)

                if value > 0.01 {
                    Circle()
                        .fill(Color.white.opacity(0.92))
                        .frame(width: 5, height: 5)
                        .shadow(color: tint.opacity(0.4), radius: 2)
                        .offset(x: thumbOffset(in: proxy.size.width))
                }
            }
        }
        .frame(width: 60, height: 5)
        .animation(
            reduceMotion
                ? .linear(duration: 0.06)
                : .interactiveSpring(response: 0.18, dampingFraction: 0.9),
            value: value
        )
    }

    private func fillWidth(in width: CGFloat) -> CGFloat {
        let clamped = min(max(value, 0), 1)
        guard clamped > 0 else { return 0 }
        return max(width * clamped, 5)
    }

    private func contentWidth(_ width: CGFloat) -> CGFloat {
        max(width - horizontalInset * 2, 0)
    }

    private func thumbOffset(in width: CGFloat) -> CGFloat {
        let clamped = min(max(value, 0), 1)
        let content = contentWidth(width)
        return min(
            max(horizontalInset + content * clamped - 2.5, horizontalInset),
            width - horizontalInset - 5
        )
    }
}
