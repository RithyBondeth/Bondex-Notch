import AppKit
import AVFoundation
import SwiftUI

/// Compact live camera mirror card shown inside the expanded notch so you can
/// check lighting, framing, and microphone mute status right before joining a call.
struct CameraMirrorCard: View {
    @ObservedObject var environment: AppEnvironment
    @ObservedObject private var camera: CameraMirrorService
    @ObservedObject private var audio: AudioRoutingService
    @ObservedObject private var settings: SettingsStore
    @Environment(\.isRenderingOffscreen) private var isRenderingOffscreen

    init(environment: AppEnvironment) {
        self.environment = environment
        self.camera = environment.cameraMirror
        self.audio = environment.audioRouting
        self.settings = environment.settings
    }

    private var accent: Color { settings.effectiveAccentColor }

    private var currentCameraName: String {
        camera.cameras.first(where: { $0.id == camera.selectedCameraID })?.name ?? "Camera"
    }

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                switch camera.permission {
                case .authorized:
                    if isRenderingOffscreen {
                        previewPlaceholder
                    } else {
                        CameraMirrorPreviewLayerView(session: camera.session)
                    }

                    if let error = camera.errorMessage {
                        statusOverlay(
                            symbol: "exclamationmark.triangle.fill",
                            title: "Camera unavailable",
                            detail: error
                        )
                    } else if !camera.isRunning && !isRenderingOffscreen {
                        ProgressView()
                            .controlSize(.small)
                            .tint(.white)
                    }
                case .notDetermined:
                    permissionOverlay(
                        symbol: "video.fill",
                        title: "Allow camera for mirror",
                        detail: "Used locally only while the mirror is open. Nothing is recorded.",
                        buttonTitle: "Allow Camera",
                        action: { camera.requestAccess() }
                    )
                case .denied:
                    permissionOverlay(
                        symbol: "video.slash.fill",
                        title: "Camera access is off",
                        detail: "Allow Bondex Notch under Privacy & Security › Camera to use the mirror.",
                        buttonTitle: "Open Settings",
                        action: { camera.openCameraPrivacySettings() }
                    )
                case .unavailable:
                    statusOverlay(
                        symbol: "video.slash",
                        title: "No camera detected",
                        detail: "Connect a webcam or Continuity Camera to preview here."
                    )
                }

                // Floating top & bottom studio controls over the live mirror feed.
                VStack {
                    HStack(spacing: 6) {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(camera.isRunning ? Color(red: 0.25, green: 0.85, blue: 0.48) : Theme.tertiaryText)
                                .frame(width: 6, height: 6)
                                .shadow(color: camera.isRunning ? Color.green.opacity(0.6) : .clear, radius: 3)
                            Text(currentCameraName)
                                .font(.system(size: Theme.TextSize.micro, weight: .semibold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.black.opacity(0.58), in: Capsule(style: .continuous))
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.6)
                        )

                        Spacer()

                        if camera.cameras.count > 1 {
                            Button {
                                camera.cycleCamera()
                            } label: {
                                Label("Switch", systemImage: "arrow.triangle.2.circlepath.camera")
                                    .labelStyle(.iconOnly)
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .frame(width: 24, height: 24)
                                    .background(Color.black.opacity(0.58), in: Circle())
                                    .overlay(Circle().strokeBorder(Color.white.opacity(0.16), lineWidth: 0.6))
                            }
                            .buttonStyle(NotchPressButtonStyle())
                            .help("Switch camera")
                            .accessibilityLabel("Switch camera")
                        }

                        Button {
                            _ = environment.toggleMicMute()
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: audio.isMicMuted ? "mic.slash.fill" : "mic.fill")
                                    .font(.system(size: 9, weight: .semibold))
                                Text(audio.isMicMuted ? "Muted" : "Mic live")
                                    .font(.system(size: Theme.TextSize.micro, weight: .semibold))
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8)
                            .frame(height: 24)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(
                                        audio.isMicMuted
                                            ? Theme.micMutedTint.opacity(0.88)
                                            : Color.black.opacity(0.58)
                                    )
                            )
                            .overlay(
                                Capsule(style: .continuous)
                                    .strokeBorder(
                                        audio.isMicMuted ? Theme.micMutedTint : Color.white.opacity(0.16),
                                        lineWidth: 0.6
                                    )
                            )
                        }
                        .buttonStyle(NotchPressButtonStyle(pressedScale: 0.95))
                        .help(audio.isMicMuted ? "Unmute microphone" : "Mute microphone")
                        .accessibilityLabel(audio.isMicMuted ? "Unmute microphone" : "Mute microphone")

                        Button {
                            withAnimation(Motion.content(settings.motion)) {
                                camera.dismiss()
                            }
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 24, height: 24)
                                .background(Color.black.opacity(0.58), in: Circle())
                                .overlay(Circle().strokeBorder(Color.white.opacity(0.16), lineWidth: 0.6))
                        }
                        .buttonStyle(NotchPressButtonStyle())
                        .help("Close mirror")
                        .accessibilityLabel("Close camera mirror")
                    }
                    .padding(8)

                    Spacer()
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 164)
            .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [Color.white.opacity(0.24), Color.white.opacity(0.08)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.9
                    )
            )
            .shadow(color: .black.opacity(0.35), radius: 12, y: 5)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Pre-meeting camera mirror")
    }

    private var previewPlaceholder: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.10, green: 0.12, blue: 0.17),
                    Color(red: 0.05, green: 0.06, blue: 0.09)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            RadialGradient(
                colors: [accent.opacity(0.22), .clear],
                center: .center,
                startRadius: 8,
                endRadius: 150
            )
            VStack(spacing: 6) {
                Image(systemName: "person.crop.circle.fill")
                    .font(.system(size: 40, weight: .light))
                    .foregroundStyle(.white.opacity(0.65))
                Text("Live mirrored preview")
                    .font(.system(size: Theme.TextSize.caption, weight: .medium))
                    .foregroundStyle(Theme.secondaryText)
            }
        }
    }

    private func permissionOverlay(
        symbol: String,
        title: String,
        detail: String,
        buttonTitle: String,
        action: @escaping () -> Void
    ) -> some View {
        ZStack {
            Color(white: 0.06)
            VStack(spacing: 7) {
                Image(systemName: symbol)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(accent)
                Text(title)
                    .font(.system(size: Theme.TextSize.body, weight: .semibold))
                    .foregroundStyle(Theme.primaryText)
                Text(detail)
                    .font(.system(size: Theme.TextSize.caption))
                    .foregroundStyle(Theme.secondaryText)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 280)
                Button(buttonTitle, action: action)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .tint(accent)
                    .padding(.top, 2)
            }
            .padding(.top, 18)
        }
    }

    private func statusOverlay(symbol: String, title: String, detail: String) -> some View {
        ZStack {
            Color(white: 0.06)
            VStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Theme.tertiaryText)
                Text(title)
                    .font(.system(size: Theme.TextSize.body, weight: .semibold))
                    .foregroundStyle(Theme.primaryText)
                Text(detail)
                    .font(.system(size: Theme.TextSize.caption))
                    .foregroundStyle(Theme.secondaryText)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 280)
            }
            .padding(.top, 18)
        }
    }
}

private struct CameraMirrorPreviewLayerView: NSViewRepresentable {
    let session: AVCaptureSession

    func makeNSView(context: Context) -> MirrorPreviewNSView {
        let view = MirrorPreviewNSView()
        view.attach(session: session)
        return view
    }

    func updateNSView(_ view: MirrorPreviewNSView, context: Context) {
        view.attach(session: session)
    }
}

final class MirrorPreviewNSView: NSView {
    private let previewLayer = AVCaptureVideoPreviewLayer()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        previewLayer.videoGravity = .resizeAspectFill
        layer?.addSublayer(previewLayer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func attach(session: AVCaptureSession) {
        if previewLayer.session !== session {
            previewLayer.session = session
        }
        applyMirroring()
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        previewLayer.frame = bounds
        CATransaction.commit()
        applyMirroring()
    }

    private func applyMirroring() {
        guard let connection = previewLayer.connection,
              connection.isVideoMirroringSupported else { return }
        connection.automaticallyAdjustsVideoMirroring = false
        connection.isVideoMirrored = true
    }
}
