import AVFoundation
import SwiftUI
import UserNotifications

struct PermissionsPreferencesView: View {
    @ObservedObject private var permissions = PermissionsManager.shared

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                PermissionCardView(kind: .camera)
                PermissionCardView(kind: .notifications)

                HStack(alignment: .top, spacing: 14) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(Color.primary.opacity(0.05))
                            .overlay(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .strokeBorder(Color.primary.opacity(0.14), lineWidth: 1)
                            )
                        Image(systemName: "checkmark.shield")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(.primary.opacity(0.9))
                    }
                    .frame(width: 36, height: 36)
                    .padding(.top, 2)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Privacy-First Design")
                            .font(.system(size: 12, weight: .semibold))
                        Text("Hello Notch does not require Accessibility, Location Services, Contacts, Screen Recording, or Bluetooth permissions.")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    Button {
                        permissions.refresh()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 10.5, weight: .semibold))
                            Text("Refresh")
                                .font(.system(size: 11.5, weight: .medium))
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                    }
                    .buttonStyle(HoverCapsuleButtonStyle(
                        normalBackground: Color.primary.opacity(0.07),
                        hoverBackground: Color.primary.opacity(0.16),
                        normalForeground: .primary.opacity(0.9),
                        hoverForeground: .primary
                    ))
                    .frame(maxHeight: .infinity, alignment: .center)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.primary.opacity(0.03))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                )
                .padding(.top, 4)
            }
            .padding(20)
        }
        .onAppear {
            permissions.refresh()
        }
    }
}

struct PermissionCardView: View {
    enum Kind {
        case camera
        case notifications
    }

    let kind: Kind
    var embeddedInForm: Bool = false
    @ObservedObject private var permissions = PermissionsManager.shared

    private var icon: String {
        kind == .camera ? "camera" : "bell"
    }

    private var title: String {
        kind == .camera ? "Camera" : "Notifications"
    }

    private var description: String {
        kind == .camera
            ? "Mirror only · strictly on-demand, never auto-starts."
            : "Timers, Prayer Times, Hydration, Caffeine & Battery alerts."
    }

    private var tutorialText: String {
        kind == .camera
            ? "System Settings › Privacy & Security › Camera › Hello Notch"
            : "System Settings › Notifications › Hello Notch › Allow"
    }

    private var isGranted: Bool {
        kind == .camera ? permissions.isCameraGranted : permissions.isNotificationsGranted
    }

    private var statusText: String {
        switch kind {
        case .camera:
            switch permissions.cameraStatus {
            case .authorized: return "Granted"
            default: return "Not Granted"
            }
        case .notifications:
            switch permissions.notificationStatus {
            case .authorized, .provisional: return "Granted"
            case .denied: return "Not Granted"
            case .notDetermined: return "Optional"
            @unknown default: return "Optional"
            }
        }
    }

    private var statusColor: Color {
        switch kind {
        case .camera:
            return permissions.isCameraGranted ? .green : .orange
        case .notifications:
            switch permissions.notificationStatus {
            case .authorized, .provisional: return .green
            case .denied: return .orange
            default: return .secondary
            }
        }
    }

    private var actionTitle: String? {
        switch kind {
        case .camera:
            switch permissions.cameraStatus {
            case .authorized: return nil
            case .notDetermined: return "Request"
            default: return "Open Settings"
            }
        case .notifications:
            switch permissions.notificationStatus {
            case .authorized, .provisional: return nil
            case .notDetermined: return "Request"
            default: return "Open Settings"
            }
        }
    }

    private func handleAction() {
        switch kind {
        case .camera:
            if permissions.cameraStatus == .notDetermined {
                permissions.requestCamera()
            } else {
                permissions.openCameraSettings()
            }
        case .notifications:
            if permissions.notificationStatus == .notDetermined {
                permissions.requestNotifications()
            } else {
                permissions.openNotificationsSettings()
            }
        }
    }

    private var compactSubtitle: String {
        kind == .camera
            ? "On-demand · never auto-starts"
            : "Alert notifications enabled"
    }

    var body: some View {
        Group {
            if embeddedInForm && isGranted {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.system(size: 13, weight: .regular))
                            .foregroundStyle(.primary)
                        Text(compactSubtitle)
                            .font(.system(size: 11, weight: .regular))
                            .foregroundStyle(.secondary)
                    }

                    Spacer(minLength: 12)

                    HStack(spacing: 5) {
                        Circle()
                            .fill(Color.green)
                            .frame(width: 6, height: 6)
                        Text("Granted")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.green)
                    }
                }
                .padding(.horizontal, 0)
                .padding(.vertical, 2)
            } else {
                fullCardBody
            }
        }
        .onAppear {
            if embeddedInForm {
                permissions.refresh()
            }
        }
    }

    private var fullCardBody: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 14) {
                if !embeddedInForm {
                    ZStack {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(Color.primary.opacity(0.05))
                            .overlay(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .strokeBorder(Color.primary.opacity(0.14), lineWidth: 1)
                            )
                        Image(systemName: icon)
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(.primary.opacity(0.9))
                    }
                    .frame(width: 36, height: 36)
                    .padding(.top, 2)
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(title)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.primary)
                        HStack(spacing: 5) {
                            Circle()
                                .fill(statusColor)
                                .frame(width: 6, height: 6)
                            Text(statusText)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(statusColor)
                        }
                    }

                    Text(description)
                        .font(.system(size: 11, weight: .regular))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(tutorialText)
                        .font(.system(size: 10.5, weight: .regular, design: .monospaced))
                        .foregroundStyle(.secondary.opacity(0.7))
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 2)
                }

                Spacer(minLength: 0)
            }

            if !isGranted, let actionTitle {
                HStack {
                    Spacer()
                    Button(action: handleAction) {
                        Text(actionTitle)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 6.5)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(Color(red: 0.039, green: 0.518, blue: 1.0))
                            )
                    }
                    .buttonStyle(.plain)
                    .pointerOnHover()
                }
            }
        }
        .padding(.horizontal, embeddedInForm ? 0 : 16)
        .padding(.vertical, embeddedInForm ? 4 : 14)
        .background(
            Group {
                if !embeddedInForm {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.primary.opacity(0.035))
                }
            }
        )
        .overlay(
            Group {
                if !embeddedInForm {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.10), lineWidth: 1)
                }
            }
        )
    }
}
