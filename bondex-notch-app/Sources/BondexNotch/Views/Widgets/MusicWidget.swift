import SwiftUI

struct MusicWidget: View {

    @ObservedObject var environment: AppEnvironment
    @ObservedObject private var service: NowPlayingService
    @ObservedObject private var audio: AudioRoutingService
    @ObservedObject private var settings: SettingsStore
    @Environment(\.isRenderingOffscreen) private var isRenderingOffscreen
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var scrubFraction: Double?
    @State private var showRemainingTime = false

    init(environment: AppEnvironment) {
        self.environment = environment
        self.service = environment.nowPlaying
        self.audio = environment.audioRouting
        self.settings = environment.settings
    }

    private var accent: Color { settings.effectiveAccentColor }

    var body: some View {
        VStack(spacing: 8) {
            if let track = service.nowPlaying {
                player(track)
            } else if service.automationDenied {
                EmptyStateView(
                    systemImage: "hand.raised.fill",
                    title: "Automation access needed",
                    subtitle: "System Settings › Privacy & Security › Automation,\nthen enable the players you use for Bondex Notch."
                )
            } else if let browser = service.blockedBrowser {
                // The one thing the user has to do by hand for web media to appear.
                // Saying nothing here is what "YouTube shows nothing" feels like,
                // and explaining without a way to act on it is barely better.
                BrowserAccessFixView(
                    nowPlaying: service,
                    browser: browser,
                    accent: accent,
                    onOpenExtensionSetup: {
                        environment.notch.collapse()
                        environment.requestSettingsPage?(.widgets)
                    }
                )
            } else {
                EmptyStateView(
                    systemImage: "music.note",
                    title: "Nothing playing",
                    subtitle: "Start something in Music, Spotify, or a browser tab."
                )
            }

            if !audio.devices.isEmpty {
                AudioOutputStrip(audio: audio, accent: accent)
                    .notchCard(padding: Theme.compactCardPadding)
            }
        }
    }

    private func player(_ track: NowPlaying) -> some View {
        let mediaTint = ArtworkColor.ambientColor(for: track.artwork, fallback: accent)
        return VStack(spacing: 9) {
            HStack(alignment: .center, spacing: 11) {
                Button {
                    if service.activateSourceApp() {
                        environment.notch.collapse()
                    }
                } label: {
                    ArtworkView(image: track.artwork, cornerRadius: 9, tint: mediaTint)
                        .id(track.trackKey)
                        .transition(.opacity.combined(with: .scale(scale: 0.94)))
                        .frame(
                            width: track.source.isBrowser ? 94 : 58,
                            height: 58
                        )
                        .shadow(
                            color: mediaTint.opacity(track.isPlaying ? 0.44 : 0.14),
                            radius: track.isPlaying ? 14 : 6,
                            y: track.isPlaying ? 5 : 2
                        )
                        .scaleEffect(track.isPlaying || reduceMotion ? 1.0 : 0.91)
                        .animation(Motion.interactive, value: track.isPlaying)
                        .animation(Motion.content(settings.motion), value: track.trackKey)
                }
                .buttonStyle(NotchTileButtonStyle(pressedScale: 0.95))
                .help("Open \(track.source.displayName)")
                .accessibilityLabel("Open \(track.source.displayName)")

                VStack(alignment: .leading, spacing: 5) {
                    Text(track.title.isEmpty ? "Unknown Track" : track.title)
                        .font(.system(size: Theme.TextSize.title, weight: .semibold))
                        .foregroundStyle(Theme.primaryText)
                        .lineLimit(2)
                        .truncationMode(.tail)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    HStack(spacing: 6) {
                        Text(subtitle(for: track))
                            .font(.system(size: Theme.TextSize.body))
                            .foregroundStyle(Theme.secondaryText)
                            .lineLimit(1)
                        sourceBadge(track, tint: mediaTint)
                    }
                }
            }

            progress(track, tint: mediaTint)

            HStack(spacing: 4) {
                if track.supportsTransport {
                    NotchButton(systemImage: "backward.fill", size: 11) {
                        Haptics.tap()
                        service.previous()
                    }
                    .accessibilityLabel("Previous")

                    NotchButton(
                        systemImage: track.isPlaying ? "pause.fill" : "play.fill",
                        size: 12,
                        isProminent: true,
                        tint: mediaTint
                    ) {
                        Haptics.tap()
                        service.playPause()
                    }
                    .accessibilityLabel(track.isPlaying ? "Pause" : "Play")

                    NotchButton(systemImage: "forward.fill", size: 11) {
                        Haptics.tap()
                        service.next()
                    }
                    .accessibilityLabel("Next")
                } else {
                    HStack(spacing: 6) {
                        Text("Playing in \(track.source.displayName)")
                            .font(.system(size: Theme.TextSize.footnote))
                            .foregroundStyle(Theme.tertiaryText)
                            .lineLimit(1)
                        if service.blockedBrowser == track.source,
                           track.source.mediaAccessFix != nil || track.source.supportsCompanionExtension {
                            NotchTextButton("Enable controls", tint: mediaTint) {
                                environment.notch.collapse()
                                environment.requestSettingsPage?(.widgets)
                            }
                            .help("Enable full playback controls and scrubbing in Settings › Widgets › Media")
                        }
                    }
                }

                Spacer()

                AudioBars(isAnimating: track.isPlaying, tint: mediaTint)
                    .opacity(0.95)
            }
        }
        .notchMediaCard(padding: 11, artwork: track.artwork, tint: mediaTint)
        .animation(Motion.ambient, value: track.trackKey)
    }

    private func subtitle(for track: NowPlaying) -> String {
        let parts = [track.artist, track.album].filter { !$0.isEmpty }
        return parts.isEmpty ? track.source.displayName : parts.joined(separator: " — ")
    }

    /// Names where the audio is coming from. Clicking activates the player or
    /// browser directly so jumping back to a tab or playlist takes one tap.
    @ViewBuilder
    private func sourceBadge(_ track: NowPlaying, tint: Color) -> some View {
        Button {
            if service.activateSourceApp() {
                environment.notch.collapse()
            }
        } label: {
            Text(track.source.displayName)
                .font(.system(size: Theme.TextSize.micro, weight: .semibold))
                .foregroundStyle(Theme.secondaryText)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(
                    Capsule(style: .continuous).fill(tint.opacity(0.14))
                )
                .overlay(
                    Capsule(style: .continuous).strokeBorder(tint.opacity(0.24), lineWidth: 0.6)
                )
                .fixedSize()
        }
        .buttonStyle(NotchTileButtonStyle(pressedScale: 0.94))
        .help("Switch to \(track.source.displayName)")
        .accessibilityLabel("Open \(track.source.displayName)")
    }

    @ViewBuilder
    private func progress(_ track: NowPlaying, tint: Color) -> some View {
        if track.isLive {
            HStack(spacing: 5) {
                Circle()
                    .fill(Color.red)
                    .frame(width: 5, height: 5)
                    .shadow(color: Color.red.opacity(0.6), radius: 3)
                Text("Live")
                    .font(.system(size: Theme.TextSize.caption, weight: .semibold))
                    .foregroundStyle(Theme.secondaryText)
                Spacer()
            }
            .frame(height: 16)
        } else {
            // Playback is polled once a second, so the position is advanced from
            // the sample's timestamp instead of being stepped. A 15Hz timeline
            // recomputing the real position beats animating between one-second
            // jumps: it stays correct through a seek, and it costs nothing while
            // paused because the schedule stops.
            TimelineView(
                .animation(
                    minimumInterval: 1.0 / 15.0,
                    paused: !track.isPlaying || scrubFraction != nil
                )
            ) { timeline in
                let livePosition = track.position(at: timeline.date)
                let shownPosition = scrubFraction.map { $0 * track.duration } ?? livePosition
                let progressValue = track.duration > 0 ? shownPosition / track.duration : 0
                VStack(spacing: 3) {
                    if track.supportsTransport && !isRenderingOffscreen {
                        ScrubBar(
                            value: progressValue,
                            tint: tint,
                            scrubFraction: $scrubFraction,
                            onCommit: { fraction in
                                service.seek(to: fraction * track.duration)
                            },
                            onStep: { deltaSeconds in
                                service.seek(to: livePosition + deltaSeconds)
                            }
                        )
                        .accessibilityLabel("Playback position")
                        .accessibilityValue("\(shownPosition.clockString) of \(track.duration.clockString)")
                    } else {
                        MeterBar(
                            value: progressValue,
                            tint: tint,
                            height: 3
                        )
                    }
                    HStack {
                        Text(shownPosition.clockString)
                            .contentTransition(.numericText())
                        Spacer()
                        Button {
                            Haptics.alignment()
                            showRemainingTime.toggle()
                        } label: {
                            let remaining = max(track.duration - shownPosition, 0)
                            Text(showRemainingTime ? "-\(remaining.clockString)" : track.duration.clockString)
                                .contentTransition(.numericText())
                        }
                        .buttonStyle(.plain)
                        .help(showRemainingTime ? "Show total duration" : "Show time remaining")
                    }
                    .font(.system(size: Theme.TextSize.caption, weight: .medium).monospacedDigit())
                    .foregroundStyle(scrubFraction != nil ? Theme.primaryText : Theme.tertiaryText)
                }
            }
            .onChange(of: track.trackKey) { _, _ in
                scrubFraction = nil
            }
        }
    }
}

/// Interactive progress rail for MusicWidget: stays thin at rest and swells
/// slightly with a thumb when hovered or scrubbed.
private struct ScrubBar: View {
    let value: Double
    let tint: Color
    @Binding var scrubFraction: Double?
    let onCommit: (Double) -> Void
    let onStep: (TimeInterval) -> Void

    @State private var isHovering = false

    private var isInteractive: Bool { isHovering || scrubFraction != nil }
    private var clampedValue: Double { min(max(value, 0), 1) }

    var body: some View {
        GeometryReader { proxy in
            let width = max(proxy.size.width, 1)
            let fillWidth = max(width * clampedValue, clampedValue > 0 ? 3 : 0)
            let railHeight: CGFloat = isInteractive ? 5 : 3

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(isInteractive ? 0.16 : 0.12))
                    .frame(height: railHeight)

                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [tint.opacity(0.72), tint],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: fillWidth, height: railHeight)
                    .shadow(color: tint.opacity(isInteractive ? 0.45 : 0.22), radius: isInteractive ? 5 : 2)

                if isInteractive {
                    Circle()
                        .fill(Color.white)
                        .frame(width: 10, height: 10)
                        .shadow(color: tint.opacity(0.45), radius: 4, y: 1)
                        .offset(x: min(max(width * clampedValue - 5, 0), width - 10))
                        .transition(.scale(scale: 0.5).combined(with: .opacity))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        scrubFraction = min(max(gesture.location.x / width, 0), 1)
                    }
                    .onEnded { gesture in
                        let target = min(max(gesture.location.x / width, 0), 1)
                        scrubFraction = nil
                        onCommit(target)
                    }
            )
        }
        .frame(height: 12)
        .onHover { isHovering = $0 }
        .animation(Motion.hover, value: isInteractive)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: onStep(10)
            case .decrement: onStep(-10)
            @unknown default: break
            }
        }
    }
}
