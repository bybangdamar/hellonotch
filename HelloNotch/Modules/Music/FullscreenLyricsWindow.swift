import AppKit
import Foundation
import SwiftUI

private final class FullscreenLyricsPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

private final class FullscreenLyricsSourceToken {}

final class FullscreenLyricsWindowController: NSObject, NSWindowDelegate {
    private var window: FullscreenLyricsPanel?
    private var keyMonitor: Any?
    private var screenObserver: NSObjectProtocol?
    private let sourceToken = FullscreenLyricsSourceToken()
    private let store: MusicStore
    private let settings: AppSettings

    var isOpen: Bool {
        window != nil
    }

    init(store: MusicStore, settings: AppSettings) {
        self.store = store
        self.settings = settings
        super.init()
    }

    deinit {
        removeMonitors()
    }

    func open() {
        let targetScreen = NSScreen.main ?? NSScreen.screens.first
        let targetFrame = targetScreen?.frame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        if let existing = window {
            existing.setFrame(targetFrame, display: true)
            store.setFullscreenLyricsVisible(true, sourceID: ObjectIdentifier(sourceToken))
            NSApp.activate(ignoringOtherApps: true)
            existing.makeKeyAndOrderFront(nil)
            return
        }

        let contentView = FullscreenLyricsView(
            store: store,
            settings: settings,
            onClose: { [weak self] in
                self?.close()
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
        panel.backgroundColor = .black
        panel.isOpaque = true
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isMovable = false
        panel.isReleasedWhenClosed = false
        panel.delegate = self
        panel.alphaValue = 0
        panel.contentView = NSHostingView(rootView: contentView)

        self.window = panel
        store.setFullscreenLyricsVisible(true, sourceID: ObjectIdentifier(sourceToken))
        installMonitors()

        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.20
            panel.animator().alphaValue = 1.0
        }
    }

    func close() {
        guard let win = window else { return }
        win.close()
    }

    func windowWillClose(_ notification: Notification) {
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
                self.close()
                return nil
            }
            if event.keyCode == 49 { // Spacebar
                self.store.togglePlayPause()
                return nil
            }
            if event.keyCode == 123 { // Left arrow -> -5s
                self.store.seek(to: max(0, self.store.interpolatedElapsedTime - 5))
                return nil
            }
            if event.keyCode == 124 { // Right arrow -> +5s
                self.store.seek(to: self.store.interpolatedElapsedTime + 5)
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
    let onClose: () -> Void

    @State private var isLoadingPulse = false

    private var isPlaying: Bool {
        store.currentTrack?.isPlaying == true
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

    private var glowPalette: NotchAccentPalette {
        settings.musicGlowColor.palette(darkSurface: true)
    }

    var body: some View {
        GeometryReader { geo in
            let horizontalPadding: CGFloat = 56
            let columnSpacing: CGFloat = showLyrics ? 48 : 0
            let contentWidth = max(600, geo.size.width - (horizontalPadding * 2) - columnSpacing)
            let leftWidth = showLyrics ? contentWidth * 0.40 : contentWidth
            let rightWidth = showLyrics ? contentWidth * 0.60 : 0
            let artworkSize: CGFloat = showLyrics ? 260 : 320
            let sourceApp = MediaSourceAppResolver.shared.resolve(for: store.currentTrack?.bundleIdentifier)

            ZStack {
                SingModeBackdropView(colors: backdropColors, isPlaying: isPlaying)
                    .ignoresSafeArea()

                Color.black.opacity(0.36)
                    .ignoresSafeArea()

                VStack(spacing: 0) {
                    // Top bar
                    HStack(spacing: 12) {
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

                        // Lyric Sync Offset (-1.25s .. +1.25s, step 0.25s) & Speed (0.75× .. 1.25×, step 0.05×) dropdowns
                        if showLyrics, case .synced = store.lyricsState {
                            let syncOptions: [TimeInterval] = [-1.25, -1.00, -0.75, -0.50, -0.25, 0.00, 0.25, 0.50, 0.75, 1.00, 1.25]
                            let speedOptions: [Double] = [0.75, 0.80, 0.85, 0.90, 0.95, 1.00, 1.05, 1.10, 1.15, 1.20, 1.25]
                            let formatSync: (TimeInterval) -> String = { value in
                                abs(value) < 0.001 ? "0.00s" : String(format: "%+.2fs", value)
                            }
                            let formatSpeed: (Double) -> String = { value in
                                String(format: "%.2f×", value)
                            }

                            Menu {
                                ForEach(syncOptions, id: \.self) { option in
                                    Button {
                                        store.adjustLyricOffset(by: option - store.lyricTimeOffset)
                                    } label: {
                                        if abs(option - store.lyricTimeOffset) < 0.001 {
                                            Label(formatSync(option), systemImage: "checkmark")
                                        } else {
                                            Text(formatSync(option))
                                        }
                                    }
                                }
                            } label: {
                                HStack(spacing: 5) {
                                    Text("Sync: \(formatSync(store.lyricTimeOffset))")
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
                                ForEach(speedOptions, id: \.self) { option in
                                    Button {
                                        store.adjustLyricSpeed(by: option - store.lyricSpeedMultiplier)
                                    } label: {
                                        if abs(option - store.lyricSpeedMultiplier) < 0.001 {
                                            Label(formatSpeed(option), systemImage: "checkmark")
                                        } else {
                                            Text(formatSpeed(option))
                                        }
                                    }
                                }
                            } label: {
                                HStack(spacing: 5) {
                                    Text("Speed: \(formatSpeed(store.lyricSpeedMultiplier))")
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

                        // Font size dropdown (5 labeled options)
                        if showLyrics {
                            let presets: [(label: String, size: Double)] = [
                                ("Small", 24),
                                ("Medium", 30),
                                ("Large", 34),
                                ("X-Large", 42),
                                ("Huge", 50)
                            ]
                            let currentPreset = presets.min(by: { abs($0.size - settings.musicLyricsFontSize) < abs($1.size - settings.musicLyricsFontSize) }) ?? presets[2]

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
                        }

                        // Reload Lyrics button (re-fetches fresh data from LRCLIB)
                        if showLyrics {
                            Button {
                                store.reloadLyrics()
                            } label: {
                                Image(systemName: "arrow.clockwise")
                                    .font(.system(size: 12.5, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.88))
                                    .frame(width: 32, height: 32)
                            }
                            .buttonStyle(HoverCircleIconButtonStyle(
                                normalBackground: Color.white.opacity(0.12),
                                hoverBackground: Color.white.opacity(0.22)
                            ))
                            .disabled(store.lyricsState == .loading || store.currentTrack == nil)
                            .help("Reload Lyrics from LRCLIB")
                            .transition(.opacity.combined(with: .scale(scale: 0.94)))
                        }

                        // With Lyrics / Without Lyrics toggle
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

                    // Main Sing Mode layout (40% Control / 60% Lyrics)
                    if let track = store.currentTrack {
                        HStack(alignment: .center, spacing: columnSpacing) {
                            // Left Column: Artwork + Metadata + Seek + Transport
                            VStack(spacing: 22) {
                                MusicVinylDiscView(
                                    artwork: store.fullArtwork,
                                    isPlaying: track.isPlaying,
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

                            // Right Column: Fullscreen Synced Lyrics Stage (60% when open, smoothly collapsed to 0 when hidden)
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
                }
            }
        }
        .environment(\.colorScheme, .dark)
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
                                baseFontSize: settings.musicLyricsFontSize
                            )
                            .id(line.id)
                        }

                        Color.clear.frame(height: max(180, height * 0.44))
                    }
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
                    guard let newIdx else { return }
                    withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
                        proxy.scrollTo(newIdx, anchor: UnitPoint(x: 0.5, y: 0.38))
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
            .shadow(color: isActive ? .white.opacity(0.24) : .clear, radius: isActive ? 14 : 0)
            .blur(radius: lineBlur)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .animation(.spring(response: 0.34, dampingFraction: 0.85), value: isActive)
    }
}

private struct SingModeBackdropView: View {
    let colors: [Color]
    let isPlaying: Bool

    var body: some View {
        let c0 = colors.indices.contains(0) ? colors[0] : Color(red: 0.14, green: 0.18, blue: 0.32)
        let c1 = colors.indices.contains(1) ? colors[1] : Color(red: 0.08, green: 0.11, blue: 0.18)
        let c2 = colors.indices.contains(2) ? colors[2] : Color(red: 0.04, green: 0.05, blue: 0.08)

        if isPlaying {
            TimelineView(.animation(minimumInterval: 1.0 / 8.0)) { context in
                let t = context.date.timeIntervalSinceReferenceDate * 0.16
                let dx = Float(sin(t) * 0.10)
                let dy = Float(cos(t * 0.8) * 0.08)
                meshLayer(c0: c0, c1: c1, c2: c2, dx: dx, dy: dy)
            }
        } else {
            meshLayer(c0: c0, c1: c1, c2: c2, dx: 0, dy: 0)
        }
    }

    private func meshLayer(c0: Color, c1: Color, c2: Color, dx: Float, dy: Float) -> some View {
        // MeshGradient is already smoothly interpolated on GPU — no offscreen .blur(radius: 36) texture needed.
        MeshGradient(
            width: 3,
            height: 3,
            points: [
                [0.0, 0.0], [0.5, 0.0], [1.0, 0.0],
                [0.0, 0.5], [0.5 + dx, 0.5 + dy], [1.0, 0.5],
                [0.0, 1.0], [0.5 - dx, 1.0], [1.0, 1.0]
            ],
            colors: [
                c0, c1, c2,
                c1, c0, c1,
                c2, c1, c0
            ]
        )
    }
}
