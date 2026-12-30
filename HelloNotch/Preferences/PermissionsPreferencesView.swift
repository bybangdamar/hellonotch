import AVFoundation
import ServiceManagement
import SwiftUI
import UserNotifications

struct PermissionsPreferencesView: View {
    @ObservedObject private var permissions = PermissionsManager.shared
    @State private var refreshSpinDegrees: Double = 0
    @State private var isRefreshing = false
    @State private var showRefreshed = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Privacy-First Design")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(.primary)
                        Text("All permissions below are optional — Hello Notch works without them, and macOS only asks when you use a feature that needs one.")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                            .lineSpacing(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 8)
                    Button {
                        guard !isRefreshing else { return }
                        isRefreshing = true
                        showRefreshed = false
                        permissions.refresh()
                        withAnimation(.easeInOut(duration: 0.45)) {
                            refreshSpinDegrees += 360
                        }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                            isRefreshing = false
                            withAnimation(.easeOut(duration: 0.18)) {
                                showRefreshed = true
                            }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) {
                                withAnimation(.easeOut(duration: 0.18)) {
                                    showRefreshed = false
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: showRefreshed ? "checkmark" : "arrow.clockwise")
                                .font(.system(size: 10.5, weight: .semibold))
                                .rotationEffect(.degrees(showRefreshed ? 0 : refreshSpinDegrees))
                            Text(showRefreshed ? "Updated" : "Refresh")
                                .font(.system(size: 11.5, weight: .medium))
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                    }
                    .buttonStyle(HoverCapsuleButtonStyle(
                        normalBackground: Color.primary.opacity(0.07),
                        hoverBackground: Color.primary.opacity(0.16),
                        normalForeground: showRefreshed ? .green : .primary.opacity(0.9),
                        hoverForeground: showRefreshed ? .green : .primary
                    ))
                    .disabled(isRefreshing)
                }
                .padding(.bottom, 2)

                VStack(alignment: .leading, spacing: 10) {
                    Text("OPTIONAL PERMISSIONS")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(.leading, 4)

                    PermissionCardView(kind: .camera)
                    PermissionCardView(kind: .localNetwork)
                    PermissionCardView(kind: .notifications)
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("SYSTEM INTEGRATION")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(.leading, 4)

                    PermissionCardView(kind: .loginItems)
                }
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
        case localNetwork
        case notifications
        case loginItems
    }

    let kind: Kind
    var embeddedInForm: Bool = false
    @ObservedObject private var permissions = PermissionsManager.shared

    private var icon: String {
        switch kind {
        case .camera: return "camera"
        case .localNetwork: return "wifi"
        case .notifications: return "bell"
        case .loginItems: return "power"
        }
    }

    private var title: String {
        switch kind {
        case .camera: return "Camera"
        case .localNetwork: return "Local Network"
        case .notifications: return "Notifications"
        case .loginItems: return "Launch at Login"
        }
    }

    private var description: String {
        switch kind {
        case .camera:
            return "Optional · Used only for the Mirror preview or Pop Out window. Strictly on-demand — never runs in the background or auto-starts."
        case .localNetwork:
            return "Optional · Used only when you start a Scan to Send (Wi-Fi Receive) session to accept files from nearby devices on the same Wi-Fi. macOS prompts automatically on first use; status cannot be checked silently."
        case .notifications:
            return "Optional · Delivers alerts for Timers, Prayer Times, Hydration, Caffeine, and Battery status."
        case .loginItems:
            return "Optional · Automatically starts Hello Notch when you sign in to your Mac."
        }
    }

    private var tutorialText: String {
        switch kind {
        case .camera:
            return "System Settings › Privacy & Security › Camera › Hello Notch"
        case .localNetwork:
            return "System Settings › Privacy & Security › Local Network › Hello Notch"
        case .notifications:
            return "System Settings › Notifications › Hello Notch › Allow"
        case .loginItems:
            return "System Settings › General › Login Items & Extensions › Hello Notch"
        }
    }

    private var isGranted: Bool {
        switch kind {
        case .camera: return permissions.isCameraGranted
        case .localNetwork: return false
        case .notifications: return permissions.isNotificationsGranted
        case .loginItems: return permissions.isLoginItemEnabled
        }
    }

    private var statusText: String {
        switch kind {
        case .camera:
            switch permissions.cameraStatus {
            case .authorized: return "Granted"
            case .notDetermined: return "Optional"
            default: return "Not Granted"
            }
        case .localNetwork:
            return "On-Demand"
        case .notifications:
            switch permissions.notificationStatus {
            case .authorized, .provisional: return "Granted"
            case .denied: return "Not Granted"
            case .notDetermined: return "Optional"
            @unknown default: return "Optional"
            }
        case .loginItems:
            switch permissions.loginItemStatus {
            case .enabled: return "Granted"
            case .requiresApproval: return "Not Granted"
            default: return "Optional"
            }
        }
    }

    private var statusColor: Color {
        switch kind {
        case .camera:
            switch permissions.cameraStatus {
            case .authorized: return .green
            case .notDetermined: return .secondary
            default: return .orange
            }
        case .localNetwork:
            return .secondary
        case .notifications:
            switch permissions.notificationStatus {
            case .authorized, .provisional: return .green
            case .denied: return .orange
            default: return .secondary
            }
        case .loginItems:
            switch permissions.loginItemStatus {
            case .enabled: return .green
            case .requiresApproval: return .orange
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
        case .localNetwork:
            return "Open Settings"
        case .notifications:
            switch permissions.notificationStatus {
            case .authorized, .provisional: return nil
            case .notDetermined: return "Request"
            default: return "Open Settings"
            }
        case .loginItems:
            switch permissions.loginItemStatus {
            case .enabled: return nil
            case .requiresApproval: return "Open Settings"
            default: return "Request"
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
        case .localNetwork:
            permissions.openLocalNetworkSettings()
        case .notifications:
            if permissions.notificationStatus == .notDetermined {
                permissions.requestNotifications()
            } else {
                permissions.openNotificationsSettings()
            }
        case .loginItems:
            if permissions.loginItemStatus == .requiresApproval {
                permissions.openLoginItemsSettings()
            } else {
                permissions.requestLoginItem()
            }
        }
    }

    private var compactSubtitle: String {
        switch kind {
        case .camera: return "On-demand · never auto-starts"
        case .localNetwork: return "On-demand · Wi-Fi Receive only"
        case .notifications: return "Alert notifications enabled"
        case .loginItems: return "Starts automatically on sign in"
        }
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
