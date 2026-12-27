import AppKit
import Foundation
import SwiftUI

final class MirrorPopOutWindowController: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private let cameraManager: MirrorCameraManager
    private let settings: AppSettings

    init(cameraManager: MirrorCameraManager, settings: AppSettings) {
        self.cameraManager = cameraManager
        self.settings = settings
        super.init()
    }

    private var popOutWindowLevel: NSWindow.Level {
        settings.mirrorPopOutAlwaysOnTop
            ? NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 3)
            : .normal
    }

    func open() {
        if let existing = window {
            existing.level = popOutWindowLevel
            centerOnActiveScreen(existing)
            cameraManager.setPopOutOpen(true)
            NSApp.activate(ignoringOtherApps: true)
            existing.makeKeyAndOrderFront(nil)
            return
        }

        let contentView = MirrorPopOutContentView(
            cameraManager: cameraManager,
            settings: settings,
            onClose: { [weak self] in
                self?.close()
            }
        )

        // Standard NSWindow (no .utilityWindow) so titlebar & traffic light buttons match Finder.
        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 380),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        win.title = "Mirror"
        win.level = popOutWindowLevel
        win.hidesOnDeactivate = false
        win.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        win.minSize = NSSize(width: 300, height: 220)
        win.isReleasedWhenClosed = false
        win.delegate = self
        win.contentView = NSHostingView(rootView: contentView)
        centerOnActiveScreen(win)

        self.window = win
        cameraManager.setPopOutOpen(true)
        NSApp.activate(ignoringOtherApps: true)
        win.makeKeyAndOrderFront(nil)
    }

    private func centerOnActiveScreen(_ window: NSWindow) {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else {
            window.center()
            return
        }
        let visible = screen.visibleFrame
        let size = window.frame.size
        window.setFrameOrigin(NSPoint(
            x: visible.midX - size.width / 2,
            y: visible.midY - size.height / 2
        ))
    }

    func close() {
        window?.close()
    }

    func windowWillClose(_ notification: Notification) {
        cameraManager.setPopOutOpen(false)
        window?.contentView = nil
        window?.delegate = nil
        window = nil
    }
}

private struct MirrorPopOutContentView: View {
    @ObservedObject var cameraManager: MirrorCameraManager
    @ObservedObject var settings: AppSettings
    @State private var flashOpacity: Double = 0.0
    @State private var previewScale: CGFloat = 1.0
    let onClose: () -> Void

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black

            if let session = cameraManager.session {
                ZStack {
                    MirrorPreviewView(session: session, isMirrored: settings.mirrorHorizontalFlip)
                        .scaleEffect(previewScale)
                    Color.white
                        .opacity(flashOpacity)
                        .allowsHitTesting(false)
                    MirrorActiveOverlay(
                        cameraManager: cameraManager,
                        settings: settings,
                        isPopOut: true,
                        onTogglePopOut: { onClose() },
                        onStopCamera: { onClose() }
                    )
                }
            } else if cameraManager.authorizationState == .denied {
                VStack(spacing: 12) {
                    Image(systemName: "camera.metering.unknown")
                        .font(.system(size: 34))
                        .foregroundStyle(.white.opacity(0.6))
                    Text("Camera access is denied.")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                    Button("Open Camera Settings") {
                        cameraManager.openCameraPrivacySettings()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.regular)
                    .help("Open System Settings → Privacy & Security → Camera")
                }
            } else if cameraManager.authorizationState == .unknown {
                VStack(spacing: 12) {
                    Image(systemName: "camera.fill")
                        .font(.system(size: 34))
                        .foregroundStyle(.white.opacity(0.75))
                    Text("Allow camera access to use Mirror.")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                    Button("Allow Camera Permission") {
                        cameraManager.requestPermission()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.regular)
                    .help("Request macOS camera permission for Mirror")
                }
            } else {
                Text("Camera unavailable")
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.7))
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
    }
}
