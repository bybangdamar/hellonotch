import AppKit
import AVFoundation
import Combine
import CoreImage
import Foundation

enum CameraAuthorizationState: Equatable, Sendable {
    case unknown
    case authorized
    case denied
    case unavailable
}

final class MirrorCameraManager: NSObject, ObservableObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    @Published private(set) var authorizationState: CameraAuthorizationState = .unknown
    @Published private(set) var session: AVCaptureSession?
    @Published private(set) var isSessionActive = false
    @Published private(set) var availableCameras: [AVCaptureDevice] = []
    @Published private(set) var selectedCameraID: String?
    @Published private(set) var snapshotFeedback: String?
    @Published private(set) var shutterFlashTrigger: Int = 0

    @Published private(set) var isPopOutOpen = false
    private let sessionQueue = DispatchQueue(label: "id.hello.notch.mirrorCamera")
    private var ciContext: CIContext?
    private var isNotchMirrorActive = false
    private var videoOutput: AVCaptureVideoDataOutput?
    private var pendingCaptureMirrored: Bool?
    private var snapshotFeedbackTask: Task<Void, Never>?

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

    func copySnapshot(isMirrored: Bool) {
        guard isSessionActive, let output = videoOutput else { return }
        sessionQueue.async { [weak self] in
            self?.pendingCaptureMirrored = isMirrored
        }
        output.setSampleBufferDelegate(self, queue: sessionQueue)
    }

    private func writeImageToPasteboard(_ image: NSImage) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.writeObjects([image])
    }

    private func saveImageToPictures(_ cgImage: CGImage) -> URL? {
        let fileManager = FileManager.default
        guard let picturesURL = fileManager.urls(for: .picturesDirectory, in: .userDomainMask).first else {
            return nil
        }
        let folderURL = picturesURL.appendingPathComponent("Hello Notch", isDirectory: true)
        try? fileManager.createDirectory(at: folderURL, withIntermediateDirectories: true)

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd_HHmmss_SSS"
        let filename = "HelloNotch_Mirror_\(formatter.string(from: Date())).png"
        let fileURL = folderURL.appendingPathComponent(filename)

        let bitmap = NSBitmapImageRep(cgImage: cgImage)
        guard let pngData = bitmap.representation(using: .png, properties: [:]) else {
            return nil
        }
        do {
            try pngData.write(to: fileURL, options: [.atomic])
            return fileURL
        } catch {
            return nil
        }
    }

    private func showSnapshotFeedback(_ message: String) {
        snapshotFeedback = message
        snapshotFeedbackTask?.cancel()
        snapshotFeedbackTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.0))
            guard !Task.isCancelled else { return }
            await MainActor.run {
                if self?.snapshotFeedback == message {
                    self?.snapshotFeedback = nil
                }
            }
        }
    }

    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        guard let isMirrored = pendingCaptureMirrored else {
            (output as? AVCaptureVideoDataOutput)?.setSampleBufferDelegate(nil, queue: nil)
            return
        }
        pendingCaptureMirrored = nil
        (output as? AVCaptureVideoDataOutput)?.setSampleBufferDelegate(nil, queue: nil)

        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        var ciImage = CIImage(cvPixelBuffer: pixelBuffer)
        if isMirrored {
            ciImage = ciImage.transformed(by: CGAffineTransform(scaleX: -1, y: 1))
                .transformed(by: CGAffineTransform(translationX: ciImage.extent.width, y: 0))
        }
        let context: CIContext
        if let existing = ciContext {
            context = existing
        } else {
            let created = CIContext(options: [.cacheIntermediates: false])
            ciContext = created
            context = created
        }
        guard let cgImage = context.createCGImage(ciImage, from: ciImage.extent) else { return }
        let nsImage = NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
        let savedURL = saveImageToPictures(cgImage)

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.shutterFlashTrigger += 1
            self.writeImageToPasteboard(nsImage)
            self.showSnapshotFeedback(savedURL != nil ? "Saved & copied" : "Snapshot copied")
        }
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
        captureSession.sessionPreset = captureSession.canSetSessionPreset(.hd1280x720) ? .hd1280x720 : .medium
        if captureSession.canAddInput(input) {
            captureSession.addInput(input)
        } else {
            captureSession.commitConfiguration()
            authorizationState = .unavailable
            return
        }

        let output = AVCaptureVideoDataOutput()
        output.alwaysDiscardsLateVideoFrames = true
        // Delegate stays detached during preview (zero per-frame callbacks) and attaches only for a single snapshot frame.
        if captureSession.canAddOutput(output) {
            captureSession.addOutput(output)
        }
        captureSession.commitConfiguration()

        self.videoOutput = output
        self.session = captureSession
        self.isSessionActive = true

        sessionQueue.async {
            captureSession.startRunning()
        }
    }

    private func stopAndReleaseSession() {
        snapshotFeedbackTask?.cancel()
        snapshotFeedback = nil

        guard let existingSession = session else {
            isSessionActive = false
            return
        }

        let existingOutput = videoOutput
        self.videoOutput = nil
        self.session = nil
        self.isSessionActive = false

        sessionQueue.async { [weak self] in
            self?.pendingCaptureMirrored = nil
            self?.ciContext = nil
            existingOutput?.setSampleBufferDelegate(nil, queue: nil)
            existingSession.stopRunning()
            existingSession.beginConfiguration()
            for input in existingSession.inputs {
                existingSession.removeInput(input)
            }
            for output in existingSession.outputs {
                existingSession.removeOutput(output)
            }
            existingSession.commitConfiguration()
        }
    }
}
