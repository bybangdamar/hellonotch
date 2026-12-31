import SwiftUI

struct TeleprompterView: View {
    @ObservedObject var store: TeleprompterStore
    @ObservedObject var settings: AppSettings
    let onPopOut: () -> Void

    @State private var hoveredScriptID: UUID?
    @State private var surfaceToken = NSObject()

    var body: some View {
        VStack(spacing: 8) {
            switch store.viewMode {
            case .library:
                libraryView
            case .editor:
                editorView
            case .player:
                playerHeaderBar
                prompterViewport
                controlsBar
                    .padding(.top, 2)
                    .background(Color.primary.opacity(0.06))
                    .zIndex(1)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            store.setSurfaceActive(true, id: ObjectIdentifier(surfaceToken))
        }
        .onDisappear {
            store.setSurfaceActive(false, id: ObjectIdentifier(surfaceToken))
        }
    }

    // MARK: - 1. Script Library / Picker

    private var libraryView: some View {
        VStack(spacing: 8) {
            // Header bar (matching Clipboard toolbar)
            HStack(spacing: 6) {
                Text("Teleprompter")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.primary.opacity(0.92))

                Spacer()

                Button {
                    store.beginNewScript()
                } label: {
                    Label("New", systemImage: "plus")
                        .font(.system(size: 10.5, weight: .semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                }
                .buttonStyle(HoverCapsuleButtonStyle(
                    normalBackground: settings.accentColor.color,
                    hoverBackground: settings.accentColor.color.opacity(0.86),
                    normalForeground: .white,
                    hoverForeground: .white
                ))
                .help("Create a new script")

                Button {
                    let unpinned = store.manager.unpinnedCount
                    guard unpinned > 0 else { return }
                    DispatchQueue.main.async {
                        NotchNativeAlert.confirm(
                            title: "Clear Unpinned Scripts?",
                            message: "Permanently removes \(unpinned) unpinned script\(unpinned == 1 ? "" : "s"). Pinned scripts will be kept.",
                            confirmTitle: "Clear All"
                        ) {
                            store.clearUnpinnedScripts()
                        }
                    }
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(store.manager.unpinnedCount == 0 ? Color.primary.opacity(0.28) : Color.primary.opacity(0.82))
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(HoverCircleIconButtonStyle(
                    normalBackground: Color.primary.opacity(store.manager.unpinnedCount == 0 ? 0.04 : 0.10),
                    hoverBackground: Color.red.opacity(0.65)
                ))
                .disabled(store.manager.unpinnedCount == 0)
                .help("Clear all unpinned scripts (pinned scripts are kept)")
            }

            if store.scripts.isEmpty {
                emptyLibraryState
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 5) {
                        ForEach(store.scripts) { script in
                            scriptRow(script)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var emptyLibraryState: some View {
        VStack(spacing: 6) {
            Image(systemName: "text.alignleft")
                .font(.system(size: 22, weight: .light))
                .foregroundStyle(.primary.opacity(0.45))

            Text("No scripts yet")
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(.primary.opacity(0.88))

            Text("Add your first script to get started")
                .font(.system(size: 11))
                .foregroundStyle(.primary.opacity(0.50))

            Button {
                store.beginNewScript()
            } label: {
                Label("New Script", systemImage: "plus")
                    .font(.system(size: 11, weight: .semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
            }
            .buttonStyle(HoverCapsuleButtonStyle(
                normalBackground: settings.accentColor.color,
                hoverBackground: settings.accentColor.color.opacity(0.86),
                normalForeground: .white,
                hoverForeground: .white
            ))
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(0.04))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.6)
                )
        )
    }

    private func scriptRow(_ script: TeleprompterScript) -> some View {
        let isHovered = hoveredScriptID == script.id

        return HStack(spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.primary.opacity(0.08))
                Image(systemName: "text.alignleft")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.primary.opacity(0.72))
            }
            .frame(width: 26, height: 26)

            VStack(alignment: .leading, spacing: 1) {
                Text(script.displayTitle)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.primary.opacity(0.92))
                    .lineLimit(1)
                    .truncationMode(.tail)

                Text(script.previewLine)
                    .font(.system(size: 9.5))
                    .foregroundStyle(.primary.opacity(0.45))
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            if isHovered || script.isPinned {
                HStack(spacing: 4) {
                    Button {
                        store.togglePin(script)
                    } label: {
                        Image(systemName: script.isPinned ? "pin.fill" : "pin")
                            .font(.system(size: 10))
                            .foregroundStyle(script.isPinned ? settings.accentColor.color : Color.primary.opacity(0.72))
                            .frame(width: 20, height: 20)
                    }
                    .buttonStyle(HoverCircleIconButtonStyle())
                    .help(script.isPinned ? "Unpin script" : "Pin script")

                    if isHovered {
                        Button {
                            store.beginEditScript(script, returnTo: .library)
                        } label: {
                            Image(systemName: "pencil")
                                .font(.system(size: 10))
                                .foregroundStyle(.primary.opacity(0.80))
                                .frame(width: 20, height: 20)
                        }
                        .buttonStyle(HoverCircleIconButtonStyle())
                        .help("Edit script")

                        Button {
                            store.deleteScript(script)
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.primary.opacity(0.80))
                                .frame(width: 20, height: 20)
                        }
                        .buttonStyle(HoverCircleIconButtonStyle(
                            normalBackground: Color.primary.opacity(0.08),
                            hoverBackground: Color.red.opacity(0.65)
                        ))
                        .help("Remove script")
                    }
                }
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isHovered ? Color.primary.opacity(0.11) : Color.primary.opacity(0.055))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.primary.opacity(isHovered ? 0.16 : 0.08), lineWidth: 0.6)
        )
        .contentShape(Rectangle())
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.10)) {
                hoveredScriptID = hovering ? script.id : (hoveredScriptID == script.id ? nil : hoveredScriptID)
            }
        }
        .onTapGesture {
            store.selectScript(script)
        }
        .pointerOnHover()
    }

    // MARK: - 2. Inline Editor (Add / Edit)

    private var editorView: some View {
        VStack(spacing: 8) {
            TextField("Title (optional)", text: $store.draftTitle)
                .textFieldStyle(.plain)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.primary)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary.opacity(0.06))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.75)
                        )
                )

            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.primary.opacity(0.06))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.75)
                    )

                if store.draftContent.isEmpty {
                    Text("Paste or type your script here...")
                        .font(.system(size: store.fontSize, weight: .medium, design: .rounded))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.primary.opacity(0.32))
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .allowsHitTesting(false)
                }

                TextEditor(text: $store.draftContent)
                    .font(.system(size: store.fontSize, weight: .medium, design: .rounded))
                    .lineSpacing(CGFloat(store.fontSize * 0.34))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.primary)
                    .scrollContentBackground(.hidden)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            HStack(spacing: 8) {
                Spacer()

                Button {
                    store.cancelEditor()
                } label: {
                    Text("Cancel")
                        .font(.system(size: 11, weight: .medium))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 4.5)
                }
                .buttonStyle(HoverCapsuleButtonStyle(
                    normalBackground: Color.primary.opacity(0.10),
                    hoverBackground: Color.primary.opacity(0.18),
                    normalForeground: .primary.opacity(0.85),
                    hoverForeground: .primary
                ))

                Button {
                    store.saveDraft()
                } label: {
                    Text("Save")
                        .font(.system(size: 11, weight: .semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 4.5)
                }
                .buttonStyle(HoverCapsuleButtonStyle(
                    normalBackground: store.draftContent.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ? Color.primary.opacity(0.08)
                        : settings.accentColor.color,
                    hoverBackground: settings.accentColor.color.opacity(0.86),
                    normalForeground: store.draftContent.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ? .primary.opacity(0.35)
                        : .white,
                    hoverForeground: .white
                ))
                .disabled(store.draftContent.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - 3. Active Prompter Player

    private var playerHeaderBar: some View {
        HStack(spacing: 8) {
            Button {
                store.openLibrary()
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 9.5, weight: .semibold))
                    Text("Scripts")
                        .font(.system(size: 10.5, weight: .semibold))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
            }
            .buttonStyle(HoverCapsuleButtonStyle(
                normalBackground: Color.primary.opacity(0.08),
                hoverBackground: Color.primary.opacity(0.18),
                normalForeground: .primary.opacity(0.88),
                hoverForeground: .primary
            ))
            .help("Back to scripts list")

            Text(store.activeScript?.displayTitle ?? "Teleprompter")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.primary.opacity(0.65))
                .lineLimit(1)

            Spacer()
        }
    }

    private var prompterViewport: some View {
        GeometryReader { geo in
            let eyeLineY = max(20, geo.size.height * 0.24)

            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.primary.opacity(0.04))

                if store.hasScript {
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
                        .foregroundStyle(.primary.opacity(0.95))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity, alignment: .top)
                        .padding(.horizontal, 18)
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
                    Text("No script selected.")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.primary.opacity(0.55))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.6)
            )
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
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var controlsBar: some View {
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
                normalBackground: Color.primary.opacity(0.10),
                hoverBackground: Color.primary.opacity(0.20),
                normalForeground: .primary.opacity(0.88),
                hoverForeground: .primary
            ))
            .help("Reset to top")

            HStack(spacing: 5) {
                Image(systemName: "hare.fill")
                    .font(.system(size: 9))
                    .foregroundStyle(.primary.opacity(0.5))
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
                    .foregroundStyle(.primary.opacity(0.68))
                    .frame(width: 48, alignment: .leading)
            }

            HStack(spacing: 4) {
                Text("\(Int(store.fontSize))pt")
                    .font(.system(size: 9.5, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(.primary.opacity(0.62))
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
                        normalBackground: Color.primary.opacity(0.08),
                        hoverBackground: Color.primary.opacity(0.18),
                        normalForeground: .primary.opacity(0.85),
                        hoverForeground: .primary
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
                        normalBackground: Color.primary.opacity(0.08),
                        hoverBackground: Color.primary.opacity(0.18),
                        normalForeground: .primary.opacity(0.85),
                        hoverForeground: .primary
                    ))
                    .disabled(store.nearestFontSizePresetIndex >= TeleprompterStore.fontSizePresets.count - 1)
                    .help("Increase text size")
                }
            }
            .padding(.trailing, 10)

            Button {
                if let active = store.activeScript {
                    store.beginEditScript(active, returnTo: .player)
                }
            } label: {
                Text("Edit")
                    .font(.system(size: 10.5, weight: .semibold))
                    .frame(width: 34)
                    .padding(.vertical, 4)
                    .padding(.horizontal, 6)
            }
            .buttonStyle(HoverCapsuleButtonStyle(
                normalBackground: Color.primary.opacity(0.10),
                hoverBackground: Color.primary.opacity(0.20),
                normalForeground: .primary,
                hoverForeground: .primary
            ))
            .disabled(store.activeScript == nil)
            .help("Edit script")

            Button {
                onPopOut()
            } label: {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 10, weight: .semibold))
                    .frame(width: 24, height: 22)
            }
            .buttonStyle(HoverCapsuleButtonStyle(
                normalBackground: Color.primary.opacity(0.10),
                hoverBackground: Color.primary.opacity(0.20),
                normalForeground: .primary.opacity(0.88),
                hoverForeground: .primary
            ))
            .help("Open floating Teleprompter window")
        }
    }
}
