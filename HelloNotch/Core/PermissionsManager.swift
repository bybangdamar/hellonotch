import AppKit
import AVFoundation
import Combine
import ServiceManagement
import SwiftUI
import UserNotifications

final class PermissionsManager: ObservableObject {
    static let shared = PermissionsManager()

    @Published private(set) var cameraStatus: AVAuthorizationStatus = AVCaptureDevice.authorizationStatus(for: .video)
    @Published private(set) var notificationStatus: UNAuthorizationStatus = .notDetermined
    @Published private(set) var loginItemStatus: SMAppService.Status = SMAppService.mainApp.status

    private var activeObserver: NSObjectProtocol?

    var isCameraGranted: Bool {
        cameraStatus == .authorized
    }

    var isCameraNotDetermined: Bool {
        cameraStatus == .notDetermined
    }

    var isNotificationsGranted: Bool {
        notificationStatus == .authorized || notificationStatus == .provisional
    }

    var isNotificationsNotDetermined: Bool {
        notificationStatus == .notDetermined
    }

    var isLoginItemEnabled: Bool {
        loginItemStatus == .enabled
    }

    var isLoginItemRequiresApproval: Bool {
        loginItemStatus == .requiresApproval
    }

    private init() {
        refresh()
        activeObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.refresh()
        }
    }

    deinit {
        if let activeObserver {
            NotificationCenter.default.removeObserver(activeObserver)
        }
    }

    /// Reads current permission states without triggering any macOS dialogs.
    func refresh() {
        let cam = AVCaptureDevice.authorizationStatus(for: .video)
        let login = SMAppService.mainApp.status
        if Thread.isMainThread {
            cameraStatus = cam
            loginItemStatus = login
        } else {
            DispatchQueue.main.async {
                self.cameraStatus = cam
                self.loginItemStatus = login
            }
        }

        guard Bundle.main.bundleURL.pathExtension == "app" else { return }
        UNUserNotificationCenter.current().getNotificationSettings { [weak self] settings in
            DispatchQueue.main.async {
                self?.notificationStatus = settings.authorizationStatus
            }
        }
    }

    // MARK: - Just-in-Time Requests

    func requestCamera(completion: ((Bool) -> Void)? = nil) {
        let current = AVCaptureDevice.authorizationStatus(for: .video)
        switch current {
        case .authorized:
            refresh()
            completion?(true)
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    self?.refresh()
                    completion?(granted)
                }
            }
        case .denied, .restricted:
            refresh()
            completion?(false)
        @unknown default:
            refresh()
            completion?(false)
        }
    }

    func requestNotifications(completion: ((Bool) -> Void)? = nil) {
        guard Bundle.main.bundleURL.pathExtension == "app" else {
            completion?(false)
            return
        }
        UNUserNotificationCenter.current().getNotificationSettings { [weak self] settings in
            switch settings.authorizationStatus {
            case .authorized, .provisional:
                DispatchQueue.main.async {
                    self?.refresh()
                    completion?(true)
                }
            case .notDetermined:
                UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, _ in
                    DispatchQueue.main.async {
                        self?.refresh()
                        completion?(granted)
                    }
                }
            case .denied:
                DispatchQueue.main.async {
                    self?.refresh()
                    completion?(false)
                }
            @unknown default:
                DispatchQueue.main.async {
                    self?.refresh()
                    completion?(false)
                }
            }
        }
    }

    func requestLoginItem() {
        do {
            try SMAppService.mainApp.register()
        } catch {
            // If macOS blocks registration (e.g. not in /Applications or requires approval), open Login Items settings.
            openLoginItemsSettings()
        }
        refresh()
    }

    func unregisterLoginItem() {
        try? SMAppService.mainApp.unregister()
        refresh()
    }

    // MARK: - System Settings Deep Links

    func openLoginItemsSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }

    func openCameraSettings() {
        openURL("x-apple.systempreferences:com.apple.preference.security?Privacy_Camera")
    }

    func openLocalNetworkSettings() {
        openURL("x-apple.systempreferences:com.apple.preference.security?Privacy_LocalNetwork")
    }

    func openNotificationsSettings() {
        openURL("x-apple.systempreferences:com.apple.Notifications-Settings.extension")
    }

    private func openURL(_ string: String) {
        guard let url = URL(string: string) else { return }
        NSWorkspace.shared.open(url)
    }
}

// MARK: - Reusable Inline Badge for Preferences -> Modules

enum ModulePermissionKind {
    case none
    case camera
    case notificationsOptional
}

struct ModulePermissionBadge: View {
    let kind: ModulePermissionKind
    @ObservedObject private var permissions = PermissionsManager.shared

    var body: some View {
        switch kind {
        case .none:
            badgeLabel(
                text: "No extra permissions",
                icon: "checkmark.shield.fill",
                color: .green
            )

        case .camera:
            if permissions.isCameraGranted {
                badgeLabel(
                    text: "Camera granted",
                    icon: "checkmark.circle.fill",
                    color: .green
                )
            } else {
                HStack(spacing: 8) {
                    badgeLabel(
                        text: permissions.cameraStatus == .notDetermined ? "Requires Camera" : "Permission required",
                        icon: "camera.fill",
                        color: .orange
                    )
                    Button("Grant Access") {
                        if permissions.cameraStatus == .notDetermined {
                            permissions.requestCamera()
                        } else {
                            permissions.openCameraSettings()
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }
            }

        case .notificationsOptional:
            if permissions.isNotificationsGranted {
                badgeLabel(
                    text: "Notifications granted",
                    icon: "checkmark.circle.fill",
                    color: .green
                )
            } else {
                HStack(spacing: 8) {
                    badgeLabel(
                        text: "Notifications (Optional)",
                        icon: "bell.badge",
                        color: .secondary
                    )
                    Button("Grant Access") {
                        if permissions.notificationStatus == .notDetermined {
                            permissions.requestNotifications()
                        } else {
                            permissions.openNotificationsSettings()
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }
            }
        }
    }

    private func badgeLabel(text: String, icon: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 9.5, weight: .semibold))
            Text(text)
                .font(.system(size: 10, weight: .semibold))
        }
        .foregroundStyle(color)
        .padding(.horizontal, 7)
        .padding(.vertical, 2.5)
        .background(
            Capsule()
                .fill(color.opacity(0.13))
        )
    }
}
