import AVFoundation
import Foundation
import SwiftUI

struct MirrorView: View {
    @ObservedObject var cameraManager: MirrorCameraManager
    @ObservedObject var settings: AppSettings
    @ObservedObject private var permissions = PermissionsManager.shared
    @State private var didDismissPermissionPrompt = false
    @State private var flashOpacity: Double = 0.0
    @State private var previewScale: CGFloat = 1.0
    let onPopOut: () -> Void
    let onClosePopOut: () -> Void

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(cameraManager.isSessionActive ? Color.black.opacity(0.85) : Color.primary.opacity(0.06))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.75)
                )

            content
                .scaleEffect(previewScale)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            Color.white
                .opacity(flashOpacity)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .allowsHitTesting(false)

            if cameraManager.isSessionActive && !cameraManager.isPopOutOpen {
                overlayControls
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: cameraManager.shutterFlashTrigger) { _, _ in
            flashOpacity = 0.92
            previewScale = 0.97
            withAnimation(.easeOut(duration: 0.35)) {
                flashOpacity = 0.0
            }
            withAnimation(.spring(response: 0.28, dampingFraction: 0.7)) {
                previewScale = 1.0
            }
        }
        .onAppear {
            cameraManager.refreshAuthorizationStatus()
        }
        .onDisappear {
            cameraManager.setNotchMirrorActive(false)
        }
    }

    @ViewBuilder
    private var content: some View {
        if !permissions.isCameraGranted && !didDismissPermissionPrompt {
            NotchCompletionView(
                icon: "camera",
                tint: settings.accentColor.color,
                title: "Camera Required",
                subtitlePrefix: "Grant permission in macOS to preview ",
                subtitleHighlight: "Mirror",
                subtitleSuffix: ".",
                primaryTitle: "Grant Access",
                primaryForeground: .white,
                primaryAction: {
                    if permissions.isCameraNotDetermined {
                        permissions.requestCamera { granted in
                            if granted {
                                cameraManager.refreshAuthorizationStatus()
                            }
                        }
                    } else {
                        permissions.openCameraSettings()
                    }
                },
                dismissAction: {
                    didDismissPermissionPrompt = true
                }
            )
        } else if cameraManager.isPopOutOpen {
            VStack(spacing: 10) {
                Image(systemName: "macwindow")
                    .font(.system(size: 26, weight: .light))
                    .foregroundStyle(settings.accentColor.color)

                Text("Mirror is open in a Pop Out window")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.primary.opacity(0.9))

                HStack(spacing: 8) {
                    Button {
                        onPopOut()
                    } label: {
                        Label("Show Pop Out", systemImage: "arrow.up.forward.app")
                            .font(.system(size: 11.5, weight: .semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                    }
                    .buttonStyle(HoverCapsuleButtonStyle(
                        normalBackground: settings.accentColor.color,
                        hoverBackground: settings.accentColor.color.opacity(0.86),
                        normalForeground: .white,
                        hoverForeground: .white
                    ))
                    .help("Bring the Mirror Pop Out window to the front")

                    Button {
                        onClosePopOut()
                    } label: {
                        Text("Close Pop Out")
                            .font(.system(size: 11.5, weight: .medium))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                    }
                    .buttonStyle(HoverCapsuleButtonStyle(
                        normalBackground: Color.primary.opacity(0.10),
                        hoverBackground: Color.red.opacity(0.50),
                        normalForeground: .primary.opacity(0.86),
                        hoverForeground: .primary
                    ))
                    .help("Close the Pop Out window and turn off camera")
                }
            }
            .padding(12)
            .multilineTextAlignment(.center)
        } else if !cameraManager.isSessionActive {
            idleState
        } else {
            switch cameraManager.authorizationState {
            case .denied:
                deniedState
            case .unavailable:
                unavailableState
            case .unknown:
                permissionPromptState
            case .authorized:
                if let session = cameraManager.session {
                    MirrorPreviewView(session: session, isMirrored: settings.mirrorHorizontalFlip)
                } else {
                    ProgressView()
                        .controlSize(.small)
                }
            }
        }
    }

    private var idleState: some View {
        VStack(spacing: 10) {
            Image(systemName: "camera.fill")
                .font(.system(size: 26, weight: .light))
                .foregroundStyle(.primary.opacity(0.75))

            Text("Camera is off to save battery and privacy.")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.primary.opacity(0.82))

            HStack(spacing: 8) {
                Button {
                    cameraManager.setNotchMirrorActive(true)
                } label: {
                    Label("Open Camera", systemImage: "video.fill")
                        .font(.system(size: 11.5, weight: .semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                }
                .buttonStyle(HoverCapsuleButtonStyle(
                    normalBackground: settings.accentColor.color,
                    hoverBackground: settings.accentColor.color.opacity(0.86),
                    normalForeground: .white,
                    hoverForeground: .white
                ))
                .help("Turn on the camera preview inside Hello Notch")

                Button {
                    onPopOut()
                } label: {
                    Label("Pop Out", systemImage: "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 11.5, weight: .medium))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                }
                .buttonStyle(HoverCapsuleButtonStyle())
                .help("Pop Out")
            }
        }
        .padding(12)
        .multilineTextAlignment(.center)
    }

    private var deniedState: some View {
        VStack(spacing: 8) {
            Image(systemName: "video.slash")
                .font(.system(size: 24, weight: .light))
                .foregroundStyle(.primary.opacity(0.65))

            Text("Camera access is denied for Hello Notch.")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.primary.opacity(0.9))

            HStack(spacing: 8) {
                Button {
                    cameraManager.openCameraPrivacySettings()
                } label: {
                    Text("Open Camera Settings")
                        .font(.system(size: 11.5, weight: .semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                }
                .buttonStyle(HoverCapsuleButtonStyle(
                    normalBackground: settings.accentColor.color,
                    hoverBackground: settings.accentColor.color.opacity(0.86),
                    normalForeground: .white,
                    hoverForeground: .white
                ))
                .help("Open System Settings → Privacy & Security → Camera")

                Button {
                    cameraManager.refreshAuthorizationStatus()
                } label: {
                    Text("Retry")
                        .font(.system(size: 11.5, weight: .medium))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                }
                .buttonStyle(HoverCapsuleButtonStyle())
                .help("Re-check camera permission status")
            }
        }
        .padding(12)
        .multilineTextAlignment(.center)
    }

    private var unavailableState: some View {
        VStack(spacing: 6) {
            Image(systemName: "camera")
                .font(.system(size: 24, weight: .light))
                .foregroundStyle(.primary.opacity(0.5))
            Text("No camera detected on this Mac.")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.primary.opacity(0.75))
        }
    }

    private var permissionPromptState: some View {
        VStack(spacing: 8) {
            Image(systemName: "camera.fill")
                .font(.system(size: 24, weight: .light))
                .foregroundStyle(.primary.opacity(0.75))
            Text("Allow camera access to use Mirror.")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.primary.opacity(0.9))
            Button {
                cameraManager.requestPermission()
            } label: {
                Text("Allow Camera Permission")
                    .font(.system(size: 11.5, weight: .semibold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
            }
            .buttonStyle(HoverCapsuleButtonStyle(
                normalBackground: settings.accentColor.color,
                hoverBackground: settings.accentColor.color.opacity(0.86),
                normalForeground: .white,
                hoverForeground: .white
            ))
            .help("Request macOS camera permission for Mirror")
        }
        .padding(12)
        .multilineTextAlignment(.center)
    }

    private var overlayControls: some View {
        MirrorActiveOverlay(
            cameraManager: cameraManager,
            settings: settings,
            isPopOut: false,
            onTogglePopOut: {
                cameraManager.setNotchMirrorActive(false)
                onPopOut()
            },
            onStopCamera: {
                cameraManager.setNotchMirrorActive(false)
            }
        )
    }
}

struct MirrorActiveOverlay: View {
    @ObservedObject var cameraManager: MirrorCameraManager
    @ObservedObject var settings: AppSettings
    let isPopOut: Bool
    let onTogglePopOut: () -> Void
    let onStopCamera: () -> Void

    private var activeCameraName: String {
        if let id = cameraManager.selectedCameraID,
           let device = cameraManager.availableCameras.first(where: { $0.uniqueID == id }) {
            return device.localizedName
        }
        return cameraManager.availableCameras.first?.localizedName ?? "Camera"
    }

    private var shortCameraName: String {
        activeCameraName
            .replacingOccurrences(of: " Camera", with: "")
            .replacingOccurrences(of: " HD", with: "")
    }

    var body: some View {
        VStack(spacing: 6) {
            Spacer()

            if let feedback = cameraManager.snapshotFeedback {
                Text(feedback)
                    .font(.system(size: isPopOut ? 11.5 : 10, weight: .semibold))
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 3.5)
                    .background(Capsule().fill(Color.green.opacity(0.85)))
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }

            HStack(spacing: isPopOut ? 10 : 8) {
                Menu {
                    ForEach(cameraManager.availableCameras, id: \.uniqueID) { device in
                        Button {
                            cameraManager.selectCamera(id: device.uniqueID)
                        } label: {
                            HStack {
                                Text(device.localizedName)
                                if cameraManager.selectedCameraID == device.uniqueID {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "camera")
                            .font(.system(size: isPopOut ? 12 : 11, weight: .medium))
                        Text(shortCameraName)
                            .font(.system(size: isPopOut ? 12 : 11, weight: .medium))
                            .lineLimit(1)
                        Image(systemName: "chevron.down")
                            .font(.system(size: isPopOut ? 10 : 9, weight: .semibold))
                            .foregroundStyle(.primary.opacity(0.85))
                    }
                    .foregroundStyle(.primary)
                    .padding(.leading, 4)
                    .padding(.trailing, 4)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Switch Camera")

                Rectangle()
                    .fill(Color.primary.opacity(0.16))
                    .frame(width: 1, height: isPopOut ? 18 : 15)

                Button {
                    cameraManager.copySnapshot(isMirrored: settings.mirrorHorizontalFlip)
                } label: {
                    Image(systemName: "camera.fill")
                        .font(.system(size: isPopOut ? 11.5 : 10, weight: .semibold))
                        .foregroundStyle(.primary)
                        .frame(width: isPopOut ? 30 : 25, height: isPopOut ? 30 : 25)
                }
                .buttonStyle(HoverCircleIconButtonStyle(
                    normalBackground: Color.primary.opacity(0.12),
                    hoverBackground: Color.primary.opacity(0.22)
                ))
                .help("Take a photo (copy & save to Pictures/Hello Notch)")

                Button {
                    settings.mirrorHorizontalFlip.toggle()
                } label: {
                    Image(systemName: "arrow.left.and.right.righttriangle.left.righttriangle.right")
                        .font(.system(size: isPopOut ? 12 : 10.5, weight: .semibold))
                        .foregroundStyle(.primary)
                        .frame(width: isPopOut ? 30 : 25, height: isPopOut ? 30 : 25)
                }
                .buttonStyle(HoverCircleIconButtonStyle(
                    normalBackground: settings.mirrorHorizontalFlip
                        ? Color(red: 0.039, green: 0.518, blue: 1.0)
                        : Color.primary.opacity(0.12),
                    hoverBackground: settings.mirrorHorizontalFlip
                        ? Color(red: 0.039, green: 0.518, blue: 1.0).opacity(0.85)
                        : Color.primary.opacity(0.22)
                ))
                .help("Toggle horizontal mirroring")

                Button {
                    onTogglePopOut()
                } label: {
                    Image(systemName: isPopOut
                        ? "arrow.down.right.and.arrow.up.left"
                        : "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: isPopOut ? 11.5 : 10, weight: .semibold))
                        .foregroundStyle(.primary)
                        .frame(width: isPopOut ? 30 : 25, height: isPopOut ? 30 : 25)
                }
                .buttonStyle(HoverCircleIconButtonStyle(
                    normalBackground: Color.primary.opacity(0.12),
                    hoverBackground: Color.primary.opacity(0.22)
                ))
                .help(isPopOut ? "Close Pop Out" : "Pop Out")

                Rectangle()
                    .fill(Color.primary.opacity(0.16))
                    .frame(width: 1, height: isPopOut ? 18 : 15)

                Button {
                    onStopCamera()
                } label: {
                    Image(systemName: "video.slash")
                        .font(.system(size: isPopOut ? 12 : 10.5, weight: .semibold))
                        .foregroundStyle(.primary)
                        .frame(width: isPopOut ? 30 : 25, height: isPopOut ? 30 : 25)
                }
                .buttonStyle(HoverCircleIconButtonStyle(
                    normalBackground: Color(red: 0.85, green: 0.24, blue: 0.30),
                    hoverBackground: Color(red: 0.92, green: 0.29, blue: 0.35)
                ))
                .help("Turn Off Camera")
            }
            .padding(.horizontal, isPopOut ? 12 : 10)
            .padding(.vertical, isPopOut ? 7 : 5)
            .background(
                Capsule(style: .continuous)
                    .fill(Color.black.opacity(0.68))
            )
            .environment(\.colorScheme, .dark)
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.5)
            )
        }
        .padding(isPopOut ? 14 : 10)
    }
}
