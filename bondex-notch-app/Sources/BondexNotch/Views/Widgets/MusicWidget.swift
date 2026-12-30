import SwiftUI

struct MusicWidget: View {

    @ObservedObject var environment: AppEnvironment
    @ObservedObject private var service: NowPlayingService
    @ObservedObject private var audio: AudioRoutingService
    @ObservedObject private var settings: SettingsStore
    @Environment(\.isRenderingOffscreen) private var isRenderingOffscreen
    @State private var scrubFraction: Double?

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
        VStack(spacing: 8) {
            HStack(alignment: .center, spacing: 10) {
                ArtworkView(image: track.artwork, cornerRadius: 9, tint: accent)
                    .frame(
                        width: track.source.isBrowser ? 92 : 56,
                        height: 56
                    )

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
                        sourceBadge(track)
                    }
                }
            }

            progress(track)

            HStack(spacing: 2) {
                if track.supportsTransport {
                    NotchButton(systemImage: "backward.fill", size: 11) {
                        service.previous()
                    }
                    .accessibilityLabel("Previous")

                    NotchButton(
                        systemImage: track.isPlaying ? "pause.fill" : "play.fill",
                        size: 12,
                        isProminent: true,
                        tint: accent
                    ) {
                        service.playPause()
                    }
                    .accessibilityLabel(track.isPlaying ? "Pause" : "Play")

                    NotchButton(systemImage: "forward.fill", size: 11) {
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
                            NotchTextButton("Enable controls", tint: accent) {
                                environment.notch.collapse()
                                environment.requestSettingsPage?(.widgets)
                            }
                            .help("Enable full playback controls and scrubbing in Settings › Widgets › Media")
                        }
                    }
                }

                Spacer()

                AudioBars(isAnimating: track.isPlaying, tint: accent)
                    .opacity(0.9)
            }
        }
        .notchCard(padding: 10)
    }

    private func subtitle(for track: NowPlaying) -> String {
        let parts = [track.artist, track.album].filter { !$0.isEmpty }
        return parts.isEmpty ? track.source.displayName : parts.joined(separator: " — ")
    }

    /// Names where the audio is coming from. With browsers in the mix there can
    /// be several plausible sources, so "Chrome" is genuinely useful information.
    @ViewBuilder
    private func sourceBadge(_ track: NowPlaying) -> some View {
        Text(track.source.displayName)
            .font(.system(size: Theme.TextSize.micro, weight: .semibold))
            .foregroundStyle(Theme.secondaryText)
            .padding(.horizontal, 5)
            .padding(.vertical, 1.5)
            .background(
                Capsule(style: .continuous).fill(Color.white.opacity(0.09))
            )
            .fixedSize()
    }

    @ViewBuilder
    private func progress(_ track: NowPlaying) -> some View {
        if track.isLive {
            HStack(spacing: 5) {
                Circle()
                    .fill(Color.red)
                    .frame(width: 5, height: 5)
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
                            tint: accent,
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
                            tint: accent,
                            height: 3
                        )
                    }
                    HStack {
                        Text(shownPosition.clockString)
                        Spacer()
                        Text(track.duration.clockString)
                    }
                    .font(.system(size: Theme.TextSize.caption, weight: .medium).monospacedDigit())
                    .foregroundStyle(scrubFraction != nil ? Theme.secondaryText : Theme.tertiaryText)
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
                    .fill(tint)
                    .frame(width: fillWidth, height: railHeight)

                if isInteractive {
                    Circle()
                        .fill(Color.white)
                        .frame(width: 9, height: 9)
                        .shadow(color: .black.opacity(0.45), radius: 2, y: 1)
                        .offset(x: min(max(width * clampedValue - 4.5, 0), width - 9))
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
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
