import AppKit
import AVFoundation
import Combine
import Foundation

enum CameraAuthorizationState: Equatable, Sendable {
    case unknown
    case authorized
    case denied
    case unavailable
}

final class MirrorCameraManager: ObservableObject {
    @Published private(set) var authorizationState: CameraAuthorizationState = .unknown
    @Published private(set) var session: AVCaptureSession?
    @Published private(set) var isSessionActive = false
    @Published private(set) var availableCameras: [AVCaptureDevice] = []
    @Published private(set) var selectedCameraID: String?

    @Published private(set) var isPopOutOpen = false
    private let sessionQueue = DispatchQueue(label: "com.damar.NotchZone.mirrorCamera")
    private var isNotchMirrorActive = false

    private var shouldRunSession: Bool {
        isNotchMirrorActive || isPopOutOpen
    }

    func setNotchMirrorActive(_ active: Bool) {
        guard isNotchMirrorActive != active else { return }
        isNotchMirrorActive = active
        reconcileSessionLifecycle()
    }

    func setPopOutOpen(_ open: Bool) {
        guard isPopOutOpen != open else { return }
        isPopOutOpen = open
        reconcileSessionLifecycle()
    }

    func forceStop() {
        isNotchMirrorActive = false
        isPopOutOpen = false
        stopAndReleaseSession()
    }

    func refreshAuthorizationStatus() {
        guard AVCaptureDevice.default(for: .video) != nil else {
            authorizationState = .unavailable
            return
        }

        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            authorizationState = .authorized
            if shouldRunSession {
                startSessionIfNeeded()
            }
        case .notDetermined:
            authorizationState = .unknown
        case .denied, .restricted:
            authorizationState = .denied
        @unknown default:
            authorizationState = .denied
        }
    }

    func requestPermission() {
        guard AVCaptureDevice.default(for: .video) != nil else {
            authorizationState = .unavailable
            return
        }

        AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.authorizationState = granted ? .authorized : .denied
                if granted && self.shouldRunSession {
                    self.startSessionIfNeeded()
                }
            }
        }
    }

    func openCameraPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera") {
            NSWorkspace.shared.open(url)
        }
    }

    private func reconcileSessionLifecycle() {
        if shouldRunSession {
            requestAuthorizationAndStart()
        } else {
            stopAndReleaseSession()
        }
    }

    private func requestAuthorizationAndStart() {
        guard AVCaptureDevice.default(for: .video) != nil else {
            authorizationState = .unavailable
            return
        }

        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            authorizationState = .authorized
            startSessionIfNeeded()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.authorizationState = granted ? .authorized : .denied
                    if granted && self.shouldRunSession {
                        self.startSessionIfNeeded()
                    }
                }
            }
        case .denied, .restricted:
            authorizationState = .denied
        @unknown default:
            authorizationState = .denied
        }
    }

    func refreshAvailableCameras() {
        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInWideAngleCamera, .external, .continuityCamera],
            mediaType: .video,
            position: .unspecified
        )
        let devices = discovery.devices
        availableCameras = devices
        if selectedCameraID == nil || !devices.contains(where: { $0.uniqueID == selectedCameraID }) {
            selectedCameraID = AVCaptureDevice.default(for: .video)?.uniqueID ?? devices.first?.uniqueID
        }
    }

    func selectCamera(id: String) {
        guard selectedCameraID != id else { return }
        selectedCameraID = id
        guard isSessionActive else { return }
        stopAndReleaseSession()
        startSessionIfNeeded()
    }

    private func startSessionIfNeeded() {
        guard shouldRunSession, session == nil else { return }
        refreshAvailableCameras()

        let device: AVCaptureDevice? = {
            if let id = selectedCameraID,
               let matched = availableCameras.first(where: { $0.uniqueID == id }) {
                return matched
            }
            return AVCaptureDevice.default(for: .video) ?? availableCameras.first
        }()

        guard let device,
              let input = try? AVCaptureDeviceInput(device: device) else {
            authorizationState = .unavailable
            return
        }

        let captureSession = AVCaptureSession()
        captureSession.beginConfiguration()
        captureSession.sessionPreset = .medium
        if captureSession.canAddInput(input) {
            captureSession.addInput(input)
        } else {
            captureSession.commitConfiguration()
            authorizationState = .unavailable
            return
        }
        captureSession.commitConfiguration()

        self.session = captureSession
        self.isSessionActive = true

        sessionQueue.async {
            captureSession.startRunning()
        }
    }

    private func stopAndReleaseSession() {
        guard let existingSession = session else {
            isSessionActive = false
            return
        }

        self.session = nil
        self.isSessionActive = false

        sessionQueue.async {
            existingSession.stopRunning()
            existingSession.beginConfiguration()
            for input in existingSession.inputs {
                existingSession.removeInput(input)
            }
            existingSession.commitConfiguration()
        }
    }
}
