import AppKit
import Foundation
import SwiftUI

struct HoverButtonModifier: ViewModifier {
    var cornerRadius: CGFloat = 8
    var hoverBackground: Color = Color.primary.opacity(0.12)
    var hoverScale: CGFloat = 1.02

    @State private var isHovered = false

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(isHovered ? hoverBackground : Color.clear)
            )
            .scaleEffect(isHovered ? hoverScale : 1.0)
            .animation(.easeOut(duration: 0.12), value: isHovered)
            .onHover { hovering in
                isHovered = hovering
                if hovering {
                    NSCursor.pointingHand.push()
                } else {
                    NSCursor.pop()
                }
            }
            .onDisappear {
                if isHovered {
                    isHovered = false
                    NSCursor.pop()
                }
            }
    }
}

struct HoverCapsuleButtonStyle: ButtonStyle {
    var normalBackground: Color = Color.primary.opacity(0.08)
    var hoverBackground: Color = Color.primary.opacity(0.16)
    var normalForeground: Color = .primary.opacity(0.88)
    var hoverForeground: Color = .primary

    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(isHovered ? hoverForeground : normalForeground)
            .background(
                Capsule()
                    .fill(configuration.isPressed ? hoverBackground.opacity(0.85) : (isHovered ? hoverBackground : normalBackground))
            )
            .scaleEffect(configuration.isPressed ? 0.96 : (isHovered ? 1.02 : 1.0))
            .animation(.easeOut(duration: 0.12), value: isHovered)
            .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
            .onHover { hovering in
                isHovered = hovering
                if hovering {
                    NSCursor.pointingHand.push()
                } else {
                    NSCursor.pop()
                }
            }
            .onDisappear {
                if isHovered {
                    isHovered = false
                    NSCursor.pop()
                }
            }
    }
}

struct HoverCircleIconButtonStyle: ButtonStyle {
    var normalBackground: Color = Color.primary.opacity(0.08)
    var hoverBackground: Color = Color.primary.opacity(0.18)

    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                Circle()
                    .fill(configuration.isPressed ? hoverBackground.opacity(0.85) : (isHovered ? hoverBackground : normalBackground))
            )
            .scaleEffect(configuration.isPressed ? 0.92 : (isHovered ? 1.06 : 1.0))
            .animation(.easeOut(duration: 0.12), value: isHovered)
            .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
            .onHover { hovering in
                isHovered = hovering
                if hovering {
                    NSCursor.pointingHand.push()
                } else {
                    NSCursor.pop()
                }
            }
            .onDisappear {
                if isHovered {
                    isHovered = false
                    NSCursor.pop()
                }
            }
    }
}

extension View {
    func hoverHighlight(
        cornerRadius: CGFloat = 8,
        background: Color = Color.primary.opacity(0.12),
        scale: CGFloat = 1.02
    ) -> some View {
        modifier(HoverButtonModifier(cornerRadius: cornerRadius, hoverBackground: background, hoverScale: scale))
    }

    func pointerOnHover() -> some View {
        modifier(PointerCursorModifier())
    }
}

struct PointerCursorModifier: ViewModifier {
    @State private var isHovered = false

    func body(content: Content) -> some View {
        content
            .opacity(isHovered ? 0.92 : 1.0)
            .animation(.easeOut(duration: 0.10), value: isHovered)
            .onHover { hovering in
                isHovered = hovering
                if hovering {
                    NSCursor.pointingHand.push()
                } else {
                    NSCursor.pop()
                }
            }
            .onDisappear {
                if isHovered {
                    isHovered = false
                    NSCursor.pop()
                }
            }
    }
}

extension Notification.Name {
    static let notchZoneModalWillBegin = Notification.Name("notchZoneModalWillBegin")
    static let notchZoneModalDidEnd = Notification.Name("notchZoneModalDidEnd")
}

enum NotchNativeAlert {
    @MainActor
    static func confirm(
        title: String,
        message: String,
        confirmTitle: String,
        isDestructive: Bool = true,
        onCancel: (() -> Void)? = nil,
        onConfirm: @escaping () -> Void
    ) {
        let alert = NSAlert()
        alert.alertStyle = isDestructive ? .warning : .informational
        alert.messageText = title
        alert.informativeText = message

        let confirmButton = alert.addButton(withTitle: confirmTitle)
        if isDestructive {
            confirmButton.hasDestructiveAction = true
        }
        alert.addButton(withTitle: "Cancel")

        alert.layout()
        let window = alert.window
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        if let screen = NSScreen.main ?? NSScreen.screens.first {
            let sf = screen.visibleFrame
            let wf = window.frame.size
            window.setFrameOrigin(NSPoint(
                x: sf.midX - wf.width / 2,
                y: sf.midY - wf.height / 2
            ))
        }

        // Lower notch panel below AppKit's modalPanel level so NSAlert stays strictly on top & clickable
        NotificationCenter.default.post(name: .notchZoneModalWillBegin, object: nil)
        defer {
            NotificationCenter.default.post(name: .notchZoneModalDidEnd, object: nil)
        }

        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn {
            onConfirm()
        } else {
            onCancel?()
        }
    }
}

struct NotchConfirmOverlay: View {
    let title: String
    let subtitle: String
    let confirmTitle: String
    let onCancel: () -> Void
    let onConfirm: () -> Void

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.black.opacity(0.62))
                .onTapGesture(perform: onCancel)

            VStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 20))
                    .foregroundStyle(.red)

                Text(title)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)

                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.7))
                    .multilineTextAlignment(.center)

                HStack(spacing: 10) {
                    Button {
                        onCancel()
                    } label: {
                        Text("Cancel")
                            .font(.system(size: 11.5, weight: .medium))
                            .frame(minWidth: 82)
                            .padding(.vertical, 5)
                    }
                    .buttonStyle(HoverCapsuleButtonStyle(
                        normalBackground: Color.white.opacity(0.16),
                        hoverBackground: Color.white.opacity(0.28),
                        normalForeground: .white,
                        hoverForeground: .white
                    ))

                    Button {
                        onConfirm()
                    } label: {
                        Text(confirmTitle)
                            .font(.system(size: 11.5, weight: .semibold))
                            .frame(minWidth: 96)
                            .padding(.vertical, 5)
                    }
                    .buttonStyle(HoverCapsuleButtonStyle(
                        normalBackground: Color.red.opacity(0.90),
                        hoverBackground: Color.red,
                        normalForeground: .white,
                        hoverForeground: .white
                    ))
                }
                .padding(.top, 2)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color(nsColor: .windowBackgroundColor).opacity(0.96))
                    .environment(\.colorScheme, .dark)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.4), radius: 14, y: 6)
            .padding(8)
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
