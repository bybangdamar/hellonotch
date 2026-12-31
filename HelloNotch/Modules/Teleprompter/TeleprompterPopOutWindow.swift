import AppKit
import Foundation
import SwiftUI

final class TeleprompterPopOutWindowController: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private var keyMonitor: Any?
    private let store: TeleprompterStore
    private let settings: AppSettings
    private let surfaceToken = NSObject()

    var isOpen: Bool {
        window != nil
    }

    init(store: TeleprompterStore, settings: AppSettings) {
        self.store = store
        self.settings = settings
        super.init()
    }

    deinit {
        removeKeyMonitor()
    }

    private var popOutWindowLevel: NSWindow.Level {
        settings.teleprompterPopOutAlwaysOnTop
            ? NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 3)
            : .normal
    }

    func open() {
        if let existing = window {
            existing.level = popOutWindowLevel
            centerOnActiveScreen(existing)
            NSApp.activate(ignoringOtherApps: true)
            existing.makeKeyAndOrderFront(nil)
            return
        }

        let contentView = TeleprompterPopOutContentView(
            store: store,
            settings: settings,
            onClose: { [weak self] in
                self?.close()
            }
        )

        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 620, height: 340),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        win.title = "Teleprompter"
        win.level = popOutWindowLevel
        win.hidesOnDeactivate = false
        win.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        win.minSize = NSSize(width: 400, height: 220)
        win.backgroundColor = .black
        win.isReleasedWhenClosed = false
        win.delegate = self
        win.contentView = NSHostingView(rootView: contentView)
        centerOnActiveScreen(win)

        self.window = win
        store.setSurfaceActive(true, id: ObjectIdentifier(surfaceToken))
        installKeyMonitor()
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
        removeKeyMonitor()
        store.setSurfaceActive(false, id: ObjectIdentifier(surfaceToken))
        window?.contentView = nil
        window?.delegate = nil
        window = nil
    }

    private func installKeyMonitor() {
        removeKeyMonitor()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, let win = self.window, win.isKeyWindow else {
                return event
            }
            if let responder = win.firstResponder, responder is NSTextView {
                return event
            }
            switch event.keyCode {
            case 49: // Spacebar
                self.store.togglePlayPause()
                return nil
            case 126: // Up arrow
                self.store.nudgeScroll(lines: -1)
                return nil
            case 125: // Down arrow
                self.store.nudgeScroll(lines: 1)
                return nil
            default:
                return event
            }
        }
    }

    private func removeKeyMonitor() {
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
        }
    }
}

private struct TeleprompterPopOutContentView: View {
    @ObservedObject var store: TeleprompterStore
    @ObservedObject var settings: AppSettings
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            if store.isEditing {
                ZStack(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.white.opacity(0.06))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.75)
                        )

                    if store.scriptText.isEmpty {
                        Text("Paste or type your script here...")
                            .font(.system(size: store.fontSize, weight: .medium, design: .rounded))
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.white.opacity(0.35))
                            .frame(maxWidth: .infinity)
                            .padding(.horizontal, 28)
                            .padding(.vertical, 14)
                            .allowsHitTesting(false)
                    }

                    TextEditor(text: $store.scriptText)
                        .font(.system(size: store.fontSize, weight: .medium, design: .rounded))
                        .lineSpacing(CGFloat(store.fontSize * 0.36))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.white)
                        .scrollContentBackground(.hidden)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                }
                .padding(.horizontal, 12)
                .padding(.top, 10)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                GeometryReader { geo in
                let eyeLineY = max(28, geo.size.height * 0.28)

                ZStack(alignment: .top) {
                    Color.black

                    if store.hasScript {
                        Rectangle()
                            .fill(settings.accentColor.color.opacity(0.16))
                            .frame(height: store.estimatedLineHeight + 10)
                            .overlay(
                                VStack {
                                    Rectangle().fill(settings.accentColor.color.opacity(0.45)).frame(height: 1)
                                    Spacer()
                                    Rectangle().fill(settings.accentColor.color.opacity(0.25)).frame(height: 1)
                                }
                            )
                            .offset(y: eyeLineY - 5)
                            .allowsHitTesting(false)

                        Text(store.scriptText)
                            .font(.system(size: store.fontSize, weight: .medium, design: .rounded))
                            .lineSpacing(CGFloat(store.fontSize * 0.36))
                            .foregroundStyle(.white.opacity(0.95))
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity, alignment: .top)
                            .padding(.horizontal, 28)
                            .padding(.top, eyeLineY)
                            .padding(.bottom, geo.size.height * 0.65)
                            .fixedSize(horizontal: false, vertical: true)
                            .background(
                                GeometryReader { textGeo in
                                    Color.clear
                                        .onAppear {
                                            store.contentHeight = textGeo.size.height
                                        }
                                        .onChange(of: textGeo.size.height) { _, newHeight in
                                            store.contentHeight = newHeight
                                        }
                                }
                            )
                            .offset(y: -store.scrollOffset)
                            .animation(store.isPlaying ? nil : .easeOut(duration: 0.14), value: store.scrollOffset)
                    } else {
                        Text("No script loaded. Add a script in the Hello Notch Teleprompter tab.")
                            .font(.system(size: 13))
                            .foregroundStyle(.white.opacity(0.6))
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
                .clipped()
                .onAppear {
                    store.viewportHeight = geo.size.height
                    store.setViewportWidth(geo.size.width)
                }
                .onChange(of: geo.size.height) { _, newHeight in
                    store.viewportHeight = newHeight
                }
                .onChange(of: geo.size.width) { _, newWidth in
                    store.setViewportWidth(newWidth)
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    if store.hasScript {
                        store.togglePlayPause()
                    }
                }
            }
            }

            HStack(spacing: 6) {
                Button {
                    store.togglePlayPause()
                } label: {
                    Label(store.isPlaying ? "Pause" : "Play", systemImage: store.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4.5)
                }
                .buttonStyle(HoverCapsuleButtonStyle(
                    normalBackground: store.isPlaying ? Color.orange.opacity(0.28) : settings.accentColor.color,
                    hoverBackground: store.isPlaying ? Color.orange.opacity(0.42) : settings.accentColor.color.opacity(0.86),
                    normalForeground: .white,
                    hoverForeground: .white
                ))
                .disabled(!store.hasScript && !store.isPlaying)
                .help("Play / Pause (Spacebar)")

                Button {
                    store.reset()
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 10.5, weight: .semibold))
                        .frame(width: 24, height: 22)
                }
                .buttonStyle(HoverCapsuleButtonStyle(
                    normalBackground: Color.white.opacity(0.10),
                    hoverBackground: Color.white.opacity(0.20),
                    normalForeground: .white.opacity(0.88),
                    hoverForeground: .white
                ))
                .help("Reset to top")

                HStack(spacing: 5) {
                    Image(systemName: "hare.fill")
                        .font(.system(size: 9))
                        .foregroundStyle(.white.opacity(0.5))
                    Slider(
                        value: Binding(
                            get: { Double(store.nearestWPMPresetIndex) },
                            set: { newValue in
                                let idx = max(0, min(TeleprompterStore.wpmPresets.count - 1, Int(newValue.rounded())))
                                store.setWPM(TeleprompterStore.wpmPresets[idx])
                            }
                        ),
                        in: 0...Double(TeleprompterStore.wpmPresets.count - 1),
                        step: 1
                    )
                    .controlSize(.mini)
                    .frame(minWidth: 96, maxWidth: .infinity)
                    .help("Snap speed across 10 standard WPM steps")

                    Text("\(store.estimatedWPM) WPM")
                        .font(.system(size: 9.5, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.68))
                        .frame(width: 48, alignment: .leading)
                }

                HStack(spacing: 4) {
                    Text("\(Int(store.fontSize))pt")
                        .font(.system(size: 9.5, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.62))
                        .frame(width: 28, alignment: .trailing)

                    HStack(spacing: 2) {
                        Button {
                            store.stepFontSize(by: -1)
                        } label: {
                            Text("A-")
                                .font(.system(size: 10, weight: .semibold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3.5)
                        }
                        .buttonStyle(HoverCapsuleButtonStyle(
                            normalBackground: Color.white.opacity(0.08),
                            hoverBackground: Color.white.opacity(0.18),
                            normalForeground: .white.opacity(0.85),
                            hoverForeground: .white
                        ))
                        .disabled(store.nearestFontSizePresetIndex <= 0)
                        .help("Decrease text size")

                        Button {
                            store.stepFontSize(by: 1)
                        } label: {
                            Text("A+")
                                .font(.system(size: 10, weight: .semibold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3.5)
                        }
                        .buttonStyle(HoverCapsuleButtonStyle(
                            normalBackground: Color.white.opacity(0.08),
                            hoverBackground: Color.white.opacity(0.18),
                            normalForeground: .white.opacity(0.85),
                            hoverForeground: .white
                        ))
                        .disabled(store.nearestFontSizePresetIndex >= TeleprompterStore.fontSizePresets.count - 1)
                        .help("Increase text size")
                    }
                }
                .padding(.trailing, 10)

                Button {
                    if store.isEditing {
                        store.commitPopOutEdit()
                        store.isEditing = false
                    } else {
                        store.pause()
                        store.isEditing = true
                    }
                } label: {
                    Text(store.isEditing ? "Done" : "Edit")
                        .font(.system(size: 10.5, weight: .semibold))
                        .frame(width: 34)
                        .padding(.vertical, 4)
                        .padding(.horizontal, 6)
                }
                .buttonStyle(HoverCapsuleButtonStyle(
                    normalBackground: store.isEditing ? settings.accentColor.color.opacity(0.32) : Color.white.opacity(0.10),
                    hoverBackground: store.isEditing ? settings.accentColor.color.opacity(0.45) : Color.white.opacity(0.20),
                    normalForeground: .white,
                    hoverForeground: .white
                ))
                .help(store.isEditing ? "Return to teleprompter view" : "Edit script")

                Button(action: onClose) {
                    Image(systemName: "arrow.down.right.and.arrow.up.left")
                        .font(.system(size: 10, weight: .semibold))
                        .frame(width: 24, height: 22)
                }
                .buttonStyle(HoverCapsuleButtonStyle(
                    normalBackground: Color.white.opacity(0.10),
                    hoverBackground: Color.white.opacity(0.20),
                    normalForeground: .white.opacity(0.88),
                    hoverForeground: .white
                ))
                .help("Close floating Teleprompter window")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(Color.black.opacity(0.92))
            .zIndex(1)
        }
        .background(Color.black)
    }
}
