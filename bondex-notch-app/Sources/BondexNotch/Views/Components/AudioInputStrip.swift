import SwiftUI

/// Compact inline microphone mute toggle, input gain slider (drag + scroll),
/// and expandable input device picker — visually paired with `AudioOutputStrip`
/// and `BrightnessControlStrip` in the System hardware controls card.
struct AudioInputStrip: View {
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
    @State private var isShowingInputs = false

    private var displayedVolume: Double {
        if audio.isMicMuted && dragVolume == nil { return 0 }
        return dragVolume ?? audio.inputVolume
    }

    private var volumePercentage: Int {
        Int((min(max(displayedVolume, 0), 1) * 100).rounded())
    }

    private var isSliderInteractive: Bool {
        isHoveringSlider || dragVolume != nil || isScrollingSlider
    }

    private var muteTint: Color {
        audio.isMicMuted ? Theme.micMutedTint : Theme.secondaryText
    }

    var body: some View {
        VStack(spacing: 7) {
            HStack(spacing: 8) {
                Button {
                    Haptics.alignment()
                    _ = audio.toggleInputMute()
                } label: {
                    Image(systemName: audio.isMicMuted ? "mic.slash.fill" : "mic.fill")
                        .font(.system(size: 10, weight: .semibold))
                        .contentTransition(.symbolEffect(.replace))
                        .foregroundStyle(audio.isMicMuted ? Color.white : muteTint)
                        .frame(width: 22, height: 22)
                        .background(
                            Circle().fill(
                                audio.isMicMuted
                                    ? Theme.micMutedTint
                                    : Color.white.opacity(0.06)
                            )
                        )
                        .overlay(
                            Circle().strokeBorder(
                                audio.isMicMuted
                                    ? Theme.micMutedTint.opacity(0.55)
                                    : Color.white.opacity(0.08),
                                lineWidth: 0.6
                            )
                        )
                        .shadow(
                            color: audio.isMicMuted ? Theme.micMutedTint.opacity(0.45) : .clear,
                            radius: 5
                        )
                        .contentShape(Circle())
                }
                .buttonStyle(NotchPressButtonStyle())
                .disabled(!audio.canSetInputMute && !audio.canSetInputVolume)
                .accessibilityLabel(audio.isMicMuted ? "Unmute microphone" : "Mute microphone")
                .help(audio.isMicMuted ? "Unmute microphone" : "Mute microphone")

                if audio.canSetInputVolume {
                    inputSlider

                    Text(audio.isMicMuted && dragVolume == nil ? "Muted" : "\(volumePercentage)%")
                        .font(.system(size: Theme.TextSize.caption, weight: .semibold).monospacedDigit())
                        .foregroundStyle(
                            audio.isMicMuted && dragVolume == nil
                                ? Theme.micMutedTint
                                : (isSliderInteractive ? accent : Theme.tertiaryText)
                        )
                        .contentTransition(.numericText())
                        .frame(width: 36, alignment: .trailing)
                        .animation(Motion.hover, value: volumePercentage)
                        .animation(Motion.hover, value: audio.isMicMuted)
                } else {
                    Text(audio.isMicMuted ? "Microphone muted" : "Fixed input gain")
                        .font(.system(size: Theme.TextSize.caption, weight: .medium))
                        .foregroundStyle(audio.isMicMuted ? Theme.micMutedTint : Theme.tertiaryText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                if !audio.inputDevices.isEmpty {
                    inputDevicePicker
                }
            }

            if audio.isMicMuted && !audio.micMuteConfirmed {
                HStack(spacing: 5) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 8.5, weight: .semibold))
                        .foregroundStyle(Theme.attention)
                    Text("This input device could not confirm hardware mute; some apps may still hear you.")
                        .font(.system(size: Theme.TextSize.micro, weight: .medium))
                        .foregroundStyle(Theme.secondaryText)
                        .lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            if isShowingInputs && !audio.inputDevices.isEmpty {
                inputDeviceList
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(Motion.content(.standard), value: isShowingInputs)
        .animation(Motion.hover, value: audio.isMicMuted)
    }

    private var inputSlider: some View {
        let interactive = isSliderInteractive
        let clamped = min(max(displayedVolume, 0), 1)
        let activeTint = audio.isMicMuted && dragVolume == nil ? Theme.micMutedTint : Theme.chargingTint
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
                        LinearGradient(
                            colors: [activeTint.opacity(0.68), activeTint],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: fillWidth, height: railHeight)
                    .shadow(
                        color: clamped > 0 ? activeTint.opacity(interactive ? 0.42 : 0.18) : .clear,
                        radius: interactive ? 4 : 2
                    )

                if interactive {
                    Circle()
                        .fill(Color.white)
                        .frame(width: 10, height: 10)
                        .shadow(color: activeTint.opacity(0.45), radius: 3, y: 1)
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
                        audio.setInputVolume(next)
                    }
                    .onEnded { gesture in
                        let next = min(max(gesture.location.x / width, 0), 1)
                        lastDetentEdge = nil
                        dragVolume = nil
                        audio.setInputVolume(next)
                    }
            )
            .overlay {
                if !isRenderingOffscreen {
                    SliderScrollOverlay(
                        value: clamped,
                        isEnabled: audio.canSetInputVolume,
                        onScrollValue: { next in
                            audio.setInputVolume(next)
                        },
                        onScrollingChanged: { scrolling in
                            isScrollingSlider = scrolling
                        }
                    )
                }
            }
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
        .help("Drag or scroll to adjust microphone input level")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Microphone input level")
        .accessibilityValue(audio.isMicMuted ? "Muted" : "\(volumePercentage) percent")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: audio.setInputVolume(audio.inputVolume + 0.0625)
            case .decrement: audio.setInputVolume(audio.inputVolume - 0.0625)
            @unknown default: break
            }
        }
    }

    private var inputDevicePicker: some View {
        let current = audio.currentInputDevice
        return Button {
            isShowingInputs.toggle()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: current?.systemImage ?? "mic.fill")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(audio.isMicMuted ? Theme.micMutedTint : Theme.chargingTint)
                Text(current?.name ?? "Input")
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
                    .foregroundStyle(isShowingInputs ? accent : Theme.tertiaryText)
                    .rotationEffect(.degrees(isShowingInputs ? 180 : 0))
            }
            .padding(.horizontal, 8)
            .frame(width: pickerWidth, height: 22)
            .background(
                Capsule(style: .continuous)
                    .fill(
                        isShowingInputs
                            ? accent.opacity(0.16)
                            : Color.white.opacity(isHoveringPicker ? 0.12 : 0.065)
                    )
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(
                        isShowingInputs ? accent.opacity(0.35) : Color.white.opacity(0.08),
                        lineWidth: 0.7
                    )
            )
            .contentShape(Capsule())
        }
        .buttonStyle(NotchPressButtonStyle(pressedScale: 0.95))
        .fixedSize(horizontal: pickerWidth == nil, vertical: true)
        .onHover { isHoveringPicker = $0 }
        .animation(Motion.hover, value: isHoveringPicker)
        .help("Switch microphone input device")
        .accessibilityLabel("Microphone input")
        .accessibilityValue(current?.name ?? "Unknown")
    }

    private var inputDeviceList: some View {
        VStack(spacing: 3) {
            ForEach(audio.inputDevices) { device in
                AudioInputDeviceRow(device: device, accent: accent) {
                    audio.selectInputDevice(device.id)
                    isShowingInputs = false
                }
            }
        }
        .padding(.top, 2)
    }
}

private struct AudioInputDeviceRow: View {
    let device: AudioInputDevice
    let accent: Color
    let onSelect: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 7) {
                Image(systemName: device.systemImage)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(device.isDefault ? Theme.chargingTint : Theme.secondaryText)
                    .frame(width: 18, height: 18)
                    .background(
                        Circle().fill(
                            device.isDefault ? Theme.chargingTint.opacity(0.16) : Color.white.opacity(0.06)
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
                        .foregroundStyle(Theme.chargingTint)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4.5)
            .background(
                RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
                    .fill(
                        device.isDefault
                            ? Theme.chargingTint.opacity(0.11)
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
