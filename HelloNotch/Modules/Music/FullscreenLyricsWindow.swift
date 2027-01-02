import AppKit
import Combine
import Foundation
import SwiftUI

private final class FullscreenLyricsPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

private final class FullscreenLyricsSourceToken {}

@MainActor
private final class FullscreenLyricsTransitionModel: ObservableObject {
    @Published var progress: CGFloat = 0.0
    @Published var sourceRect: CGRect = CGRect(x: 420, y: 0, width: 600, height: 220)
    @Published var sourceCornerRadius: CGFloat = 22.0
    @Published var contentOpacity: Double = 0.0
}

final class FullscreenLyricsWindowController: NSObject, NSWindowDelegate {
    private var window: FullscreenLyricsPanel?
    private var keyMonitor: Any?
    private var screenObserver: NSObjectProtocol?
    private var closeFinishWorkItem: DispatchWorkItem?
    private var isClosing = false
    private let transition = FullscreenLyricsTransitionModel()
    private let sourceToken = FullscreenLyricsSourceToken()
    private let store: MusicStore
    private let settings: AppSettings
    private let onDidCoverNotch: (() -> Void)?
    private let onWillRevealFullNotch: (() -> Void)?

    var isOpen: Bool {
        window != nil
    }

    init(
        store: MusicStore,
        settings: AppSettings,
        onDidCoverNotch: (() -> Void)? = nil,
        onWillRevealFullNotch: (() -> Void)? = nil
    ) {
        self.store = store
        self.settings = settings
        self.onDidCoverNotch = onDidCoverNotch
        self.onWillRevealFullNotch = onWillRevealFullNotch
        super.init()
    }

    deinit {
        closeFinishWorkItem?.cancel()
        removeMonitors()
    }

    func open(fromScreenRect sourceScreenRect: NSRect? = nil, onScreen preferredScreen: NSScreen? = nil) {
        closeFinishWorkItem?.cancel()
        closeFinishWorkItem = nil
        isClosing = false

        let targetScreen = preferredScreen ?? NSScreen.main ?? NSScreen.screens.first
        let targetFrame = targetScreen?.frame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let localSourceRect = Self.computeLocalSourceRect(
            from: sourceScreenRect,
            in: targetFrame
        )
        transition.sourceRect = localSourceRect
        transition.sourceCornerRadius = 22.0

        if let existing = window {
            existing.setFrame(targetFrame, display: true)
            store.setFullscreenLyricsVisible(true, sourceID: ObjectIdentifier(sourceToken))
            NSApp.activate(ignoringOtherApps: true)
            existing.makeKeyAndOrderFront(nil)
            withAnimation(.spring(response: 0.46, dampingFraction: 0.88)) {
                transition.progress = 1.0
                transition.contentOpacity = 1.0
            }
            return
        }

        transition.progress = 0.0
        transition.contentOpacity = 0.0

        let contentView = FullscreenLyricsView(
            store: store,
            settings: settings,
            transition: transition,
            onClose: { [weak self] in
                self?.close(reopenFullNotch: true)
            }
        )

        let panel = FullscreenLyricsPanel(
            contentRect: targetFrame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 2)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isMovable = false
        panel.isReleasedWhenClosed = false
        panel.delegate = self
        panel.alphaValue = 1.0
        panel.contentView = NSHostingView(rootView: contentView)

        self.window = panel
        store.setFullscreenLyricsVisible(true, sourceID: ObjectIdentifier(sourceToken))
        installMonitors()

        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)

        DispatchQueue.main.async { [weak self] in
            guard let self, self.window != nil, !self.isClosing else { return }
            withAnimation(.spring(response: 0.48, dampingFraction: 0.88)) {
                self.transition.progress = 1.0
                self.transition.contentOpacity = 1.0
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self] in
                guard let self, self.window != nil, !self.isClosing else { return }
                self.onDidCoverNotch?()
            }
        }
    }

    func close(reopenFullNotch: Bool = false) {
        guard let win = window, !isClosing else { return }
        closeFinishWorkItem?.cancel()
        closeFinishWorkItem = nil

        if !reopenFullNotch {
            win.close()
            return
        }

        isClosing = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
            guard let self, self.isClosing else { return }
            self.onWillRevealFullNotch?()
        }

        withAnimation(.spring(response: 0.38, dampingFraction: 0.90)) {
            transition.progress = 0.0
        }
        withAnimation(.easeOut(duration: 0.22)) {
            transition.contentOpacity = 0.0
        }

        let workItem = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.closeFinishWorkItem = nil
                self.isClosing = false
                self.window?.close()
            }
        }
        closeFinishWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.36, execute: workItem)
    }

    private static func computeLocalSourceRect(from screenRect: NSRect?, in screenFrame: NSRect) -> CGRect {
        guard let screenRect, screenRect.width > 0, screenRect.height > 0 else {
            let fallbackW = min(560, screenFrame.width * 0.4)
            let fallbackH: CGFloat = 210
            return CGRect(
                x: (screenFrame.width - fallbackW) / 2,
                y: 0,
                width: fallbackW,
                height: fallbackH
            )
        }
        let localX = screenRect.minX - screenFrame.minX
        let localY = max(0, screenFrame.maxY - screenRect.maxY)
        return CGRect(x: localX, y: localY, width: screenRect.width, height: screenRect.height)
    }

    func windowWillClose(_ notification: Notification) {
        closeFinishWorkItem?.cancel()
        closeFinishWorkItem = nil
        isClosing = false
        removeMonitors()
        store.setFullscreenLyricsVisible(false, sourceID: ObjectIdentifier(sourceToken))
        if let win = window {
            win.contentView = nil
            win.delegate = nil
            win.orderOut(nil)
        }
        window = nil
    }

    private func installMonitors() {
        removeMonitors()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, let win = self.window, win.isKeyWindow else {
                return event
            }
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)

            if event.keyCode == 53 { // Escape
                self.close(reopenFullNotch: true)
                return nil
            }
            if event.keyCode == 49 { // Spacebar
                self.store.togglePlayPause()
                return nil
            }
            if event.keyCode == 123 { // Left arrow -> -5s
                if let track = self.store.currentTrack, track.duration > 0 {
                    self.store.seek(to: max(0, track.interpolatedElapsedTime() - 5))
                }
                return nil
            }
            if event.keyCode == 124 { // Right arrow -> +5s
                if let track = self.store.currentTrack, track.duration > 0 {
                    self.store.seek(to: min(track.duration, track.interpolatedElapsedTime() + 5))
                }
                return nil
            }
            if flags == .command {
                if event.charactersIgnoringModifiers == "=" || event.charactersIgnoringModifiers == "+" {
                    self.settings.musicLyricsFontSize = min(56, self.settings.musicLyricsFontSize + 2)
                    return nil
                }
                if event.charactersIgnoringModifiers == "-" {
                    self.settings.musicLyricsFontSize = max(24, self.settings.musicLyricsFontSize - 2)
                    return nil
                }
            }
            return event
        }

        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let win = self.window,
                      let screen = win.screen ?? NSScreen.main ?? NSScreen.screens.first else {
                    return
                }
                win.setFrame(screen.frame, display: true)
            }
        }
    }

    private func removeMonitors() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
            self.screenObserver = nil
        }
    }
}

private struct FullscreenLyricsView: View {
    @ObservedObject var store: MusicStore
    @ObservedObject var settings: AppSettings
    @ObservedObject var transition: FullscreenLyricsTransitionModel
    let onClose: () -> Void

    @State private var isLoadingPulse = false
    @State private var showLyricsPicker = false

    private var isPlaying: Bool {
        store.currentTrack?.isPlaying == true && !store.isDisplayInactive
    }

    private var showLyrics: Bool {
        settings.musicLyricsEnabled && settings.musicFullscreenShowLyrics
    }

    private var backdropColors: [Color] {
        if settings.musicUseAlbumAccent, store.albumBackdropColors.count >= 3 {
            return store.albumBackdropColors
        }
        let accent = settings.musicGlowColor.color
        return [
            accent.opacity(0.65),
            Color(red: 0.08, green: 0.11, blue: 0.18),
            Color(red: 0.04, green: 0.05, blue: 0.08)
        ]
    }

    private var activeLyricGlowColor: Color {
        let raw = NSColor(backdropColors.first ?? settings.musicGlowColor.color).usingColorSpace(.sRGB)
            ?? NSColor(srgbRed: 0.65, green: 0.78, blue: 1.0, alpha: 1.0)
        let lum = 0.299 * raw.redComponent + 0.587 * raw.greenComponent + 0.114 * raw.blueComponent
        if lum < 0.44 {
            let lifted = raw.blended(withFraction: 0.50, of: .white) ?? raw
            return Color(nsColor: lifted.withAlphaComponent(1.0))
        }
        return Color(nsColor: raw.withAlphaComponent(1.0))
    }

    private var glowPalette: NotchAccentPalette {
        settings.musicGlowColor.palette(darkSurface: true)
    }

    var body: some View {
        GeometryReader { geo in
            let horizontalPadding: CGFloat = 56
            let columnSpacing: CGFloat = showLyrics ? 30 : 0
            let contentWidth = max(600, geo.size.width - (horizontalPadding * 2) - columnSpacing)
            let leftWidth = showLyrics ? contentWidth * 0.40 : contentWidth
            let rightWidth = showLyrics ? contentWidth * 0.60 : 0
            let artworkSize: CGFloat = showLyrics ? 260 : 320

            let p = max(0, min(1, transition.progress))
            let src = transition.sourceRect
            let currentW = src.width + (geo.size.width - src.width) * p
            let currentH = src.height + (geo.size.height - src.height) * p
            let currentX = src.midX + (geo.size.width * 0.5 - src.midX) * p
            let currentY = src.midY + (geo.size.height * 0.5 - src.midY) * p
            let currentCorner = transition.sourceCornerRadius * (1.0 - p)
            let innerScale = 0.88 + 0.12 * p

            ZStack {
                SingModeBackdropView(colors: backdropColors, isPlaying: isPlaying)

                VStack(spacing: 0) {
                    topBar()

                    if let track = store.currentTrack {
                        HStack(alignment: .center, spacing: columnSpacing) {
                            leftColumn(
                                track: track,
                                leftWidth: leftWidth,
                                artworkSize: artworkSize
                            )

                            lyricsStage(height: geo.size.height - 120)
                                .frame(width: max(0, rightWidth), alignment: .leading)
                                .frame(maxHeight: .infinity)
                                .opacity(showLyrics ? 1.0 : 0.0)
                                .clipped()
                        }
                        .padding(.horizontal, horizontalPadding)
                        .padding(.bottom, 42)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .animation(.spring(response: 0.48, dampingFraction: 0.86), value: showLyrics)
                    } else {
                        emptyStateView
                    }
                }
                .opacity(transition.contentOpacity)
                .scaleEffect(innerScale, anchor: .top)
            }
            .frame(width: max(1, currentW), height: max(1, currentH))
            .background(Color.black)
            .clipShape(RoundedRectangle(cornerRadius: currentCorner, style: .continuous))
            .shadow(color: Color.black.opacity(0.38 * (1.0 - p)), radius: 24 * (1.0 - p), y: 10 * (1.0 - p))
            .position(x: currentX, y: currentY)
        }
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
    }
 
    private func topBar() -> some View {
        let sourceApp = MediaSourceAppResolver.shared.resolve(for: store.currentTrack?.bundleIdentifier)
        return HStack(spacing: 12) {
            if let sourceApp {
                HStack(spacing: 7) {
                    if let icon = sourceApp.icon {
                        Image(nsImage: icon)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: 16, height: 16)
                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    } else {
                        Image(systemName: sourceApp.fallbackSymbol)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.85))
                    }
                    Text(sourceApp.displayName)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.88))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(
                    Capsule()
                        .fill(Color.white.opacity(0.10))
                        .overlay(
                            Capsule()
                                .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.75)
                        )
                )
            }

            Spacer()

            if showLyrics, case .synced = store.lyricsState {
                Menu {
                    ForEach(MusicStore.syncOptions, id: \.self) { option in
                        Button {
                            store.adjustLyricOffset(by: option - store.lyricTimeOffset)
                        } label: {
                            if abs(option - store.lyricTimeOffset) < 0.001 {
                                Label(MusicStore.formatSync(option), systemImage: "checkmark")
                            } else {
                                Text(MusicStore.formatSync(option))
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Text("Sync: \(MusicStore.formatSync(store.lyricTimeOffset))")
                            .monospacedDigit()
                            .foregroundStyle(.white.opacity(abs(store.lyricTimeOffset) > 0.001 ? 0.96 : 0.92))
                        Image(systemName: "chevron.down")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(.white.opacity(0.68))
                    }
                    .font(.system(size: 11, weight: .semibold))
                    .padding(.horizontal, 12)
                    .frame(height: 28)
                    .background(
                        Capsule()
                            .fill(Color.white.opacity(0.10))
                            .overlay(
                                Capsule()
                                    .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.75)
                            )
                    )
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .fixedSize()
                .pointerOnHover()
                .help("Adjust Lyrics Timing Offset")
                .transition(.opacity.combined(with: .scale(scale: 0.94)))

                Menu {
                    ForEach(MusicStore.speedOptions, id: \.self) { option in
                        Button {
                            store.adjustLyricSpeed(by: option - store.lyricSpeedMultiplier)
                        } label: {
                            if abs(option - store.lyricSpeedMultiplier) < 0.001 {
                                Label(MusicStore.formatSpeed(option), systemImage: "checkmark")
                            } else {
                                Text(MusicStore.formatSpeed(option))
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Text("Speed: \(MusicStore.formatSpeed(store.lyricSpeedMultiplier))")
                            .monospacedDigit()
                            .foregroundStyle(.white.opacity(abs(store.lyricSpeedMultiplier - 1.0) > 0.001 ? 0.96 : 0.92))
                        Image(systemName: "chevron.down")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(.white.opacity(0.68))
                    }
                    .font(.system(size: 11, weight: .semibold))
                    .padding(.horizontal, 12)
                    .frame(height: 28)
                    .background(
                        Capsule()
                            .fill(Color.white.opacity(0.10))
                            .overlay(
                                Capsule()
                                    .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.75)
                            )
                    )
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .fixedSize()
                .pointerOnHover()
                .help("Adjust Lyrics Sync Speed")
                .transition(.opacity.combined(with: .scale(scale: 0.94)))
            }

            if showLyrics {
                let presets: [(label: String, size: Double)] = [
                    ("Small", 24),
                    ("Medium", 30),
                    ("Large", 34),
                    ("X-Large", 42),
                    ("Huge", 50)
                ]
                let currentPreset = presets.min(by: {
                    abs($0.size - settings.musicLyricsFontSize) < abs($1.size - settings.musicLyricsFontSize)
                }) ?? presets[2]

                Menu {
                    ForEach(presets, id: \.size) { preset in
                        Button {
                            settings.musicLyricsFontSize = preset.size
                        } label: {
                            if preset.size == currentPreset.size {
                                Label("\(preset.label) (\(Int(preset.size))pt)", systemImage: "checkmark")
                            } else {
                                Text("\(preset.label) (\(Int(preset.size))pt)")
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Text(currentPreset.label)
                            .foregroundStyle(.white.opacity(0.92))
                        Image(systemName: "chevron.down")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(.white.opacity(0.68))
                    }
                    .font(.system(size: 11, weight: .semibold))
                    .padding(.horizontal, 12)
                    .frame(height: 28)
                    .background(
                        Capsule()
                            .fill(Color.white.opacity(0.10))
                            .overlay(
                                Capsule()
                                    .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.75)
                            )
                    )
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .fixedSize()
                .pointerOnHover()
                .help("Choose Lyrics Font Size")
                .transition(.opacity.combined(with: .scale(scale: 0.94)))

                Button {
                    showLyricsPicker = true
                    store.loadLyricsCandidatesIfNeeded()
                } label: {
                    Image(systemName: "music.note.list")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(store.isUsingManualLyricsOverride ? glowPalette.accent : .white.opacity(0.88))
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(HoverCircleIconButtonStyle(
                    normalBackground: store.isUsingManualLyricsOverride ? glowPalette.accent.opacity(0.20) : Color.white.opacity(0.12),
                    hoverBackground: store.isUsingManualLyricsOverride ? glowPalette.accent.opacity(0.30) : Color.white.opacity(0.22)
                ))
                .disabled(store.currentTrack == nil)
                .help("Choose Lyrics Version from LRCLIB")
                .transition(.opacity.combined(with: .scale(scale: 0.94)))
                .popover(isPresented: $showLyricsPicker, arrowEdge: .bottom) {
                    LyricsCandidatePickerView(
                        store: store,
                        accentColor: glowPalette.accent,
                        showPreviewLine: true
                    ) {
                        showLyricsPicker = false
                    }
                }
            }

            Button {
                if !settings.musicLyricsEnabled {
                    DispatchQueue.main.async {
                        NotchNativeAlert.confirm(
                            title: "Enable Online Synced Lyrics?",
                            message: "Track title, artist, and duration will be queried from lrclib.net when lyrics are opened. Results are cached locally for offline reuse.",
                            confirmTitle: "Enable",
                            isDestructive: false
                        ) {
                            settings.musicLyricsEnabled = true
                            withAnimation(.spring(response: 0.48, dampingFraction: 0.86)) {
                                settings.musicFullscreenShowLyrics = true
                            }
                        }
                    }
                } else {
                    withAnimation(.spring(response: 0.48, dampingFraction: 0.86)) {
                        settings.musicFullscreenShowLyrics.toggle()
                    }
                }
            } label: {
                Image(systemName: showLyrics ? "quote.bubble.fill" : "quote.bubble")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(showLyrics ? glowPalette.accent : .white.opacity(0.88))
                    .frame(width: 32, height: 32)
            }
            .buttonStyle(HoverCircleIconButtonStyle(
                normalBackground: showLyrics ? glowPalette.accent.opacity(0.20) : Color.white.opacity(0.12),
                hoverBackground: showLyrics ? glowPalette.accent.opacity(0.30) : Color.white.opacity(0.22)
            ))
            .help(showLyrics ? "Hide Lyrics" : "Show Lyrics")

            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.9))
                    .frame(width: 32, height: 32)
            }
            .buttonStyle(HoverCircleIconButtonStyle(
                normalBackground: Color.white.opacity(0.12),
                hoverBackground: Color.white.opacity(0.24)
            ))
            .help("Close Fullscreen Lyrics (Esc)")
        }
        .padding(.horizontal, 36)
        .padding(.top, 38)
        .padding(.bottom, 16)
    }

    private func leftColumn(
        track: NowPlayingTrack,
        leftWidth: CGFloat,
        artworkSize: CGFloat
    ) -> some View {
        let sourceApp = MediaSourceAppResolver.shared.resolve(for: track.bundleIdentifier)
        return VStack(spacing: 22) {

            MusicVinylDiscView(
                artwork: store.fullArtwork,
                isPlaying: isPlaying,
                size: artworkSize,
                accentColor: glowPalette.accent,
                ambientColor: glowPalette.ambient,
                isDarkSurface: true
            )

            VStack(spacing: 6) {
                Text(track.title)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)

                let subtitle = track.subtitleText.isEmpty ? (sourceApp?.displayName ?? "Now Playing") : track.subtitleText
                Text(subtitle)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.white.opacity(0.68))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }
            .frame(maxWidth: leftWidth)

            MusicLiveSeekBarContainer(
                clock: store.playbackClock,
                duration: track.duration,
                accentColor: glowPalette.accent,
                textColor: .white.opacity(0.72),
                trackBackgroundColor: Color.white.opacity(0.22)
            ) { target in
                store.seek(to: target)
            }
            .frame(maxWidth: 320)

            HStack(spacing: 28) {
                Button {
                    store.previousTrack()
                } label: {
                    Image(systemName: "backward.fill")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.88))
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(HoverCircleIconButtonStyle(
                    normalBackground: Color.white.opacity(0.08),
                    hoverBackground: Color.white.opacity(0.20)
                ))
                .help("Previous Track")

                Button {
                    store.togglePlayPause()
                } label: {
                    Image(systemName: track.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(glowPalette.buttonForeground)
                        .offset(x: track.isPlaying ? 0 : 1.5)
                        .frame(width: 56, height: 56)
                }
                .buttonStyle(HoverCircleIconButtonStyle(
                    normalBackground: glowPalette.buttonFill,
                    hoverBackground: glowPalette.buttonFill.opacity(0.88)
                ))
                .shadow(color: .black.opacity(0.30), radius: 14, y: 6)
                .help(track.isPlaying ? "Pause (Space)" : "Play (Space)")

                Button {
                    store.nextTrack()
                } label: {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.88))
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(HoverCircleIconButtonStyle(
                    normalBackground: Color.white.opacity(0.08),
                    hoverBackground: Color.white.opacity(0.20)
                ))
                .help("Next Track")
            }
        }
        .frame(width: leftWidth)
    }

    private var emptyStateView: some View {
        VStack(spacing: 14) {
            Image(systemName: "music.note.list")
                .font(.system(size: 46, weight: .light))
                .foregroundStyle(.white.opacity(0.55))
            Text("Nothing Playing")
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(.white)
            Text("Play music in Spotify, Apple Music, Chrome, or Safari")
                .font(.system(size: 14))
                .foregroundStyle(.white.opacity(0.62))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func lyricsStage(height: CGFloat) -> some View {
        switch store.lyricsState {
        case .idle, .loading:
            VStack(spacing: 12) {
                Text("Loading lyrics...")
                    .font(.system(size: 24, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(isLoadingPulse ? 0.42 : 0.86))
                    .animation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: isLoadingPulse)
                    .onAppear { isLoadingPulse = true }
                    .onDisappear { isLoadingPulse = false }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

        case .notFound:
            VStack(spacing: 12) {
                Image(systemName: "quote.bubble")
                    .font(.system(size: 40, weight: .light))
                    .foregroundStyle(.white.opacity(0.50))
                Text("No Lyrics Found")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(.white.opacity(0.88))
                Text("We couldn't find lyrics for this track on LRCLIB.")
                    .font(.system(size: 14))
                    .foregroundStyle(.white.opacity(0.56))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

        case .instrumental:
            VStack(spacing: 12) {
                Image(systemName: "music.quarternote.3")
                    .font(.system(size: 48, weight: .medium))
                    .foregroundStyle(.white.opacity(0.82))
                Text("Instrumental")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

        case .plain(let lines):
            VStack(alignment: .leading, spacing: 14) {
                Text("Unsynced Lyrics")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.86))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(
                        Capsule()
                            .fill(Color.white.opacity(0.14))
                    )

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                            if line.isEmpty {
                                Spacer().frame(height: 8)
                            } else {
                                Text(line)
                                    .font(.system(size: max(20, settings.musicLyricsFontSize * 0.72), weight: .semibold, design: .rounded))
                                    .foregroundStyle(.white.opacity(0.86))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .padding(.vertical, 24)
                }
                .mask(
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0.0),
                            .init(color: .black, location: 0.06),
                            .init(color: .black, location: 0.90),
                            .init(color: .clear, location: 1.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            }
            .padding(.leading, 18)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)

        case .synced(let lines):
            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(alignment: .leading, spacing: 22) {
                        Color.clear.frame(height: max(120, height * 0.34))

                        ForEach(lines) { line in
                            SyncedLyricRowView(
                                line: line,
                                activeIndex: store.activeLyricLineIndex,
                                baseFontSize: settings.musicLyricsFontSize,
                                glowColor: activeLyricGlowColor,
                                isPlaying: isPlaying && showLyrics
                            )
                            .id(line.id)
                        }

                        Color.clear.frame(height: max(180, height * 0.44))
                    }
                    .padding(.leading, 18)
                    .padding(.trailing, 24)
                }
                .allowsHitTesting(false)
                .mask(
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0.0),
                            .init(color: .black, location: 0.14),
                            .init(color: .black, location: 0.84),
                            .init(color: .clear, location: 1.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .onAppear {
                    if let active = store.activeLyricLineIndex {
                        proxy.scrollTo(active, anchor: UnitPoint(x: 0.5, y: 0.38))
                    }
                }
                .onChange(of: store.activeLyricLineIndex) { _, newIdx in
                    guard showLyrics, let newIdx else { return }
                    withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
                        proxy.scrollTo(newIdx, anchor: UnitPoint(x: 0.5, y: 0.38))
                    }
                }
                .onChange(of: showLyrics) { _, visible in
                    if visible, let active = store.activeLyricLineIndex {
                        proxy.scrollTo(active, anchor: UnitPoint(x: 0.5, y: 0.38))
                    }
                }
            }
        }
    }
}

private struct SyncedLyricRowView: View {
    let line: LyricLine
    let activeIndex: Int?
    let baseFontSize: Double
    let glowColor: Color
    let isPlaying: Bool

    private var distance: Int {
        guard let activeIndex else { return 3 }
        return abs(line.id - activeIndex)
    }

    private var isActive: Bool {
        activeIndex == line.id
    }

    private var displayText: String {
        line.text.isEmpty ? "♪" : line.text
    }

    private var lineOpacity: Double {
        if isActive { return 1.0 }
        switch distance {
        case 1: return 0.44
        case 2: return 0.30
        default: return 0.22
        }
    }

    private var lineBlur: CGFloat {
        if isActive { return 0 }
        switch distance {
        case 1: return 0.7
        case 2: return 1.4
        default: return 2.2
        }
    }

    var body: some View {
        Text(displayText)
            .font(.system(
                size: isActive ? CGFloat(baseFontSize) : CGFloat(baseFontSize * 0.82),
                weight: isActive ? .bold : .semibold,
                design: .rounded
            ))
            .foregroundStyle(.white.opacity(lineOpacity))
            .modifier(
                ActiveLyricSheenModifier(
                    isActive: isActive && isPlaying,
                    tint: glowColor
                )
            )
            .shadow(color: isActive ? .white.opacity(0.30) : .clear, radius: isActive ? 6 : 0)
            .shadow(color: isActive ? glowColor.opacity(0.54) : .clear, radius: isActive ? 22 : 0)
            .blur(radius: lineBlur)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .animation(.spring(response: 0.34, dampingFraction: 0.85), value: isActive)
    }
}

private struct ActiveLyricSheenModifier: ViewModifier {
    let isActive: Bool
    let tint: Color

    @State private var startDate: Date = Date()
    @State private var lineWidth: CGFloat = 320

    func body(content: Content) -> some View {
        if isActive {
            TimelineView(.animation(minimumInterval: 1.0 / 24.0)) { timeline in
                let elapsed = Float(max(0.0, timeline.date.timeIntervalSince(startDate)))
                content.colorEffect(
                    ShaderLibrary.lyricActiveSheen(
                        .float(Float(max(1.0, lineWidth))),
                        .float(elapsed),
                        .color(tint)
                    )
                )
            }
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.size.width
            } action: { newWidth in
                lineWidth = newWidth
            }
            .onAppear { startDate = Date() }
        } else {
            content
        }
    }
}

private struct SingModeBackdropView: View {
    let colors: [Color]
    let isPlaying: Bool

    private static let colorTransitionDuration: TimeInterval = 0.95

    @State private var accumulatedTime: TimeInterval = 0
    @State private var resumeDate: Date?
    @State private var fromPalette: [SIMD3<Float>]
    @State private var toPalette: [SIMD3<Float>]
    @State private var transitionStartDate: Date?
    @State private var transitionCleanupTask: Task<Void, Never>?

    init(colors: [Color], isPlaying: Bool) {
        self.colors = colors
        self.isPlaying = isPlaying
        let initial = Self.buildFourColorPalette(colors)
        _fromPalette = State(initialValue: initial)
        _toPalette = State(initialValue: initial)
    }

    private var targetPalette: [SIMD3<Float>] {
        Self.buildFourColorPalette(colors)
    }

    private var needsLiveTicks: Bool {
        isPlaying || transitionStartDate != nil
    }

    var body: some View {
        GeometryReader { geo in
            let viewSize = geo.size

            TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: !needsLiveTicks)) { timeline in
                let liveDelta = (isPlaying && resumeDate != nil)
                    ? max(0.0, timeline.date.timeIntervalSince(resumeDate!))
                    : 0.0
                let shaderTime = Float(accumulatedTime + liveDelta)
                let blended = interpolatedPalette(at: timeline.date)

                let shader = ShaderLibrary.albumAura(
                    .float2(Float(max(1.0, viewSize.width)), Float(max(1.0, viewSize.height))),
                    .float(shaderTime),
                    .color(Self.makeColor(blended[0])),
                    .color(Self.makeColor(blended[1])),
                    .color(Self.makeColor(blended[2])),
                    .color(Self.makeColor(blended[3])),
                    .float(0.24)
                )

                Rectangle()
                    .fill(Color.white)
                    .colorEffect(shader)
            }
        }
        .onAppear {
            let initial = Self.buildFourColorPalette(colors)
            fromPalette = initial
            toPalette = initial
            if isPlaying {
                resumeDate = Date()
            }
        }
        .onChange(of: isPlaying) { _, playing in
            if playing {
                resumeDate = Date()
            } else if let r = resumeDate {
                accumulatedTime += max(0.0, Date().timeIntervalSince(r))
                resumeDate = nil
            }
        }
        .onChange(of: targetPalette) { _, newPalette in
            let now = Date()
            fromPalette = interpolatedPalette(at: now)
            toPalette = newPalette
            transitionStartDate = now

            transitionCleanupTask?.cancel()
            transitionCleanupTask = Task { @MainActor in
                try? await Task.sleep(for: .seconds(Self.colorTransitionDuration + 0.08))
                guard !Task.isCancelled else { return }
                fromPalette = toPalette
                transitionStartDate = nil
            }
        }
        .onDisappear {
            transitionCleanupTask?.cancel()
            transitionCleanupTask = nil
            if let r = resumeDate {
                accumulatedTime += max(0.0, Date().timeIntervalSince(r))
                resumeDate = nil
            }
            transitionStartDate = nil
        }
    }

    private func interpolatedPalette(at date: Date) -> [SIMD3<Float>] {
        guard let start = transitionStartDate else { return toPalette }
        let raw = max(0.0, min(1.0, date.timeIntervalSince(start) / Self.colorTransitionDuration))
        let u = Float(raw * raw * (3.0 - 2.0 * raw))
        return zip(fromPalette, toPalette).map { a, b in
            a + (b - a) * u
        }
    }

    private static func makeColor(_ rgb: SIMD3<Float>) -> Color {
        Color(nsColor: NSColor(
            srgbRed: CGFloat(rgb.x),
            green: CGFloat(rgb.y),
            blue: CGFloat(rgb.z),
            alpha: 1.0
        ))
    }

    private static func resolvedAuraRGB(_ color: Color) -> SIMD3<Float> {
        let base = NSColor(color).usingColorSpace(.sRGB)
            ?? NSColor(srgbRed: 0.14, green: 0.18, blue: 0.32, alpha: 1.0)
        let a = Float(max(0.0, min(1.0, base.alphaComponent)))
        let invA: Float = 1.0 - a
        let r: Float = Float(base.redComponent) * a + 0.04 * invA
        let g: Float = Float(base.greenComponent) * a + 0.05 * invA
        let b: Float = Float(base.blueComponent) * a + 0.08 * invA
        return SIMD3<Float>(min(1.0, max(0.0, r)), min(1.0, max(0.0, g)), min(1.0, max(0.0, b)))
    }


    private static func buildFourColorPalette(_ colors: [Color]) -> [SIMD3<Float>] {
        let c0 = resolvedAuraRGB(colors.indices.contains(0) ? colors[0] : Color(red: 0.18, green: 0.24, blue: 0.42))
        let c1 = resolvedAuraRGB(colors.indices.contains(1) ? colors[1] : Color(red: 0.10, green: 0.13, blue: 0.24))
        let c2 = resolvedAuraRGB(colors.indices.contains(2) ? colors[2] : Color(red: 0.05, green: 0.06, blue: 0.11))
        let c3: SIMD3<Float>
        if colors.indices.contains(3) {
            c3 = resolvedAuraRGB(colors[3])
        } else {
            c3 = (c0 * 0.52 + c2 * 0.48) * 0.88
        }
        return [c0, c1, c2, c3]
    }
}
