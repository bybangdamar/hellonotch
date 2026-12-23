import Foundation
import SwiftUI

struct MirrorView: View {
    @ObservedObject var cameraManager: MirrorCameraManager
    @ObservedObject var settings: AppSettings
    let onPopOut: () -> Void
    let onClosePopOut: () -> Void

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.black.opacity(0.65))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.75)
                )

            content
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            if cameraManager.isSessionActive && !cameraManager.isPopOutOpen {
                overlayControls
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            cameraManager.refreshAuthorizationStatus()
        }
        .onDisappear {
            cameraManager.setNotchMirrorActive(false)
        }
    }

    @ViewBuilder
    private var content: some View {
        if cameraManager.isPopOutOpen {
            VStack(spacing: 10) {
                Image(systemName: "macwindow")
                    .font(.system(size: 26, weight: .light))
                    .foregroundStyle(settings.accentColor.color)

                Text("Mirror is open in a Pop Out window")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.9))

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
                        normalBackground: Color.white.opacity(0.10),
                        hoverBackground: Color.red.opacity(0.50),
                        normalForeground: .white.opacity(0.86),
                        hoverForeground: .white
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
                .foregroundStyle(.white.opacity(0.75))

            Text("Camera is off to save battery and privacy.")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white.opacity(0.82))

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
                .help("Turn on the camera preview inside NotchZone")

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
                .foregroundStyle(.white.opacity(0.65))

            Text("Camera access is denied for NotchZone.")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white.opacity(0.9))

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
                .foregroundStyle(.white.opacity(0.5))
            Text("No camera detected on this Mac.")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white.opacity(0.75))
        }
    }

    private var permissionPromptState: some View {
        VStack(spacing: 8) {
            Image(systemName: "camera.fill")
                .font(.system(size: 24, weight: .light))
                .foregroundStyle(.white.opacity(0.75))
            Text("Allow camera access to use Mirror.")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white.opacity(0.9))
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
        VStack {
            HStack {
                Spacer()
                HStack(spacing: 6) {
                    Button {
                        cameraManager.setNotchMirrorActive(false)
                    } label: {
                        Image(systemName: "video.slash.fill")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.white)
                            .frame(width: 26, height: 26)
                    }
                    .buttonStyle(HoverCircleIconButtonStyle(
                        normalBackground: Color.black.opacity(0.60),
                        hoverBackground: Color.red.opacity(0.72)
                    ))
                    .help("Turn Off Camera")

                    Button {
                        settings.mirrorHorizontalFlip.toggle()
                    } label: {
                        Image(systemName: "arrow.left.and.right.righttriangle.left.righttriangle.right")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(settings.mirrorHorizontalFlip ? settings.accentColor.color : .white)
                            .frame(width: 26, height: 26)
                    }
                    .buttonStyle(HoverCircleIconButtonStyle(
                        normalBackground: Color.black.opacity(0.60),
                        hoverBackground: Color.white.opacity(0.24)
                    ))
                    .help("Toggle horizontal mirroring")

                    Button {
                        cameraManager.setNotchMirrorActive(false)
                        onPopOut()
                    } label: {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.white)
                            .frame(width: 26, height: 26)
                    }
                    .buttonStyle(HoverCircleIconButtonStyle(
                        normalBackground: Color.black.opacity(0.60),
                        hoverBackground: Color.white.opacity(0.24)
                    ))
                    .help("Pop Out")
                }
                .padding(8)
            }
            Spacer()
        }
    }
}
