import AppKit
import Foundation
import SwiftUI

final class TeleprompterPopOutWindowController: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private var keyMonitor: Any?
    private let store: TeleprompterStore
    private let settings: AppSettings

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
            NSApp.activate(ignoringOtherApps: true)
            existing.makeKeyAndOrderFront(nil)
            return
        }

        let contentView = TeleprompterPopOutContentView(
            store: store,
            settings: settings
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
        win.center()

        self.window = win
        installKeyMonitor()
        NSApp.activate(ignoringOtherApps: true)
        win.makeKeyAndOrderFront(nil)
    }

    func close() {
        window?.close()
    }

    func windowWillClose(_ notification: Notification) {
        removeKeyMonitor()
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

    var body: some View {
        VStack(spacing: 10) {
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
                        Text("No script loaded. Add a script in the NotchZone Teleprompter tab.")
                            .font(.system(size: 13))
                            .foregroundStyle(.white.opacity(0.6))
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .clipped()
                .onAppear {
                    store.viewportHeight = geo.size.height
                }
                .onChange(of: geo.size.height) { _, newHeight in
                    store.viewportHeight = newHeight
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    if store.hasScript {
                        store.togglePlayPause()
                    }
                }
            }

            HStack(spacing: 10) {
                Button {
                    store.togglePlayPause()
                } label: {
                    Label(store.isPlaying ? "Pause" : "Play", systemImage: store.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                }
                .buttonStyle(HoverCapsuleButtonStyle(
                    normalBackground: store.isPlaying ? Color.orange.opacity(0.32) : settings.accentColor.color,
                    hoverBackground: store.isPlaying ? Color.orange.opacity(0.46) : settings.accentColor.color.opacity(0.86),
                    normalForeground: .white,
                    hoverForeground: .white
                ))
                .help("Play / Pause (Spacebar)")

                Button {
                    store.reset()
                } label: {
                    Label("Reset", systemImage: "arrow.counterclockwise")
                        .font(.system(size: 11.5, weight: .medium))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                }
                .buttonStyle(HoverCapsuleButtonStyle())

                HStack(spacing: 6) {
                    Text("Slow")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.white.opacity(0.6))
                    Slider(
                        value: Binding(
                            get: { store.scrollSpeed },
                            set: { store.setSpeed($0) }
                        ),
                        in: TeleprompterStore.minSpeed...TeleprompterStore.maxSpeed
                    )
                    .frame(width: 110)
                    Text("Fast")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.white.opacity(0.6))
                }

                Spacer()

                Text("Space: Play/Pause • ↑/↓: Scroll")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.45))

                HStack(spacing: 4) {
                    Button {
                        store.adjustFontSize(by: -2)
                    } label: {
                        Text("A-")
                            .font(.system(size: 11, weight: .semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                    }
                    .buttonStyle(HoverCapsuleButtonStyle())

                    Button {
                        store.adjustFontSize(by: 2)
                    } label: {
                        Text("A+")
                            .font(.system(size: 11, weight: .semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                    }
                    .buttonStyle(HoverCapsuleButtonStyle())
                }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 12)
        }
        .background(Color.black)
    }
}
