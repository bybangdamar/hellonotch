import SwiftUI

struct TeleprompterView: View {
    @ObservedObject var store: TeleprompterStore
    @ObservedObject var settings: AppSettings
    let onPopOut: () -> Void

    private var speedLabel: String {
        if store.scrollSpeed < 35 { return "Slow" }
        if store.scrollSpeed < 75 { return "Med" }
        return "Fast"
    }

    var body: some View {
        VStack(spacing: 8) {
            if store.isEditing {
                editorContent
            } else {
                prompterViewport
            }

            controlsBar
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var editorContent: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.white.opacity(0.06))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.75)
                )

            if store.scriptText.isEmpty {
                Text("Paste or type your script here...")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.35))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .allowsHitTesting(false)
            }

            TextEditor(text: $store.scriptText)
                .font(.system(size: 12))
                .foregroundStyle(.white)
                .scrollContentBackground(.hidden)
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var prompterViewport: some View {
        GeometryReader { geo in
            let eyeLineY = max(22, geo.size.height * 0.24)

            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.white.opacity(0.04))

                if store.hasScript {
                    // Subtle eye-line highlight right below camera/notch
                    Rectangle()
                        .fill(settings.accentColor.color.opacity(0.14))
                        .frame(height: store.estimatedLineHeight + 6)
                        .overlay(
                            VStack {
                                Rectangle().fill(settings.accentColor.color.opacity(0.38)).frame(height: 0.75)
                                Spacer()
                                Rectangle().fill(settings.accentColor.color.opacity(0.22)).frame(height: 0.75)
                            }
                        )
                        .offset(y: eyeLineY - 3)
                        .allowsHitTesting(false)

                    Text(store.scriptText)
                        .font(.system(size: store.fontSize, weight: .medium, design: .rounded))
                        .lineSpacing(CGFloat(store.fontSize * 0.34))
                        .foregroundStyle(.white.opacity(0.95))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity, alignment: .top)
                        .padding(.horizontal, 18)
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
                    VStack(spacing: 6) {
                        Image(systemName: "text.alignleft")
                            .font(.system(size: 20, weight: .light))
                            .foregroundStyle(.white.opacity(0.45))
                        Text("No script yet. Click Edit to paste or type your script.")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.white.opacity(0.6))
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.6)
            )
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
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var controlsBar: some View {
        HStack(spacing: 6) {
            // Play / Pause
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

            // Reset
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

            // Speed slider
            HStack(spacing: 4) {
                Image(systemName: "hare.fill")
                    .font(.system(size: 9))
                    .foregroundStyle(.white.opacity(0.5))
                Slider(
                    value: Binding(
                        get: { store.scrollSpeed },
                        set: { store.setSpeed($0) }
                    ),
                    in: TeleprompterStore.minSpeed...TeleprompterStore.maxSpeed
                )
                .controlSize(.mini)
                .frame(width: 64)
                Text(speedLabel)
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.6))
                    .frame(width: 26, alignment: .leading)
            }

            // Text size A- / A+
            HStack(spacing: 2) {
                Button {
                    store.adjustFontSize(by: -2)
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
                .help("Decrease text size")

                Button {
                    store.adjustFontSize(by: 2)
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
                .help("Increase text size")
            }

            Spacer(minLength: 2)

            // Edit / Done toggle
            Button {
                if !store.isEditing {
                    store.pause()
                }
                store.isEditing.toggle()
            } label: {
                Text(store.isEditing ? "Done" : "Edit")
                    .font(.system(size: 10.5, weight: .semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
            }
            .buttonStyle(HoverCapsuleButtonStyle(
                normalBackground: store.isEditing ? settings.accentColor.color.opacity(0.32) : Color.white.opacity(0.10),
                hoverBackground: store.isEditing ? settings.accentColor.color.opacity(0.45) : Color.white.opacity(0.20),
                normalForeground: .white,
                hoverForeground: .white
            ))
            .help(store.isEditing ? "Return to teleprompter view" : "Edit script")

            // Pop Out
            Button {
                onPopOut()
            } label: {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 10, weight: .semibold))
                    .frame(width: 24, height: 22)
            }
            .buttonStyle(HoverCapsuleButtonStyle(
                normalBackground: Color.white.opacity(0.10),
                hoverBackground: Color.white.opacity(0.20),
                normalForeground: .white.opacity(0.88),
                hoverForeground: .white
            ))
            .help("Open floating Teleprompter window")
        }
    }
}
