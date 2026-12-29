import AppKit
import Foundation
import SwiftUI

struct LocalReceiveArrivalBanner: View {
    let item: ReceivedFileItem
    let onReveal: () -> Void
    let onDismiss: () -> Void

    private let successGreen = Color(red: 0.20, green: 0.78, blue: 0.48)

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "arrow.down.circle.fill")
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(successGreen)

            Text(item.filename)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.primary.opacity(0.92))
                .lineLimit(1)
                .truncationMode(.middle)

            Text(item.category.rawValue)
                .font(.system(size: 9.5, weight: .bold))
                .foregroundStyle(successGreen)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(
                    Capsule()
                        .fill(successGreen.opacity(0.14))
                )

            Spacer(minLength: 4)

            Button(action: onReveal) {
                Text("Reveal")
                    .font(.system(size: 10.5, weight: .semibold))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3)
            }
            .buttonStyle(HoverCapsuleButtonStyle(
                normalBackground: Color.primary.opacity(0.10),
                hoverBackground: Color.primary.opacity(0.20),
                normalForeground: .primary.opacity(0.88),
                hoverForeground: .primary
            ))

            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.primary.opacity(0.55))
                    .frame(width: 18, height: 18)
            }
            .buttonStyle(HoverCircleIconButtonStyle(
                normalBackground: Color.clear,
                hoverBackground: Color.primary.opacity(0.12)
            ))
            .help("Dismiss")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(successGreen.opacity(0.10))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(successGreen.opacity(0.26), lineWidth: 0.75)
                )
        )
    }
}

struct LocalReceiveView: View {
    @ObservedObject var store: LocalReceiveStore
    @ObservedObject var settings: AppSettings

    @State private var didCopyLink = false
    @State private var isQRHovered = false
    @State private var copyResetTask: Task<Void, Never>?

    private let activeGreen = Color(red: 0.20, green: 0.78, blue: 0.48)

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.primary.opacity(0.04))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.75)
                )

            if store.isSessionActive {
                activeSessionContent
            } else {
                idleContent
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: store.isSessionActive) { _, active in
            if !active {
                ReceiveQRCodeZoomWindowController.shared.close()
            }
        }
        .onDisappear {
            copyResetTask?.cancel()
            copyResetTask = nil
        }
    }

    private var idleContent: some View {
        let palette = readableAccent(for: settings.accentColor.color, darkSurface: settings.isDarkSurface)
        let buttonForeground: Color = settings.accentColor == .light ? .black : .white

        return VStack(spacing: 8) {
            Image(systemName: "qrcode.viewfinder")
                .font(.system(size: 26, weight: .light))
                .foregroundStyle(palette.opacity(0.9))

            VStack(spacing: 3) {
                Text("Scan to Send File")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary.opacity(0.92))

                Text("Scan from any phone or device on the same Wi-Fi to send files directly to your Mac.")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.primary.opacity(0.55))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }
            .padding(.horizontal, 28)

            if let error = store.errorMessage {
                HStack(spacing: 5) {
                    Image(systemName: "wifi.slash")
                        .font(.system(size: 10, weight: .semibold))
                    Text(error)
                        .font(.system(size: 10.5, weight: .medium))
                        .lineLimit(1)
                }
                .foregroundStyle(Color.orange)
                .padding(.horizontal, 10)
                .padding(.vertical, 3.5)
                .background(
                    Capsule()
                        .fill(Color.orange.opacity(0.14))
                )
            }

            HStack(spacing: 8) {
                Button {
                    store.startSession()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "play.fill")
                            .font(.system(size: 9.5, weight: .bold))
                        Text("Start Session")
                            .font(.system(size: 11.5, weight: .semibold))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                }
                .buttonStyle(HoverCapsuleButtonStyle(
                    normalBackground: settings.accentColor.color,
                    hoverBackground: settings.accentColor.color.opacity(0.86),
                    normalForeground: buttonForeground,
                    hoverForeground: buttonForeground
                ))

                Button {
                    LocalReceiveStore.openSaveRootInFinder()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "folder")
                            .font(.system(size: 10.5, weight: .medium))
                        Text("Open Folder")
                            .font(.system(size: 11, weight: .medium))
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                }
                .buttonStyle(HoverCapsuleButtonStyle(
                    normalBackground: Color.primary.opacity(0.08),
                    hoverBackground: Color.primary.opacity(0.16),
                    normalForeground: .primary.opacity(0.82),
                    hoverForeground: .primary
                ))
            }
            .padding(.top, 2)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var activeSessionContent: some View {
        HStack(alignment: .top, spacing: 16) {
            // Left: crisp clickable QR code on pure white surface (click to expand) + Copy Link button below
            VStack(spacing: 8) {
                Button {
                    ReceiveQRCodeZoomWindowController.shared.show(store: store, settings: settings)
                } label: {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color.white)
                            .shadow(color: .black.opacity(0.16), radius: 4, y: 2)

                        if let qr = store.qrCodeImage {
                            Image(nsImage: qr)
                                .interpolation(.none)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 96, height: 96)
                        } else {
                            ProgressView()
                                .controlSize(.small)
                        }

                        if isQRHovered && store.qrCodeImage != nil {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color.black.opacity(0.28))
                            Image(systemName: "arrow.up.left.and.arrow.down.right")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(8)
                                .background(Circle().fill(Color.black.opacity(0.55)))
                        }
                    }
                    .frame(width: 112, height: 112)
                }
                .buttonStyle(.plain)
                .disabled(store.qrCodeImage == nil)
                .onHover { hovering in
                    withAnimation(.easeOut(duration: 0.14)) {
                        isQRHovered = hovering
                    }
                }
                .pointerOnHover()
                .help("Click to enlarge QR code for easier scanning")

                Button {
                    copySessionLink()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: didCopyLink ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 10, weight: .semibold))
                        Text(didCopyLink ? "Copied" : "Copy Link")
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                    .frame(width: 112)
                    .padding(.vertical, 5)
                }
                .buttonStyle(HoverCapsuleButtonStyle(
                    normalBackground: didCopyLink ? activeGreen.opacity(0.18) : Color.primary.opacity(0.10),
                    hoverBackground: didCopyLink ? activeGreen.opacity(0.26) : Color.primary.opacity(0.18),
                    normalForeground: didCopyLink ? activeGreen : .primary.opacity(0.88),
                    hoverForeground: didCopyLink ? activeGreen : .primary
                ))
                .help("Copy session link to clipboard")
            }
            .frame(width: 116)

            // Right: short how-to description + scrollable list of received files
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Scan to send from your phone")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(.primary.opacity(0.92))
                            .lineLimit(1)

                        Text("Point your phone camera at the QR code on the same Wi-Fi to upload files directly here.")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.primary.opacity(0.55))
                            .lineLimit(2)
                    }

                    Spacer(minLength: 4)

                    Button {
                        LocalReceiveStore.openSaveRootInFinder()
                    } label: {
                        Image(systemName: "folder")
                            .font(.system(size: 11, weight: .medium))
                            .frame(width: 26, height: 26)
                    }
                    .buttonStyle(HoverCircleIconButtonStyle(
                        normalBackground: Color.primary.opacity(0.08),
                        hoverBackground: Color.primary.opacity(0.16)
                    ))
                    .help("Open ~/Documents/Hello Notch in Finder")
                }

                Divider()
                    .opacity(0.4)

                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 5) {
                        Text("Received Files")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.primary.opacity(0.68))

                        if !store.receivedFiles.isEmpty {
                            Text("\(store.receivedFiles.count)")
                                .font(.system(size: 9.5, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(activeGreen)
                                .padding(.horizontal, 5.5)
                                .padding(.vertical, 1)
                                .background(Capsule().fill(activeGreen.opacity(0.14)))
                        }

                        Spacer()
                    }

                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.primary.opacity(0.03))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(
                                        Color.primary.opacity(0.12),
                                        style: StrokeStyle(
                                            lineWidth: 1,
                                            dash: store.receivedFiles.isEmpty ? [5, 4] : []
                                        )
                                    )
                            )

                        if store.receivedFiles.isEmpty {
                            HStack(spacing: 10) {
                                Image(systemName: store.activeUploadCount > 0 ? "arrow.down.circle" : "tray.and.arrow.down")
                                    .font(.system(size: 20, weight: .light))
                                    .foregroundStyle(.primary.opacity(0.48))

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(store.activeUploadCount > 0 ? "Receiving file..." : "No files received yet")
                                        .font(.system(size: 11.5, weight: .medium))
                                        .foregroundStyle(.primary.opacity(0.80))

                                    Text("Uploaded files are saved automatically.")
                                        .font(.system(size: 9.5))
                                        .foregroundStyle(.primary.opacity(0.46))
                                        .lineLimit(1)
                                }

                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 12)
                        } else {
                            ScrollView(.vertical, showsIndicators: false) {
                                LazyVStack(spacing: 5) {
                                    ForEach(store.receivedFiles) { item in
                                        receivedFileRow(item)
                                    }
                                }
                                .padding(6)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private func receivedFileRow(_ item: ReceivedFileItem) -> some View {
        Button {
            store.revealFile(item)
        } label: {
            HStack(spacing: 7) {
                Image(systemName: iconName(for: item.category))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(activeGreen)
                    .frame(width: 18, height: 18)

                Text(item.filename)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.primary.opacity(0.9))
                    .lineLimit(1)
                    .truncationMode(.middle)

                Spacer(minLength: 4)

                Text(item.category.rawValue)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(activeGreen)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(activeGreen.opacity(0.14)))

                Text(formattedByteSize(item.byteSize))
                    .font(.system(size: 10, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.primary.opacity(0.48))
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.primary.opacity(0.05))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .pointerOnHover()
        .help("Reveal \(item.filename) in Finder")
    }

    private func iconName(for category: ReceivedFileCategory) -> String {
        switch category {
        case .image: return "photo"
        case .document: return "doc.text"
        case .music: return "music.note"
        case .video: return "film"
        case .other: return "shippingbox"
        }
    }

    private func formattedByteSize(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    private func copySessionLink() {
        guard let url = store.sessionURLString else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(url, forType: .string)

        didCopyLink = true
        copyResetTask?.cancel()
        copyResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.8))
            guard !Task.isCancelled else { return }
            didCopyLink = false
        }
    }
}

// MARK: - Expanded QR Code Zoom Window

@MainActor
final class ReceiveQRCodeZoomWindowController: NSObject, NSWindowDelegate {
    static let shared = ReceiveQRCodeZoomWindowController()

    private var panel: NSPanel?
    private var keyMonitor: Any?
    private var resignObserver: NSObjectProtocol?

    func show(store: LocalReceiveStore, settings: AppSettings) {
        guard store.isSessionActive, store.qrCodeImage != nil else { return }

        if let existing = panel {
            NSApp.activate(ignoringOtherApps: true)
            existing.makeKeyAndOrderFront(nil)
            return
        }

        let size = NSSize(width: 316, height: 412)
        let newPanel = NSPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        newPanel.isOpaque = false
        newPanel.backgroundColor = .clear
        newPanel.hasShadow = true
        newPanel.level = .floating
        newPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        newPanel.isMovableByWindowBackground = true
        newPanel.delegate = self

        let view = ReceiveQRCodeZoomView(
            store: store,
            settings: settings,
            onClose: { [weak self] in self?.close() }
        )
        let hostingView = NSHostingView(rootView: view)
        hostingView.frame = NSRect(origin: .zero, size: size)
        newPanel.contentView = hostingView

        if let screen = NSScreen.main ?? NSScreen.screens.first {
            let sf = screen.visibleFrame
            newPanel.setFrameOrigin(NSPoint(
                x: sf.midX - size.width / 2,
                y: sf.midY - size.height / 2
            ))
        }

        self.panel = newPanel

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 { // Escape
                self?.close()
                return nil
            }
            return event
        }

        resignObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification,
            object: newPanel,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.close()
            }
        }

        NSApp.activate(ignoringOtherApps: true)
        newPanel.makeKeyAndOrderFront(nil)
    }

    func close() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
        if let resignObserver {
            NotificationCenter.default.removeObserver(resignObserver)
            self.resignObserver = nil
        }
        guard let existing = panel else { return }
        panel = nil
        existing.orderOut(nil)
        existing.contentView = nil
        existing.delegate = nil
    }
}

private struct ReceiveQRCodeZoomView: View {
    @ObservedObject var store: LocalReceiveStore
    @ObservedObject var settings: AppSettings
    let onClose: () -> Void

    @State private var didCopyLink = false
    @State private var copyResetTask: Task<Void, Never>?

    private let activeGreen = Color(red: 0.20, green: 0.78, blue: 0.48)

    var body: some View {
        let isDark = settings.isDarkSurface

        VStack(spacing: 14) {
            HStack {
                HStack(spacing: 6) {
                    Circle()
                        .fill(activeGreen)
                        .frame(width: 7, height: 7)
                    Text("Scan to Send")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.primary)
                }

                Spacer()

                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(.primary.opacity(0.75))
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(HoverCircleIconButtonStyle(
                    normalBackground: Color.primary.opacity(0.08),
                    hoverBackground: Color.primary.opacity(0.18)
                ))
                .help("Close (Esc)")
            }

            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color.white)
                    .shadow(color: .black.opacity(0.16), radius: 8, y: 3)

                if let qr = store.qrCodeImage {
                    Image(nsImage: qr)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 232, height: 232)
                }
            }
            .frame(width: 256, height: 256)

            Text("Point your phone camera at the QR code on the same Wi-Fi to upload files directly here.")
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 8)

            HStack(spacing: 10) {
                Button {
                    copyLink()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: didCopyLink ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 11, weight: .semibold))
                        Text(didCopyLink ? "Copied" : "Copy Link")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6.5)
                }
                .buttonStyle(HoverCapsuleButtonStyle(
                    normalBackground: didCopyLink ? activeGreen.opacity(0.20) : Color.primary.opacity(0.10),
                    hoverBackground: didCopyLink ? activeGreen.opacity(0.28) : Color.primary.opacity(0.18),
                    normalForeground: didCopyLink ? activeGreen : .primary.opacity(0.9),
                    hoverForeground: didCopyLink ? activeGreen : .primary
                ))

                Text("Press Esc to close")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(18)
        .frame(width: 316, height: 412)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(isDark ? Color(white: 0.10).opacity(0.96) : Color(white: 0.97).opacity(0.98))
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(isDark ? Color.white.opacity(0.14) : Color.black.opacity(0.10), lineWidth: 0.75)
                )
        )
        .environment(\.colorScheme, isDark ? .dark : .light)
        .onChange(of: store.isSessionActive) { _, active in
            if !active {
                onClose()
            }
        }
        .onDisappear {
            copyResetTask?.cancel()
            copyResetTask = nil
        }
    }

    private func copyLink() {
        guard let url = store.sessionURLString else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(url, forType: .string)

        didCopyLink = true
        copyResetTask?.cancel()
        copyResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.8))
            guard !Task.isCancelled else { return }
            didCopyLink = false
        }
    }
}
