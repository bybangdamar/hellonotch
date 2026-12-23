import AppKit
import AVFoundation
import SwiftUI
import UserNotifications

struct PermissionsPreferencesView: View {
    @State private var cameraStatus: AVAuthorizationStatus = AVCaptureDevice.authorizationStatus(for: .video)
    @State private var notificationStatus: UNAuthorizationStatus = .notDetermined

    var body: some View {
        Form {
            Section("System Permissions") {
                permissionRow(
                    icon: "camera.fill",
                    iconColor: .pink,
                    title: "Camera",
                    description: "Used strictly on-demand inside the Mirror module. Camera never starts automatically.",
                    tutorialText: "System Settings → Privacy & Security → Camera → enable NotchZone",
                    statusText: cameraStatusLabel,
                    statusColor: cameraStatusColor,
                    isGranted: cameraStatus == .authorized,
                    actionTitle: cameraActionTitle,
                    action: handleCameraAction
                )

                permissionRow(
                    icon: "bell.badge.fill",
                    iconColor: .orange,
                    title: "Notifications",
                    description: "Used for Timers, Prayer Times, Hydration, and Battery alert notifications.",
                    tutorialText: "System Settings → Notifications → NotchZone → Allow Notifications",
                    statusText: notificationStatusLabel,
                    statusColor: notificationStatusColor,
                    isGranted: notificationStatus == .authorized || notificationStatus == .provisional,
                    actionTitle: notificationActionTitle,
                    action: handleNotificationAction
                )
            }

            Section("Not Required") {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.shield.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(.green)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Privacy-First Design")
                            .font(.system(size: 12.5, weight: .semibold))
                        Text("NotchZone does not require Location Services, Accessibility, Contacts, or Screen Recording permissions.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 2)
            }

            Section {
                HStack {
                    Text("Changed a permission in System Settings?")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Refresh Status") {
                        refreshStatuses()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
        }
        .formStyle(.grouped)
        .padding(.horizontal, 6)
        .onAppear {
            refreshStatuses()
        }
    }

    // MARK: - Row Component

    private func permissionRow(
        icon: String,
        iconColor: Color,
        title: String,
        description: String,
        tutorialText: String,
        statusText: String,
        statusColor: Color,
        isGranted: Bool,
        actionTitle: String?,
        action: @escaping () -> Void
    ) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(iconColor)
                )

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                    Text(statusText)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(statusColor)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            Capsule()
                                .fill(statusColor.opacity(0.14))
                        )
                }
                Text(description)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 4) {
                    Image(systemName: "info.circle")
                        .font(.system(size: 10))
                    Text(tutorialText)
                        .font(.system(size: 10.5, weight: .medium))
                }
                .foregroundStyle(.secondary.opacity(0.85))
                .padding(.top, 1)
            }

            Spacer(minLength: 8)

            if !isGranted, let actionTitle {
                Button(actionTitle, action: action)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
            }
        }
        .padding(.vertical, 4)
    }

    // MARK: - Camera Helpers

    private var cameraStatusLabel: String {
        switch cameraStatus {
        case .authorized: return "Allowed"
        case .denied: return "Denied"
        case .restricted: return "Restricted"
        case .notDetermined: return "Not Requested"
        @unknown default: return "Unknown"
        }
    }

    private var cameraStatusColor: Color {
        switch cameraStatus {
        case .authorized: return .green
        case .denied, .restricted: return .red
        case .notDetermined: return .orange
        @unknown default: return .secondary
        }
    }

    private var cameraActionTitle: String? {
        switch cameraStatus {
        case .authorized: return nil
        case .notDetermined: return "Allow"
        case .denied, .restricted: return "Open Settings"
        @unknown default: return "Open Settings"
        }
    }

    private func handleCameraAction() {
        switch cameraStatus {
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { _ in
                DispatchQueue.main.async {
                    refreshStatuses()
                }
            }
        case .denied, .restricted:
            openPrivacyURL("x-apple.systempreferences:com.apple.preference.security?Privacy_Camera")
        default:
            break
        }
    }

    // MARK: - Notification Helpers

    private var notificationStatusLabel: String {
        switch notificationStatus {
        case .authorized, .provisional, .ephemeral: return "Allowed"
        case .denied: return "Denied"
        case .notDetermined: return "Not Requested"
        @unknown default: return "Unknown"
        }
    }

    private var notificationStatusColor: Color {
        switch notificationStatus {
        case .authorized, .provisional, .ephemeral: return .green
        case .denied: return .red
        case .notDetermined: return .orange
        @unknown default: return .secondary
        }
    }

    private var notificationActionTitle: String? {
        switch notificationStatus {
        case .authorized, .provisional, .ephemeral: return nil
        case .notDetermined: return "Allow"
        case .denied: return "Open Settings"
        @unknown default: return "Open Settings"
        }
    }

    private func handleNotificationAction() {
        switch notificationStatus {
        case .notDetermined:
            guard Bundle.main.bundleURL.pathExtension == "app" else { return }
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in
                DispatchQueue.main.async {
                    refreshStatuses()
                }
            }
        case .denied:
            openPrivacyURL("x-apple.systempreferences:com.apple.Notifications-Settings.extension")
        default:
            break
        }
    }

    // MARK: - Refresh & System Settings

    private func refreshStatuses() {
        cameraStatus = AVCaptureDevice.authorizationStatus(for: .video)
        guard Bundle.main.bundleURL.pathExtension == "app" else { return }
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            DispatchQueue.main.async {
                notificationStatus = settings.authorizationStatus
            }
        }
    }

    private func openPrivacyURL(_ urlString: String) {
        guard let url = URL(string: urlString) else { return }
        NSWorkspace.shared.open(url)
    }
}
