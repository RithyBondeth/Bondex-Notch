import SwiftUI

/// Compact inline system volume control and audio output device picker.
/// Shared by the Music and System widgets so switching between AirPods,
/// speakers, and external DACs is always one click away.
struct AudioOutputStrip: View {
    @ObservedObject var audio: AudioRoutingService
    let accent: Color

    @State private var dragVolume: Double?
    @State private var isHoveringSlider = false
    @State private var isHoveringPicker = false

    private var displayedVolume: Double {
        if audio.isMuted && dragVolume == nil { return 0 }
        return dragVolume ?? audio.volume
    }

    private var speakerSymbol: String {
        if audio.isMuted || displayedVolume <= 0.001 { return "speaker.slash.fill" }
        if displayedVolume < 0.34 { return "speaker.wave.1.fill" }
        if displayedVolume < 0.67 { return "speaker.wave.2.fill" }
        return "speaker.wave.3.fill"
    }

    var body: some View {
        HStack(spacing: 8) {
            Button {
                audio.toggleMute()
            } label: {
                Image(systemName: speakerSymbol)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(audio.isMuted ? Theme.tertiaryText : Theme.secondaryText)
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(Color.white.opacity(0.06)))
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .disabled(!audio.canSetMute && !audio.canSetVolume)
            .accessibilityLabel(audio.isMuted ? "Unmute audio" : "Mute audio")
            .help(audio.isMuted ? "Unmute" : "Mute")

            if audio.canSetVolume {
                volumeSlider
            } else {
                Text("Fixed volume")
                    .font(.system(size: Theme.TextSize.caption, weight: .medium))
                    .foregroundStyle(Theme.tertiaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            if !audio.devices.isEmpty {
                outputDevicePicker
            }
        }
    }

    private var volumeSlider: some View {
        let interactive = isHoveringSlider || dragVolume != nil
        let clamped = min(max(displayedVolume, 0), 1)
        return GeometryReader { proxy in
            let width = max(proxy.size.width, 1)
            let fillWidth = max(width * clamped, clamped > 0 ? 3 : 0)
            let railHeight: CGFloat = interactive ? 5 : 3

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(interactive ? 0.16 : 0.12))
                    .frame(height: railHeight)

                Capsule()
                    .fill(audio.isMuted && dragVolume == nil ? Theme.tertiaryText : accent)
                    .frame(width: fillWidth, height: railHeight)

                if interactive {
                    Circle()
                        .fill(Color.white)
                        .frame(width: 9, height: 9)
                        .shadow(color: .black.opacity(0.45), radius: 2, y: 1)
                        .offset(x: min(max(width * clamped - 4.5, 0), width - 9))
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        let next = min(max(gesture.location.x / width, 0), 1)
                        dragVolume = next
                        audio.setVolume(next)
                    }
                    .onEnded { gesture in
                        let next = min(max(gesture.location.x / width, 0), 1)
                        dragVolume = nil
                        audio.setVolume(next)
                    }
            )
        }
        .frame(height: 16)
        .onHover { isHoveringSlider = $0 }
        .animation(Motion.hover, value: interactive)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Output volume")
        .accessibilityValue(audio.isMuted ? "Muted" : "\(Int((clamped * 100).rounded())) percent")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: audio.setVolume(audio.volume + 0.0625)
            case .decrement: audio.setVolume(audio.volume - 0.0625)
            @unknown default: break
            }
        }
    }

    private var outputDevicePicker: some View {
        let current = audio.currentDevice
        return Menu {
            ForEach(audio.devices) { device in
                Button {
                    audio.selectDevice(device.id)
                } label: {
                    if device.isDefault {
                        Label(device.name, systemImage: "checkmark")
                    } else {
                        Label(device.name, systemImage: device.systemImage)
                    }
                }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: current?.systemImage ?? "speaker.wave.2.fill")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(accent)
                Text(current?.name ?? "Output")
                    .font(.system(size: Theme.TextSize.caption, weight: .semibold))
                    .foregroundStyle(Theme.primaryText)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: 112, alignment: .leading)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 7.5, weight: .semibold))
                    .foregroundStyle(Theme.tertiaryText)
            }
            .padding(.horizontal, 8)
            .frame(height: 22)
            .background(
                Capsule(style: .continuous)
                    .fill(Color.white.opacity(isHoveringPicker ? 0.12 : 0.065))
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.7)
            )
            .contentShape(Capsule())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .onHover { isHoveringPicker = $0 }
        .animation(Motion.hover, value: isHoveringPicker)
        .help("Switch audio output device")
        .accessibilityLabel("Audio output")
        .accessibilityValue(current?.name ?? "Unknown")
    }
}
