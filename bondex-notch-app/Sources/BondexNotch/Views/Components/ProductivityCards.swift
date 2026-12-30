import SwiftUI

struct FocusTimerCard: View {
    @ObservedObject private var timer: FocusTimerService
    @ObservedObject private var settings: SettingsStore

    init(environment: AppEnvironment) {
        self.timer = environment.focusTimer
        self.settings = environment.settings
    }

    private var accent: Color { settings.effectiveAccentColor }

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                ProgressRing(
                    value: timer.snapshot.isActive ? timer.snapshot.progress : 0,
                    tint: accent,
                    lineWidth: 2.5
                )
                Image(systemName: "timer")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(accent)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(timer.snapshot.isActive ? "Focus session" : "Focus timer")
                    .font(.system(size: Theme.TextSize.body, weight: .semibold))
                    .foregroundStyle(Theme.primaryText)
                Text(timer.snapshot.isActive
                     ? timer.snapshot.timeString
                     : "\(settings.preferences.defaultFocusMinutes) minutes")
                    .font(.system(size: Theme.TextSize.footnote, weight: .medium).monospacedDigit())
                    .foregroundStyle(Theme.secondaryText)
                    .contentTransition(.numericText(countsDown: true))
            }

            Spacer(minLength: 6)

            if timer.snapshot.isActive {
                NotchButton(
                    systemImage: timer.snapshot.isRunning ? "pause.fill" : "play.fill",
                    size: 10,
                    isProminent: true,
                    tint: accent
                ) {
                    timer.snapshot.isRunning ? timer.pause() : timer.resume()
                }
                .accessibilityLabel(timer.snapshot.isRunning ? "Pause focus timer" : "Resume focus timer")

                NotchButton(systemImage: "xmark", size: 9, tint: Theme.secondaryText) {
                    timer.cancel()
                }
                .accessibilityLabel("Cancel focus timer")
            } else {
                Button("Start") {
                    timer.start(minutes: settings.preferences.defaultFocusMinutes)
                }
                .buttonStyle(.borderedProminent)
                .tint(accent)
                .controlSize(.small)
                .accessibilityHint("Starts a focus countdown")
            }
        }
        .notchCard(padding: Theme.compactCardPadding, tint: timer.snapshot.isActive ? accent : nil)
        .accessibilityElement(children: .contain)
    }
}

struct UpcomingMeetingCard: View {
    @ObservedObject var environment: AppEnvironment
    @ObservedObject private var meetings: UpcomingMeetingService
    @ObservedObject private var settings: SettingsStore
    @State private var isAgendaExpanded = false

    init(environment: AppEnvironment) {
        self.environment = environment
        self.meetings = environment.meetings
        self.settings = environment.settings
    }

    private var accent: Color { settings.effectiveAccentColor }

    private var primaryMeeting: UpcomingMeeting? {
        if let next = meetings.meeting, next.isRelevantToHome() { return next }
        return meetings.upcomingToday.first
    }

    private var isImminent: Bool {
        meetings.meeting?.isRelevantToHome() == true
    }

    private var additionalToday: [UpcomingMeeting] {
        guard let primary = primaryMeeting else { return [] }
        return Array(meetings.upcomingToday.filter { $0.id != primary.id }.prefix(4))
    }

    var body: some View {
        if let meeting = primaryMeeting {
            VStack(spacing: 7) {
                HStack(spacing: 10) {
                    Image(systemName: "calendar.badge.clock")
                        .font(.system(size: isImminent ? 13 : 11, weight: .semibold))
                        .foregroundStyle(calendarColor(for: meeting))
                        .frame(width: isImminent ? 30 : 24, height: isImminent ? 30 : 24)
                        .background(Color.white.opacity(0.06), in: Circle())

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 5) {
                            Text(meeting.title)
                                .font(.system(size: Theme.TextSize.body, weight: .semibold))
                                .foregroundStyle(Theme.primaryText)
                                .lineLimit(1)
                            if let calendarTitle = meeting.calendarTitle, !calendarTitle.isEmpty, isImminent {
                                Text(calendarTitle)
                                    .font(.system(size: Theme.TextSize.micro, weight: .medium))
                                    .foregroundStyle(Theme.tertiaryText)
                                    .lineLimit(1)
                            }
                        }
                        Text(isImminent
                             ? "\(meeting.relativeString()) · \(meeting.startTimeString)"
                             : "Today at \(meeting.startTimeString)")
                            .font(.system(size: Theme.TextSize.footnote, weight: .medium))
                            .foregroundStyle(Theme.secondaryText)
                    }

                    Spacer(minLength: 6)

                    if !additionalToday.isEmpty {
                        Button {
                            withAnimation(Motion.content(settings.motion)) {
                                isAgendaExpanded.toggle()
                            }
                        } label: {
                            HStack(spacing: 3) {
                                Text("+\(additionalToday.count)")
                                Image(systemName: isAgendaExpanded ? "chevron.up" : "chevron.down")
                                    .font(.system(size: 7.5, weight: .bold))
                            }
                            .font(.system(size: Theme.TextSize.caption, weight: .semibold))
                            .foregroundStyle(Theme.secondaryText)
                            .padding(.horizontal, 7)
                            .frame(height: 22)
                            .background(Capsule().fill(Color.white.opacity(0.08)))
                            .overlay(Capsule().strokeBorder(Color.white.opacity(0.10), lineWidth: 0.6))
                            .contentShape(Capsule())
                        }
                        .buttonStyle(NotchTileButtonStyle(pressedScale: 0.94))
                        .help(isAgendaExpanded ? "Hide rest of today's agenda" : "Show rest of today's agenda")
                        .accessibilityLabel(isAgendaExpanded ? "Hide today's agenda" : "Show \(additionalToday.count) more meetings today")
                    }

                    if meeting.joinURL != nil {
                        NotchButton(
                            systemImage: "video.fill",
                            size: 9,
                            tint: Theme.secondaryText
                        ) {
                            withAnimation(Motion.content(settings.motion)) {
                                environment.cameraMirror.present()
                            }
                        }
                        .help("Check camera mirror before joining")
                        .accessibilityLabel("Open camera mirror")

                        Button("Join") { meetings.join(meeting) }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                            .accessibilityHint("Opens the meeting link")
                    }
                }

                if isAgendaExpanded && !additionalToday.isEmpty {
                    Rectangle()
                        .fill(Theme.hairline)
                        .frame(height: 1)

                    VStack(spacing: 5) {
                        ForEach(additionalToday) { item in
                            agendaRow(item)
                        }
                    }
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .notchCard(padding: Theme.compactCardPadding, tint: isImminent ? calendarColor(for: meeting) : nil)
            .accessibilityElement(children: .contain)
        }
    }

    private func agendaRow(_ item: UpcomingMeeting) -> some View {
        HStack(spacing: 8) {
            Circle()
                .fill(calendarColor(for: item))
                .frame(width: 6, height: 6)

            Text(item.startTimeString)
                .font(.system(size: Theme.TextSize.caption, weight: .medium).monospacedDigit())
                .foregroundStyle(Theme.tertiaryText)
                .frame(width: 54, alignment: .leading)

            Text(item.title)
                .font(.system(size: Theme.TextSize.footnote, weight: .medium))
                .foregroundStyle(Theme.primaryText)
                .lineLimit(1)
                .truncationMode(.tail)

            Spacer(minLength: 4)

            if item.joinURL != nil {
                Button {
                    meetings.join(item)
                } label: {
                    Image(systemName: "video.fill")
                        .font(.system(size: 8.5, weight: .semibold))
                        .foregroundStyle(accent)
                        .frame(width: 22, height: 20)
                        .background(Capsule().fill(accent.opacity(0.14)))
                }
                .buttonStyle(.plain)
                .help("Join \(item.title)")
                .accessibilityLabel("Join \(item.title)")
            }
        }
    }

    private func calendarColor(for meeting: UpcomingMeeting) -> Color {
        if let hex = meeting.calendarColorHex, let color = Color(hexRGB: hex) {
            return color
        }
        return Color(red: 0.29, green: 0.62, blue: 0.98)
    }
}

/// Home's idle form of the focus timer: one compact control instead of a card.
///
/// An idle timer used to be the first card on Home, so "Focus timer · 25
/// minutes · Start" sat above agents and playback for everyone, including
/// people who never use it. The card now appears only while a session runs,
/// and starting one is this small button at the foot of the tab.
struct FocusStartChip: View {
    @ObservedObject private var timer: FocusTimerService
    @ObservedObject private var settings: SettingsStore
    @State private var isHovering = false

    init(environment: AppEnvironment) {
        self.timer = environment.focusTimer
        self.settings = environment.settings
    }

    private var accent: Color { settings.effectiveAccentColor }

    var body: some View {
        Button {
            timer.start(minutes: settings.preferences.defaultFocusMinutes)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "timer")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(accent)
                Text("Focus")
                    .font(.system(size: Theme.TextSize.caption, weight: .semibold))
                    .foregroundStyle(Theme.primaryText)
                Text("\(settings.preferences.defaultFocusMinutes) min")
                    .font(.system(size: Theme.TextSize.caption, weight: .medium).monospacedDigit())
                    .foregroundStyle(Theme.tertiaryText)
            }
            .padding(.horizontal, 9)
            .frame(height: 24)
            .background(
                Capsule(style: .continuous)
                    .fill(Color.white.opacity(isHovering ? 0.12 : 0.06))
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [Color.white.opacity(isHovering ? 0.22 : 0.12), Color.white.opacity(0.05)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.7
                    )
            )
            .contentShape(Capsule())
        }
        .buttonStyle(NotchTileButtonStyle(pressedScale: 0.95))
        .onHover { isHovering = $0 }
        .animation(Motion.hover, value: isHovering)
        .help("Start a \(settings.preferences.defaultFocusMinutes)-minute focus session")
        .accessibilityLabel("Start focus timer")
        .accessibilityValue("\(settings.preferences.defaultFocusMinutes) minutes")
    }
}

/// Compact Keep Awake (display sleep prevention) toggle chip at the foot of Home.
/// Click toggles indefinitely; right-click selects timed durations.
struct KeepAwakeChip: View {
    @ObservedObject private var environment: AppEnvironment
    @ObservedObject private var keepAwake: KeepAwakeService
    @State private var isHovering = false

    init(environment: AppEnvironment) {
        self.environment = environment
        self.keepAwake = environment.keepAwake
    }

    private var activeTint: Color { Theme.attention }

    var body: some View {
        Button {
            _ = environment.toggleKeepAwake()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: keepAwake.isActive ? "cup.and.saucer.fill" : "cup.and.saucer")
                    .font(.system(size: 9, weight: .semibold))
                    .contentTransition(.symbolEffect(.replace))
                    .foregroundStyle(keepAwake.isActive ? activeTint : Theme.secondaryText)
                Text("Awake")
                    .font(.system(size: Theme.TextSize.caption, weight: .semibold))
                    .foregroundStyle(Theme.primaryText)
                if keepAwake.isActive {
                    TimelineView(.periodic(from: .now, by: 30)) { timeline in
                        Text(keepAwake.statusLabel(at: timeline.date))
                            .font(.system(size: Theme.TextSize.caption, weight: .medium).monospacedDigit())
                            .foregroundStyle(activeTint)
                    }
                    .transition(.opacity.combined(with: .scale(scale: 0.9)))
                }
            }
            .padding(.horizontal, 9)
            .frame(height: 24)
            .background(
                Capsule(style: .continuous)
                    .fill(
                        keepAwake.isActive
                            ? activeTint.opacity(isHovering ? 0.22 : 0.15)
                            : Color.white.opacity(isHovering ? 0.12 : 0.06)
                    )
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(
                        keepAwake.isActive
                            ? activeTint.opacity(isHovering ? 0.48 : 0.34)
                            : Color.white.opacity(isHovering ? 0.18 : 0.09),
                        lineWidth: 0.7
                    )
            )
            .shadow(color: keepAwake.isActive ? activeTint.opacity(0.22) : .clear, radius: 6)
            .contentShape(Capsule())
        }
        .buttonStyle(NotchTileButtonStyle(pressedScale: 0.95))
        .onHover { isHovering = $0 }
        .animation(Motion.hover, value: isHovering)
        .animation(Motion.content(.standard), value: keepAwake.isActive)
        .contextMenu {
            if keepAwake.isActive {
                Button("Turn Off") { keepAwake.disable() }
                Divider()
            }
            ForEach(KeepAwakeDuration.allCases) { preset in
                Button("Keep Awake: \(preset.title)") {
                    _ = keepAwake.enable(duration: preset.seconds)
                }
            }
        }
        .help(keepAwake.isActive
              ? "Keep Awake is on — click to turn off, or right-click for a timer"
              : "Keep display awake — click to toggle, or right-click for a timer")
        .accessibilityLabel("Keep Awake")
        .accessibilityValue(keepAwake.isActive ? keepAwake.statusLabel() : "Off")
    }
}
