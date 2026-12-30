import SwiftUI

/// Interactive Control-Center-style quick toggles for Bluetooth accessories,
/// Do Not Disturb / Focus, and Keep Awake on the expanded System tab, plus an
/// inline animated Bluetooth device drawer.
struct SystemQuickTogglesRow: View {
    @ObservedObject var bluetooth: BluetoothService
    @ObservedObject var focusMode: FocusModeService
    @ObservedObject var keepAwake: KeepAwakeService
    @ObservedObject var deviceBatteries: DeviceBatteryService
    let motion: Motion.Speed
    let onToggleKeepAwake: (TimeInterval?) -> Void

    @State private var isShowingBluetoothDevices = false

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                BluetoothTogglePill(
                    bluetooth: bluetooth,
                    isExpanded: isShowingBluetoothDevices
                ) {
                    isShowingBluetoothDevices.toggle()
                }

                FocusModeTogglePill(focusMode: focusMode)

                KeepAwakeTogglePill(
                    keepAwake: keepAwake,
                    onToggle: onToggleKeepAwake
                )
            }

            if isShowingBluetoothDevices {
                BluetoothDevicesDrawer(
                    bluetooth: bluetooth,
                    deviceBatteries: deviceBatteries
                )
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(Motion.content(motion), value: isShowingBluetoothDevices)
        .animation(Motion.content(motion), value: bluetooth.devices)
        .animation(Motion.content(motion), value: bluetooth.busyDeviceIDs)
        .animation(Motion.content(motion), value: focusMode.isDoNotDisturbActive)
        .animation(Motion.content(motion), value: keepAwake.isActive)
    }
}

/// Inline built-in display brightness slider paired with `AudioOutputStrip`
/// inside the System tab's hardware controls card.
struct BrightnessControlStrip: View {
    @ObservedObject var systemHUD: SystemHUDService

    @Environment(\.isRenderingOffscreen) private var isRenderingOffscreen
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dragBrightness: Double?
    @State private var isHoveringSlider = false
    @State private var isScrollingSlider = false

    private var displayedBrightness: Double {
        dragBrightness ?? systemHUD.displayBrightness ?? 0.5
    }

    private var isSliderInteractive: Bool {
        isHoveringSlider || dragBrightness != nil || isScrollingSlider
    }

    private var clamped: Double {
        min(max(displayedBrightness, 0), 1)
    }

    private var sunSymbol: String {
        clamped < 0.35 ? "sun.min.fill" : "sun.max.fill"
    }

    private var percentage: Int {
        Int((clamped * 100).rounded())
    }

    var body: some View {
        let tint = Theme.brightnessTint
        HStack(spacing: 8) {
            ZStack {
                Circle()
                    .fill(tint.opacity(0.11 + clamped * 0.12))
                Circle()
                    .strokeBorder(tint.opacity(0.24), lineWidth: 0.6)
                Image(systemName: sunSymbol)
                    .font(.system(size: 10, weight: .semibold))
                    .contentTransition(.symbolEffect(.replace))
                    .foregroundStyle(tint)
            }
            .frame(width: 22, height: 22)
            .shadow(color: tint.opacity(0.12 + clamped * 0.22), radius: 4)
            .accessibilityHidden(true)

            brightnessSlider(tint: tint)

            Text("\(percentage)%")
                .font(.system(size: Theme.TextSize.caption, weight: .semibold).monospacedDigit())
                .foregroundStyle(isSliderInteractive ? tint : Theme.secondaryText)
                .contentTransition(.numericText())
                .frame(width: 36, alignment: .trailing)
                .animation(Motion.hover, value: percentage)
        }
        .help("Drag or scroll to adjust built-in display brightness")
    }

    private func brightnessSlider(tint: Color) -> some View {
        let interactive = isSliderInteractive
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
                            colors: [tint.opacity(0.68), tint],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: fillWidth, height: railHeight)
                    .shadow(
                        color: tint.opacity(interactive ? 0.45 : 0.20),
                        radius: interactive ? 4 : 2
                    )

                if interactive {
                    Circle()
                        .fill(Color.white)
                        .frame(width: 10, height: 10)
                        .shadow(color: tint.opacity(0.45), radius: 3, y: 1)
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
                        dragBrightness = next
                        systemHUD.setDisplayBrightness(next)
                    }
                    .onEnded { gesture in
                        let next = min(max(gesture.location.x / width, 0), 1)
                        dragBrightness = nil
                        systemHUD.setDisplayBrightness(next)
                    }
            )
            .overlay {
                if !isRenderingOffscreen {
                    SliderScrollOverlay(
                        value: clamped,
                        isEnabled: systemHUD.canControlDisplayBrightness,
                        onScrollValue: { next in
                            systemHUD.setDisplayBrightness(next)
                        },
                        onScrollingChanged: { scrolling in
                            isScrollingSlider = scrolling
                        }
                    )
                }
            }
            .animation(
                (dragBrightness != nil || isScrollingSlider || reduceMotion)
                    ? nil
                    : .easeOut(duration: 0.18),
                value: clamped
            )
        }
        .frame(height: 16)
        .onHover { isHoveringSlider = $0 }
        .animation(Motion.hover, value: interactive)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Display brightness")
        .accessibilityValue("\(percentage) percent")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: systemHUD.setDisplayBrightness(clamped + 0.0625)
            case .decrement: systemHUD.setDisplayBrightness(clamped - 0.0625)
            @unknown default: break
            }
        }
    }
}

// MARK: - Individual Toggle Pills

private struct BluetoothTogglePill: View {
    @ObservedObject var bluetooth: BluetoothService
    let isExpanded: Bool
    let onTap: () -> Void
    @State private var isHovering = false

    private var connected: [BluetoothAccessory] { bluetooth.connectedDevices }
    private var isActive: Bool { bluetooth.isPoweredOn && !connected.isEmpty }
    private var isBusy: Bool { !bluetooth.busyDeviceIDs.isEmpty }

    private var symbolName: String {
        connected.first?.systemImage ?? "dot.radiowaves.left.and.right"
    }

    private var subtitle: String {
        if isBusy { return "Updating…" }
        if !bluetooth.isPoweredOn { return "Off" }
        if connected.count == 1, let first = connected.first { return first.name }
        if connected.count > 1 { return "\(connected.count) connected" }
        return "On"
    }

    var body: some View {
        Button(action: onTap) {
            QuickTogglePillSurface(
                symbolName: symbolName,
                title: "Bluetooth",
                subtitle: subtitle,
                tint: Theme.bluetoothTint,
                isActive: isActive || isExpanded,
                isHovering: isHovering,
                chevronExpanded: isExpanded
            )
        }
        .buttonStyle(NotchTileButtonStyle())
        .contextMenu {
            Button {
                bluetooth.openBluetoothSettings()
            } label: {
                Label("Open Bluetooth Settings…", systemImage: "gearshape")
            }
        }
        .onHover { isHovering = $0 }
        .animation(Motion.hover, value: isHovering)
        .help("Show paired Bluetooth devices to connect or disconnect")
        .accessibilityLabel("Bluetooth")
        .accessibilityValue(subtitle)
    }
}

private struct BluetoothDevicesDrawer: View {
    @ObservedObject var bluetooth: BluetoothService
    @ObservedObject var deviceBatteries: DeviceBatteryService

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "dot.radiowaves.left.and.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Theme.bluetoothTint)
                Text("Bluetooth devices")
                    .font(.system(size: Theme.TextSize.footnote, weight: .semibold))
                    .foregroundStyle(Theme.primaryText)
                Spacer(minLength: 6)
                NotchTextButton("Settings…", tint: Theme.secondaryText) {
                    bluetooth.openBluetoothSettings()
                }
            }

            if bluetooth.devices.isEmpty {
                Text(bluetooth.isPoweredOn ? "No paired Bluetooth devices found" : "Bluetooth is turned off")
                    .font(.system(size: Theme.TextSize.caption, weight: .medium))
                    .foregroundStyle(Theme.tertiaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 4)
            } else {
                ScrollingStack(axis: .vertical, spacing: 4) {
                    ForEach(bluetooth.devices) { device in
                        BluetoothDeviceRow(
                            device: device,
                            battery: matchingBattery(for: device),
                            isBusy: bluetooth.busyDeviceIDs.contains(device.id)
                        ) {
                            bluetooth.toggleConnection(for: device)
                        }
                    }
                }
                .frame(maxHeight: 118)
            }
        }
        .notchCard(padding: 9, tint: Theme.bluetoothTint)
    }

    private func matchingBattery(for device: BluetoothAccessory) -> DeviceBattery? {
        deviceBatteries.devices.first {
            $0.name.localizedCaseInsensitiveContains(device.name)
                || device.name.localizedCaseInsensitiveContains($0.name)
        }
    }
}

private struct BluetoothDeviceRow: View {
    let device: BluetoothAccessory
    let battery: DeviceBattery?
    let isBusy: Bool
    let onToggle: () -> Void

    @State private var isHovering = false

    private var statusText: String {
        if isBusy { return device.isConnected ? "Disconnecting…" : "Connecting…" }
        if device.isConnected {
            if let battery { return "Connected · \(battery.percentage)%" }
            return "Connected"
        }
        return "Paired"
    }

    private var actionLabel: String {
        if isBusy { return "…" }
        if device.isConnected { return isHovering ? "Disconnect" : "Connected" }
        return "Connect"
    }

    var body: some View {
        Button(action: onToggle) {
            HStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(device.isConnected ? Theme.bluetoothTint : Color.white.opacity(0.08))
                    Image(systemName: device.systemImage)
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(device.isConnected ? Color.white : Theme.secondaryText)
                }
                .frame(width: 22, height: 22)
                .shadow(color: device.isConnected ? Theme.bluetoothTint.opacity(0.35) : .clear, radius: 4)

                VStack(alignment: .leading, spacing: 0.5) {
                    Text(device.name)
                        .font(.system(size: Theme.TextSize.caption, weight: .semibold))
                        .foregroundStyle(Theme.primaryText)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Text(statusText)
                        .font(.system(size: Theme.TextSize.micro, weight: .medium))
                        .foregroundStyle(device.isConnected ? Theme.bluetoothTint : Theme.tertiaryText)
                        .lineLimit(1)
                }

                Spacer(minLength: 6)

                Text(actionLabel)
                    .font(.system(size: Theme.TextSize.micro, weight: .semibold))
                    .foregroundStyle(
                        device.isConnected
                            ? (isHovering ? Color.white : Theme.bluetoothTint)
                            : (isHovering ? Color.white : Theme.secondaryText)
                    )
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(
                        Capsule(style: .continuous)
                            .fill(
                                device.isConnected
                                    ? (isHovering ? Color.white.opacity(0.14) : Theme.bluetoothTint.opacity(0.15))
                                    : (isHovering ? Theme.bluetoothTint.opacity(0.32) : Color.white.opacity(0.07))
                            )
                    )
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 4.5)
            .background(
                RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
                    .fill(Color.white.opacity(isHovering ? 0.08 : 0.035))
            )
            .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous))
        }
        .buttonStyle(NotchTileButtonStyle(pressedScale: 0.985))
        .disabled(isBusy)
        .onHover { isHovering = $0 }
        .animation(Motion.hover, value: isHovering)
    }
}

private struct FocusModeTogglePill: View {
    @ObservedObject var focusMode: FocusModeService
    @State private var isHovering = false

    private var isActive: Bool { focusMode.isDoNotDisturbActive }
    private var title: String {
        focusMode.activeModeName ?? "Do Not Disturb"
    }
    private var subtitle: String {
        isActive ? "On" : "Off"
    }
    private var helpText: String {
        if let shortcut = focusMode.toggleShortcutName {
            return "Toggle Do Not Disturb via ‘\(shortcut)’ Shortcut (Right-click for Focus Settings)"
        }
        return "Open macOS Focus Settings (create a ‘Toggle Do Not Disturb’ Shortcut for one-click toggle)"
    }

    var body: some View {
        Button {
            focusMode.toggle()
        } label: {
            QuickTogglePillSurface(
                symbolName: isActive ? "moon.fill" : "moon",
                title: title,
                subtitle: subtitle,
                tint: Theme.focusModeTint,
                isActive: isActive,
                isHovering: isHovering
            )
        }
        .buttonStyle(NotchTileButtonStyle())
        .contextMenu {
            Button {
                focusMode.openFocusSettings()
            } label: {
                Label("Open Focus Settings…", systemImage: "gearshape")
            }
        }
        .onHover { isHovering = $0 }
        .animation(Motion.hover, value: isHovering)
        .help(helpText)
        .accessibilityLabel(title)
        .accessibilityValue(subtitle)
    }
}

private struct KeepAwakeTogglePill: View {
    @ObservedObject var keepAwake: KeepAwakeService
    let onToggle: (TimeInterval?) -> Void
    @State private var isHovering = false

    private var isActive: Bool { keepAwake.isActive }
    private var subtitle: String {
        isActive ? keepAwake.statusLabel() : "Off"
    }

    var body: some View {
        Button {
            onToggle(nil)
        } label: {
            QuickTogglePillSurface(
                symbolName: isActive ? "cup.and.saucer.fill" : "cup.and.saucer",
                title: "Keep Awake",
                subtitle: subtitle,
                tint: Theme.attention,
                isActive: isActive,
                isHovering: isHovering
            )
        }
        .buttonStyle(NotchTileButtonStyle())
        .contextMenu {
            if isActive {
                Button("Turn Off") { onToggle(nil) }
                Divider()
            }
            ForEach(KeepAwakeDuration.allCases) { duration in
                Button("Stay awake \(duration.title.lowercased())") {
                    if isActive { keepAwake.disable(silent: true) }
                    onToggle(duration.seconds)
                }
            }
        }
        .onHover { isHovering = $0 }
        .animation(Motion.hover, value: isHovering)
        .help("Keep display awake (Right-click for timed presets)")
        .accessibilityLabel("Keep Awake")
        .accessibilityValue(subtitle)
    }
}

/// Shared obsidian glass surface for System tab quick-toggle pills.
private struct QuickTogglePillSurface: View {
    let symbolName: String
    let title: String
    let subtitle: String
    let tint: Color
    let isActive: Bool
    let isHovering: Bool
    var chevronExpanded: Bool? = nil

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
        HStack(spacing: 8) {
            ZStack {
                Circle()
                    .fill(isActive ? tint : Color.white.opacity(isHovering ? 0.14 : 0.08))
                Image(systemName: symbolName)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(isActive ? Color.white : Theme.secondaryText)
                    .contentTransition(.symbolEffect(.replace))
            }
            .frame(width: 26, height: 26)
            .shadow(color: isActive ? tint.opacity(0.45) : .clear, radius: 6)

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: Theme.TextSize.footnote, weight: .semibold))
                    .foregroundStyle(Theme.primaryText)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.system(size: Theme.TextSize.caption, weight: .medium))
                    .foregroundStyle(isActive ? tint : Theme.tertiaryText)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }

            Spacer(minLength: 0)

            if let expanded = chevronExpanded {
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(expanded ? tint : Theme.tertiaryText)
                    .rotationEffect(.degrees(expanded ? 180 : 0))
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            ZStack {
                shape.fill(
                    LinearGradient(
                        stops: [
                            .init(
                                color: Theme.surfaceRaised.opacity(isHovering ? 0.90 : 0.76),
                                location: 0
                            ),
                            .init(color: Theme.surfaceElevated.opacity(0.96), location: 0.55),
                            .init(color: Color(white: 0.065), location: 1)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                if isActive {
                    shape.fill(
                        RadialGradient(
                            stops: [
                                .init(color: tint.opacity(0.20), location: 0),
                                .init(color: tint.opacity(0.05), location: 0.65),
                                .init(color: .clear, location: 1)
                            ],
                            center: UnitPoint(x: 0.14, y: 0.5),
                            startRadius: 2,
                            endRadius: 150
                        )
                    )
                }
            }
        }
        .overlay(
            shape.strokeBorder(
                LinearGradient(
                    stops: [
                        .init(
                            color: (isActive ? tint : Color.white)
                                .opacity(isActive ? 0.42 : (isHovering ? 0.26 : 0.18)),
                            location: 0
                        ),
                        .init(color: Color.white.opacity(0.09), location: 0.45),
                        .init(color: Theme.hairline.opacity(0.45), location: 1)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                lineWidth: 0.85
            )
        )
        .shadow(color: .black.opacity(0.22), radius: 8, y: 3)
        .contentShape(shape)
    }
}
