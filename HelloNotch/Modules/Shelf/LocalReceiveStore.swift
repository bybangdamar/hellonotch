import AppKit
import Combine
import CoreImage
import Foundation
import Security
@preconcurrency import UserNotifications

@MainActor
final class LocalReceiveStore: ObservableObject {
    @Published private(set) var isSessionActive: Bool = false
    @Published var isReceivePanelPresented: Bool = false
    @Published private(set) var sessionURLString: String?
    @Published private(set) var qrCodeImage: NSImage?
    @Published private(set) var inactivityDeadline: Date?
    @Published private(set) var activeUploadCount: Int = 0
    @Published private(set) var sessionReceivedCount: Int = 0
    @Published private(set) var receivedFiles: [ReceivedFileItem] = []
    @Published private(set) var latestReceivedFile: ReceivedFileItem?
    @Published private(set) var arrivalToastFile: ReceivedFileItem?
    @Published private(set) var errorMessage: String?

    private let settings: AppSettings
    private var server: LocalReceiveServer?
    private var inactivityWorkItem: DispatchWorkItem?
    private var toastDismissTask: Task<Void, Never>?
    private var settingsCancellable: AnyCancellable?
    private var lastObservedTimeoutMinutes: Int
    private var workspaceObservers: [NSObjectProtocol] = []
    private var distributedObservers: [NSObjectProtocol] = []

    init(settings: AppSettings) {
        self.settings = settings
        self.lastObservedTimeoutMinutes = settings.receiveAutoStopMinutes
        setupLifecycleObservers()
    }

    deinit {
        inactivityWorkItem?.cancel()
        toastDismissTask?.cancel()
        settingsCancellable?.cancel()
        for observer in workspaceObservers {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
        for observer in distributedObservers {
            DistributedNotificationCenter.default().removeObserver(observer)
        }
        server?.stop()
    }

    func startSession() {
        stopSession()
        errorMessage = nil

        guard let lanIP = LocalNetworkInterfaceDetector.currentLANIPv4Address() else {
            errorMessage = "Connect to Wi-Fi to start a Scan to Send session"
            return
        }

        guard let token = Self.generateSessionToken() else {
            errorMessage = "Unable to generate a secure session token"
            return
        }

        let hostName = Host.current().localizedName ?? "Mac"
        let iconDataURI = Self.makeAppIconDataURI()
        let receiveServer = LocalReceiveServer(
            lanIP: lanIP,
            token: token,
            hostName: hostName,
            iconDataURI: iconDataURI
        )

        receiveServer.onReady = { [weak self] port in
            guard let self else { return }
            let urlString = "http://\(lanIP):\(port)/s/\(token)"
            self.sessionURLString = urlString
            self.qrCodeImage = Self.makeQRCodeImage(from: urlString)
            self.isSessionActive = true
            self.sessionReceivedCount = 0
            self.receivedFiles.removeAll()
            self.latestReceivedFile = nil
            self.activeUploadCount = 0
            self.errorMessage = nil
            self.resetInactivityTimer()
        }

        receiveServer.onFailed = { [weak self] message in
            guard let self else { return }
            self.stopSession()
            self.errorMessage = message
        }

        receiveServer.onActivity = { [weak self] in
            guard let self, self.isSessionActive else { return }
            self.resetInactivityTimer()
        }

        receiveServer.onUploadCountChanged = { [weak self] count in
            guard let self else { return }
            self.activeUploadCount = count
            if count > 0 {
                self.resetInactivityTimer()
            }
        }

        receiveServer.onFileReceived = { [weak self] item in
            guard let self else { return }
            self.handleFileReceived(item)
        }

        self.server = receiveServer
        receiveServer.start()
    }

    func stopSession() {
        server?.stop()
        server = nil

        inactivityWorkItem?.cancel()
        inactivityWorkItem = nil

        isSessionActive = false
        sessionURLString = nil
        qrCodeImage = nil
        inactivityDeadline = nil
        activeUploadCount = 0
    }

    func dismissArrivalToast() {
        toastDismissTask?.cancel()
        toastDismissTask = nil
        arrivalToastFile = nil
    }

    func revealFile(_ item: ReceivedFileItem) {
        NSWorkspace.shared.activateFileViewerSelecting([item.savedURL])
    }

    static func openSaveRootInFinder() {
        let root = LocalReceiveFileStorage.rootDirectoryURL
        _ = try? LocalReceiveFileStorage.ensureDirectory(at: root)
        NSWorkspace.shared.open(root)
    }

    private func handleFileReceived(_ item: ReceivedFileItem) {
        sessionReceivedCount += 1
        receivedFiles.insert(item, at: 0)
        latestReceivedFile = item
        arrivalToastFile = item
        resetInactivityTimer()

        toastDismissTask?.cancel()
        toastDismissTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(6.0))
            guard !Task.isCancelled else { return }
            if self?.arrivalToastFile?.id == item.id {
                self?.arrivalToastFile = nil
            }
        }

        if settings.receiveNotificationSound {
            NotificationSoundPlayer.play()
        }

        if settings.receiveNotificationAlert,
           Bundle.main.bundleURL.pathExtension == "app" {
            let center = UNUserNotificationCenter.current()
            center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
                guard granted else { return }
                let content = UNMutableNotificationContent()
                content.title = "File Received"
                content.body = "\(item.filename) saved to Hello Notch/\(item.category.folderName)"
                let request = UNNotificationRequest(
                    identifier: "id.hello.notch.receive.\(item.id.uuidString)",
                    content: content,
                    trigger: nil
                )
                center.add(request) { _ in }
            }
        }
    }

    private func resetInactivityTimer() {
        inactivityWorkItem?.cancel()
        let minutes = max(1, settings.receiveAutoStopMinutes)
        let seconds = TimeInterval(minutes * 60)
        inactivityDeadline = Date().addingTimeInterval(seconds)

        let item = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, self.isSessionActive else { return }
                self.stopSession()
            }
        }
        inactivityWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: item)
    }

    private func setupLifecycleObservers() {
        let wsCenter = NSWorkspace.shared.notificationCenter
        let willSleep = wsCenter.addObserver(
            forName: NSWorkspace.willSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.stopSession()
            }
        }
        let screensDidSleep = wsCenter.addObserver(
            forName: NSWorkspace.screensDidSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.stopSession()
            }
        }
        workspaceObservers = [willSleep, screensDidSleep]

        let distCenter = DistributedNotificationCenter.default()
        let screenLocked = distCenter.addObserver(
            forName: Notification.Name("com.apple.screenIsLocked"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.stopSession()
            }
        }
        distributedObservers = [screenLocked]

        settingsCancellable = settings.objectWillChange
            .debounce(for: .milliseconds(100), scheduler: RunLoop.main)
            .sink { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    let currentTimeout = self.settings.receiveAutoStopMinutes
                    if currentTimeout != self.lastObservedTimeoutMinutes {
                        self.lastObservedTimeoutMinutes = currentTimeout
                        if self.isSessionActive {
                            self.resetInactivityTimer()
                        }
                    }
                }
            }
    }

    private static func generateSessionToken() -> String? {
        var bytes = [UInt8](repeating: 0, count: 24)
        let status = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        guard status == errSecSuccess else { return nil }
        return Data(bytes)
            .base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private static func makeQRCodeImage(from string: String) -> NSImage? {
        guard let filter = CIFilter(name: "CIQRCodeGenerator") else { return nil }
        filter.setValue(Data(string.utf8), forKey: "inputMessage")
        filter.setValue("M", forKey: "inputCorrectionLevel")
        guard let outputImage = filter.outputImage else { return nil }

        let scaled = outputImage.transformed(by: CGAffineTransform(scaleX: 10, y: 10))
        let context = CIContext(options: [.useSoftwareRenderer: false])
        guard let cgImage = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
    }

    private static func makeAppIconDataURI() -> String? {
        let source = AppIconHelper.image
        let targetSize = NSSize(width: 96, height: 96)
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(targetSize.width),
            pixelsHigh: Int(targetSize.height),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            return nil
        }
        rep.size = targetSize
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSGraphicsContext.current?.imageInterpolation = .high
        source.draw(
            in: NSRect(origin: .zero, size: targetSize),
            from: NSRect(origin: .zero, size: source.size),
            operation: .copy,
            fraction: 1.0
        )
        NSGraphicsContext.restoreGraphicsState()
        guard let pngData = rep.representation(using: .png, properties: [:]) else {
            return nil
        }
        return "data:image/png;base64,\(pngData.base64EncodedString())"
    }
}
