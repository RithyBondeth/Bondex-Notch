import AppKit
import AVFoundation
import Foundation

struct CameraDeviceOption: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
}

enum CameraMirrorPermission: Equatable, Sendable {
    case authorized
    case notDetermined
    case denied
    case unavailable
}

private final class SendableCaptureSession: @unchecked Sendable {
    let session = AVCaptureSession()
}

/// On-demand, strictly local camera mirror for checking framing and lighting
/// before joining a meeting.
///
/// Privacy & power guarantees:
/// - Never starts automatically and never records, captures, or writes frames.
/// - Runs `AVCaptureSession` exclusively while `isPresented` is true, and tears
///   down the camera hardware immediately when toggled off, when the notch
///   collapses, or when the display sleeps/locks.
@MainActor
final class CameraMirrorService: ObservableObject {

    @Published private(set) var isPresented = false
    @Published private(set) var isRunning = false
    @Published private(set) var permission: CameraMirrorPermission = .notDetermined
    @Published private(set) var cameras: [CameraDeviceOption] = []
    @Published private(set) var selectedCameraID: String?
    @Published private(set) var errorMessage: String?

    private let sessionBox = SendableCaptureSession()

    /// Shared preview session consumed by `CameraMirrorPreviewView`.
    var session: AVCaptureSession { sessionBox.session }

    private let sessionQueue = DispatchQueue(
        label: "com.bondex.notch.camera-mirror",
        qos: .userInitiated
    )
    private var isPreviewSeeded = false

    init() {
        refreshAuthorization()
    }

    func refreshAuthorization() {
        guard !isPreviewSeeded else { return }
        let devices = Self.availableVideoDevices()
        cameras = devices.map { CameraDeviceOption(id: $0.uniqueID, name: $0.localizedName) }
        if selectedCameraID == nil || !cameras.contains(where: { $0.id == selectedCameraID }) {
            selectedCameraID = AVCaptureDevice.default(for: .video)?.uniqueID ?? cameras.first?.id
        }

        guard !cameras.isEmpty else {
            permission = .unavailable
            return
        }

        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            permission = .authorized
        case .notDetermined:
            permission = .notDetermined
        case .denied, .restricted:
            permission = .denied
        @unknown default:
            permission = .denied
        }
    }

    func toggle() {
        if isPresented {
            dismiss()
        } else {
            present()
        }
    }

    func present() {
        isPresented = true
        errorMessage = nil
        guard !isPreviewSeeded else {
            isRunning = true
            return
        }

        refreshAuthorization()
        switch permission {
        case .authorized:
            startSession()
        case .notDetermined:
            requestPermissionAndStart()
        case .denied, .unavailable:
            stopSession()
        }
    }

    func dismiss() {
        guard isPresented || isRunning else { return }
        isPresented = false
        errorMessage = nil
        if isPreviewSeeded {
            isRunning = false
            return
        }
        stopSession()
    }

    func selectCamera(_ id: String) {
        guard cameras.contains(where: { $0.id == id }), selectedCameraID != id else { return }
        selectedCameraID = id
        guard isPresented, permission == .authorized, !isPreviewSeeded else { return }
        startSession()
    }

    func cycleCamera() {
        guard cameras.count > 1 else { return }
        let index = cameras.firstIndex(where: { $0.id == selectedCameraID }) ?? 0
        let next = cameras[(index + 1) % cameras.count]
        selectCamera(next.id)
    }

    func requestAccess() {
        guard !isPreviewSeeded else { return }
        requestPermissionAndStart()
    }

    func openCameraPrivacySettings() {
        guard let url = URL(
            string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera"
        ) else { return }
        NSWorkspace.shared.open(url)
    }

    func seedForPreview(
        presented: Bool,
        permission: CameraMirrorPermission = .authorized,
        cameras: [CameraDeviceOption] = [
            CameraDeviceOption(id: "facetime", name: "FaceTime HD Camera"),
            CameraDeviceOption(id: "iphone", name: "Continuity Camera")
        ]
    ) {
        isPreviewSeeded = true
        self.permission = permission
        self.cameras = cameras
        self.selectedCameraID = cameras.first?.id
        self.isPresented = presented
        self.isRunning = presented && permission == .authorized
    }

    // MARK: Session lifecycle

    private func requestPermissionAndStart() {
        AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
            onMainActor {
                guard let self else { return }
                self.refreshAuthorization()
                if granted, self.isPresented {
                    self.startSession()
                } else {
                    self.stopSession()
                }
            }
        }
    }

    private func startSession() {
        let targetID = selectedCameraID
        let box = sessionBox
        sessionQueue.async { [weak self] in
            let captureSession = box.session
            let device = Self.resolveDevice(id: targetID)
            guard let device else {
                onMainActor {
                    self?.isRunning = false
                    self?.errorMessage = "No camera available."
                }
                return
            }

            captureSession.beginConfiguration()
            captureSession.sessionPreset = captureSession.canSetSessionPreset(.hd1280x720)
                ? .hd1280x720
                : .medium

            for existing in captureSession.inputs {
                captureSession.removeInput(existing)
            }

            do {
                let input = try AVCaptureDeviceInput(device: device)
                if captureSession.canAddInput(input) {
                    captureSession.addInput(input)
                } else {
                    captureSession.commitConfiguration()
                    onMainActor {
                        self?.isRunning = false
                        self?.errorMessage = "Could not attach \(device.localizedName)."
                    }
                    return
                }
            } catch {
                captureSession.commitConfiguration()
                onMainActor {
                    self?.isRunning = false
                    self?.errorMessage = error.localizedDescription
                }
                return
            }

            captureSession.commitConfiguration()
            if !captureSession.isRunning {
                captureSession.startRunning()
            }

            let running = captureSession.isRunning
            let deviceID = device.uniqueID
            onMainActor {
                guard let self else { return }
                if !self.isPresented {
                    self.stopSession()
                    return
                }
                self.selectedCameraID = deviceID
                self.isRunning = running
                self.errorMessage = nil
            }
        }
    }

    private func stopSession() {
        isRunning = false
        let box = sessionBox
        sessionQueue.async {
            let captureSession = box.session
            if captureSession.isRunning {
                captureSession.stopRunning()
            }
            captureSession.beginConfiguration()
            for existing in captureSession.inputs {
                captureSession.removeInput(existing)
            }
            captureSession.commitConfiguration()
        }
    }

    private nonisolated static func availableVideoDevices() -> [AVCaptureDevice] {
        var types: [AVCaptureDevice.DeviceType] = [.builtInWideAngleCamera, .external]
        if #available(macOS 14.0, *) {
            types.append(.continuityCamera)
        }
        return AVCaptureDevice.DiscoverySession(
            deviceTypes: types,
            mediaType: .video,
            position: .unspecified
        ).devices
    }

    private nonisolated static func resolveDevice(id: String?) -> AVCaptureDevice? {
        let devices = availableVideoDevices()
        if let id, let match = devices.first(where: { $0.uniqueID == id }) {
            return match
        }
        return AVCaptureDevice.default(for: .video) ?? devices.first
    }
}
