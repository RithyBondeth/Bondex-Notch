import SwiftUI

/// Compact inline system volume control and expandable audio output device
/// picker. Shared by the Music and System widgets so switching between AirPods,
/// speakers, and external DACs is always one click away without native popup
/// menus fighting the nonactivating notch panel.
struct AudioOutputStrip: View {
    @ObservedObject var audio: AudioRoutingService
    let accent: Color
    /// Optional fixed width for the device picker capsule so stacked output and
    /// input strips align their sliders and percentage labels in one crisp column.
    var pickerWidth: CGFloat? = nil

    @Environment(\.isRenderingOffscreen) private var isRenderingOffscreen
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dragVolume: Double?
    @State private var lastDetentEdge: Int?
    @State private var isHoveringSlider = false
    @State private var isScrollingSlider = false
    @State private var isHoveringPicker = false
    @State private var isShowingOutputs = false

    private var displayedVolume: Double {
        if audio.isMuted && dragVolume == nil { return 0 }
        return dragVolume ?? audio.volume
    }

    private var volumePercentage: Int {
        Int((min(max(displayedVolume, 0), 1) * 100).rounded())
    }

    private var isSliderInteractive: Bool {
        isHoveringSlider || dragVolume != nil || isScrollingSlider
    }

    private var speakerSymbol: String {
        if audio.isMuted || displayedVolume <= 0.001 { return "speaker.slash.fill" }
        if displayedVolume < 0.34 { return "speaker.wave.1.fill" }
        if displayedVolume < 0.67 { return "speaker.wave.2.fill" }
        return "speaker.wave.3.fill"
    }

    var body: some View {
        VStack(spacing: 7) {
            HStack(spacing: 8) {
                Button {
                    Haptics.alignment()
                    audio.toggleMute()
                } label: {
                    Image(systemName: speakerSymbol)
                        .font(.system(size: 10, weight: .semibold))
                        .contentTransition(.symbolEffect(.replace))
                        .foregroundStyle(audio.isMuted ? Theme.tertiaryText : Theme.secondaryText)
                        .frame(width: 22, height: 22)
                        .background(Circle().fill(Color.white.opacity(0.06)))
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.08), lineWidth: 0.6))
                        .contentShape(Circle())
                }
                .buttonStyle(NotchPressButtonStyle())
                .disabled(!audio.canSetMute && !audio.canSetVolume)
                .accessibilityLabel(audio.isMuted ? "Unmute audio" : "Mute audio")
                .help(audio.isMuted ? "Unmute" : "Mute")

                if audio.canSetVolume {
                    volumeSlider

                    Text(audio.isMuted && dragVolume == nil ? "Muted" : "\(volumePercentage)%")
                        .font(.system(size: Theme.TextSize.caption, weight: .semibold).monospacedDigit())
                        .foregroundStyle(isSliderInteractive ? accent : Theme.tertiaryText)
                        .contentTransition(.numericText())
                        .frame(width: 36, alignment: .trailing)
                        .animation(Motion.hover, value: volumePercentage)
                        .animation(Motion.hover, value: isSliderInteractive)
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

            if isShowingOutputs && !audio.devices.isEmpty {
                outputDeviceList
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(Motion.content(.standard), value: isShowingOutputs)
    }

    private var volumeSlider: some View {
        let interactive = isSliderInteractive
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
                    .fill(
                        audio.isMuted && dragVolume == nil
                            ? AnyShapeStyle(Theme.tertiaryText)
                            : AnyShapeStyle(LinearGradient(
                                colors: [accent.opacity(0.72), accent],
                                startPoint: .leading,
                                endPoint: .trailing
                            ))
                    )
                    .frame(width: fillWidth, height: railHeight)
                    .shadow(
                        color: (audio.isMuted && dragVolume == nil) ? .clear : accent.opacity(interactive ? 0.42 : 0.18),
                        radius: interactive ? 4 : 2
                    )

                if interactive {
                    Circle()
                        .fill(Color.white)
                        .frame(width: 10, height: 10)
                        .shadow(color: accent.opacity(0.45), radius: 3, y: 1)
                        .offset(x: min(max(width * clamped - 5, 0), width - 10))
                        .transition(.scale(scale: 0.5).combined(with: .opacity))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        let next = min(max(gesture.location.x / width, 0), 1)
                        let edge: Int? = next <= 0.001 ? 0 : (next >= 0.999 ? 1 : nil)
                        if let edge, edge != lastDetentEdge {
                            Haptics.alignment()
                        }
                        lastDetentEdge = edge
                        dragVolume = next
                        audio.setVolume(next)
                    }
                    .onEnded { gesture in
                        let next = min(max(gesture.location.x / width, 0), 1)
                        lastDetentEdge = nil
                        dragVolume = nil
                        audio.setVolume(next)
                    }
            )
            .overlay {
                if !isRenderingOffscreen {
                    SliderScrollOverlay(
                        value: clamped,
                        isEnabled: audio.canSetVolume,
                        onScrollValue: { next in
                            audio.setVolume(next)
                        },
                        onScrollingChanged: { scrolling in
                            isScrollingSlider = scrolling
                        }
                    )
                }
            }
            // Ease external changes (volume keys / Control Center) without adding
            // lag while dragging or scrolling directly on the bar.
            .animation(
                (dragVolume != nil || isScrollingSlider || reduceMotion)
                    ? nil
                    : .easeOut(duration: 0.18),
                value: clamped
            )
        }
        .frame(height: 16)
        .onHover { isHoveringSlider = $0 }
        .animation(Motion.hover, value: interactive)
        .help("Drag or scroll to adjust volume")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Output volume")
        .accessibilityValue(audio.isMuted ? "Muted" : "\(volumePercentage) percent")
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
        return Button {
            isShowingOutputs.toggle()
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
                    .frame(
                        maxWidth: pickerWidth != nil ? .infinity : 112,
                        alignment: .leading
                    )
                Image(systemName: "chevron.down")
                    .font(.system(size: 7.5, weight: .semibold))
                    .foregroundStyle(isShowingOutputs ? accent : Theme.tertiaryText)
                    .rotationEffect(.degrees(isShowingOutputs ? 180 : 0))
            }
            .padding(.horizontal, 8)
            .frame(width: pickerWidth, height: 22)
            .background(
                Capsule(style: .continuous)
                    .fill(
                        isShowingOutputs
                            ? accent.opacity(0.16)
                            : Color.white.opacity(isHoveringPicker ? 0.12 : 0.065)
                    )
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(
                        isShowingOutputs ? accent.opacity(0.35) : Color.white.opacity(0.08),
                        lineWidth: 0.7
                    )
            )
            .contentShape(Capsule())
        }
        .buttonStyle(NotchPressButtonStyle(pressedScale: 0.95))
        .fixedSize(horizontal: pickerWidth == nil, vertical: true)
        .onHover { isHoveringPicker = $0 }
        .animation(Motion.hover, value: isHoveringPicker)
        .help("Switch audio output device")
        .accessibilityLabel("Audio output")
        .accessibilityValue(current?.name ?? "Unknown")
    }

    private var outputDeviceList: some View {
        VStack(spacing: 3) {
            ForEach(audio.devices) { device in
                AudioOutputDeviceRow(device: device, accent: accent) {
                    audio.selectDevice(device.id)
                    isShowingOutputs = false
                }
            }
        }
        .padding(.top, 2)
    }
}

private struct AudioOutputDeviceRow: View {
    let device: AudioOutputDevice
    let accent: Color
    let onSelect: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 7) {
                Image(systemName: device.systemImage)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(device.isDefault ? accent : Theme.secondaryText)
                    .frame(width: 18, height: 18)
                    .background(
                        Circle().fill(
                            device.isDefault ? accent.opacity(0.16) : Color.white.opacity(0.06)
                        )
                    )

                Text(device.name)
                    .font(.system(size: Theme.TextSize.caption, weight: device.isDefault ? .semibold : .medium))
                    .foregroundStyle(device.isDefault ? Theme.primaryText : Theme.secondaryText)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: 6)

                if device.isDefault {
                    Image(systemName: "checkmark")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(accent)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4.5)
            .background(
                RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
                    .fill(
                        device.isDefault
                            ? accent.opacity(0.11)
                            : Color.white.opacity(isHovering ? 0.08 : 0.03)
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous))
        }
        .buttonStyle(NotchTileButtonStyle(pressedScale: 0.985))
        .onHover { isHovering = $0 }
        .animation(Motion.hover, value: isHovering)
    }
}
