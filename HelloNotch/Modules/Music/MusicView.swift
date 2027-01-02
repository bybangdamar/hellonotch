import AppKit
import SwiftUI

struct MusicVinylDiscView: View {
    let artwork: NSImage?
    let isPlaying: Bool
    let size: CGFloat
    let accentColor: Color
    let ambientColor: Color
    var isDarkSurface: Bool = true
    var showShadow: Bool = true

    /// 1 full rotation every 18 seconds (gentle, calm vinyl feel).
    private let rotationDuration: Double = 18.0
    private var degreesPerSecond: Double { 360.0 / rotationDuration }

    @State private var baseAngle: Double = 0
    @State private var animatedOffset: Double = 0
    @State private var playStartedAt: Date?

    var body: some View {
        let isTiny = size < 32
        let holeSize = isTiny ? max(3.2, size * 0.18) : max(10, size * 0.16)
        let centerRingSize = isTiny ? max(5.6, size * 0.31) : max(18, size * 0.25)

        discContent(holeSize: holeSize, centerRingSize: centerRingSize, isTiny: isTiny)
            .rotationEffect(.degrees(baseAngle + animatedOffset))
            .onAppear {
                if isPlaying && playStartedAt == nil {
                    startSpinning()
                }
            }
            .onChange(of: isPlaying) { _, playing in
                if playing {
                    startSpinning()
                } else {
                    stopSpinningAndFreezeAngle()
                }
            }
            .frame(width: size, height: size)
        .overlay(
            // Subtle static diagonal specular sheen so the disc feels physical while spinning.
            Circle()
                .fill(
                    AngularGradient(
                        stops: [
                            .init(color: .white.opacity(0.0), location: 0.0),
                            .init(color: .white.opacity(0.14), location: 0.10),
                            .init(color: .white.opacity(0.0), location: 0.22),
                            .init(color: .white.opacity(0.0), location: 0.50),
                            .init(color: .white.opacity(0.10), location: 0.62),
                            .init(color: .white.opacity(0.0), location: 0.74),
                            .init(color: .white.opacity(0.0), location: 1.0)
                        ],
                        center: .center
                    )
                )
                .allowsHitTesting(false)
        )
        .overlay(
            Circle()
                .strokeBorder(
                    Color.white.opacity(isDarkSurface ? 0.18 : 0.28),
                    lineWidth: size >= 180 ? 1.5 : (size < 32 ? 0.55 : 0.9)
                )
        )
        .shadow(
            color: showShadow ? Color.black.opacity(isDarkSurface ? 0.42 : 0.18) : .clear,
            radius: size >= 180 ? 28 : 8,
            y: size >= 180 ? 14 : 4
        )
    }

    private func startSpinning() {
        playStartedAt = Date()
        animatedOffset = 0
        withAnimation(.linear(duration: rotationDuration).repeatForever(autoreverses: false)) {
            animatedOffset = 360.0
        }
    }

    private func stopSpinningAndFreezeAngle() {
        let now = Date()
        let delta = playStartedAt.map { max(0, now.timeIntervalSince($0)) * degreesPerSecond } ?? 0
        playStartedAt = nil
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            baseAngle = (baseAngle + delta).truncatingRemainder(dividingBy: 360.0)
            animatedOffset = 0
        }
    }

    private func discContent(holeSize: CGFloat, centerRingSize: CGFloat, isTiny: Bool) -> some View {
        ZStack {
            // Album artwork clipped into a circular disc
            if let artwork {
                Image(nsImage: artwork)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: size, height: size)
                    .clipShape(Circle())
            } else {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [
                                ambientColor.opacity(0.45),
                                ambientColor.opacity(0.18)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                Image(systemName: "music.note")
                    .font(.system(size: size * 0.28, weight: .semibold))
                    .foregroundStyle(accentColor)
            }

            // Subtle vinyl groove rings
            if !isTiny {
                Circle()
                    .strokeBorder(Color.black.opacity(0.14), lineWidth: size >= 180 ? 1.2 : 0.6)
                    .padding(size * 0.08)
                Circle()
                    .strokeBorder(Color.white.opacity(0.08), lineWidth: size >= 180 ? 0.8 : 0.4)
                    .padding(size * 0.16)
            }

            // Center disc collar & spindle hole
            Circle()
                .fill(isDarkSurface ? Color.white.opacity(0.16) : Color.black.opacity(0.12))
                .frame(width: centerRingSize, height: centerRingSize)
                .overlay(
                    Circle()
                        .strokeBorder(Color.white.opacity(0.28), lineWidth: size >= 180 ? 1.0 : (isTiny ? 0.4 : 0.6))
                )

            Circle()
                .fill(isDarkSurface ? Color(white: 0.09) : Color(white: 0.95))
                .frame(width: holeSize, height: holeSize)
                .overlay(
                    Circle()
                        .strokeBorder(Color.black.opacity(0.35), lineWidth: size >= 180 ? 1.2 : (isTiny ? 0.4 : 0.6))
                )
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
    }
}

struct MusicEqualizerBarsView: View {
    let isPlaying: Bool
    let tint: Color

    private let barCount = 4
    private let staticHeights: [CGFloat] = [3.5, 6.0, 4.5, 3.5]

    var body: some View {
        if isPlaying {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                HStack(alignment: .center, spacing: 2.0) {
                    ForEach(0..<barCount, id: \.self) { index in
                        Capsule(style: .continuous)
                            .fill(tint)
                            .frame(width: 2.3, height: barHeight(index: index, time: t))
                    }
                }
                .frame(width: 16, height: 14, alignment: .center)
            }
        } else {
            HStack(alignment: .center, spacing: 2.0) {
                ForEach(0..<barCount, id: \.self) { index in
                    Capsule(style: .continuous)
                        .fill(tint.opacity(0.65))
                        .frame(width: 2.3, height: staticHeights[index])
                }
            }
            .frame(width: 16, height: 14, alignment: .center)
        }
    }

    private func barHeight(index: Int, time: TimeInterval) -> CGFloat {
        let phase = Double(index) * 1.15
        let primary = sin(time * 5.2 + phase)
        let secondary = sin(time * 8.4 + phase * 1.6) * 0.45
        let normalized = min(1.0, max(0.0, (primary + secondary + 1.45) / 2.9))
        return 3.0 + CGFloat(normalized) * 10.0
    }
}

struct MusicView: View {
    @ObservedObject var store: MusicStore
    @ObservedObject var settings: AppSettings
    let onOpenFullscreenLyrics: () -> Void
    var onPopoverVisibilityChanged: ((Bool) -> Void)? = nil

    @State private var isLoadingPulse = false
    @State private var showLyricsPicker = false

    private var ambientTint: Color {
        if settings.musicUseAlbumAccent, let albumColor = store.albumAccentColor {
            return albumColor
        }
        return settings.musicGlowColor.color
    }

    private var ambientPalette: NotchAccentPalette {
        NotchAccentPalette.resolve(tint: ambientTint, darkSurface: settings.isDarkSurface)
    }

    private var glowPalette: NotchAccentPalette {
        settings.musicGlowColor.palette(darkSurface: settings.isDarkSurface)
    }

    private var isInlineLyricsActive: Bool {
        settings.musicLyricsEnabled && settings.musicShowInlineLyrics
    }

    var body: some View {
        Group {
            if let track = store.currentTrack {
                activePlaybackView(track: track)
            } else {
                emptyStateView
            }
        }
        .padding(.top, 2)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: showLyricsPicker) { _, newValue in
            onPopoverVisibilityChanged?(newValue)
        }
        .onDisappear {
            onPopoverVisibilityChanged?(false)
        }
    }

    // MARK: - Active Playback Card

    private func activePlaybackView(track: NowPlayingTrack) -> some View {
        let sourceApp = MediaSourceAppResolver.shared.resolve(for: track.bundleIdentifier)
        let subtitle = track.subtitleText.isEmpty ? (sourceApp?.displayName ?? "Now Playing") : track.subtitleText
        let compactMode = isInlineLyricsActive

        return ZStack {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.primary.opacity(0.055))
                .overlay {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(
                            RadialGradient(
                                colors: [
                                    ambientPalette.ambient.opacity(settings.isDarkSurface ? 0.16 : 0.09),
                                    .clear
                                ],
                                center: UnitPoint(x: 0.14, y: 0.50),
                                startRadius: 8,
                                endRadius: 210
                            )
                        )
                        .allowsHitTesting(false)
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.09), lineWidth: 0.75)
                )

            VStack(spacing: compactMode ? 6 : 0) {
                // Line 1: Source music (left) | Lyrics toggle & Fullscreen (right)
                HStack(alignment: .center, spacing: 8) {
                    sourceAppPill(sourceApp: sourceApp)
                    Spacer(minLength: 8)
                    phase2TrailingSlot()
                }

                Spacer(minLength: compactMode ? 2 : 6)

                // Line 2: Larger vinyl disc cover (left) | Title, Artist, Seek Bar (right)
                HStack(alignment: .center, spacing: compactMode ? 14 : 18) {
                    artworkView(
                        isPlaying: track.isPlaying,
                        size: compactMode ? 56 : 82
                    )

                    VStack(alignment: .leading, spacing: compactMode ? 3 : 6) {
                        Text(track.title)
                            .font(.system(size: compactMode ? 13.5 : 15, weight: .bold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)

                        Text(subtitle)
                            .font(.system(size: compactMode ? 11 : 12, weight: .medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)

                        MusicLiveSeekBarContainer(
                            clock: store.playbackClock,
                            duration: track.duration,
                            accentColor: glowPalette.accent
                        ) { targetSeconds in
                            store.seek(to: targetSeconds)
                        }
                        .padding(.top, compactMode ? 0 : 2)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                Spacer(minLength: compactMode ? 2 : 6)

                // Line 3: Centered Transport Controls near bottom border
                HStack(spacing: 18) {
                    Button {
                        store.previousTrack()
                    } label: {
                        Image(systemName: "backward.fill")
                            .font(.system(size: compactMode ? 11.5 : 13, weight: .semibold))
                            .foregroundStyle(.primary.opacity(0.86))
                            .frame(width: compactMode ? 26 : 32, height: compactMode ? 26 : 32)
                    }
                    .buttonStyle(HoverCircleIconButtonStyle())
                    .help("Previous Track")

                    Button {
                        store.togglePlayPause()
                    } label: {
                        Image(systemName: track.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: compactMode ? 13 : 15, weight: .bold))
                            .foregroundStyle(glowPalette.buttonForeground)
                            .offset(x: track.isPlaying ? 0 : 1)
                            .frame(width: compactMode ? 30 : 38, height: compactMode ? 30 : 38)
                    }
                    .buttonStyle(MusicPrimaryTransportButtonStyle(palette: glowPalette))
                    .help(track.isPlaying ? "Pause" : "Play")

                    Button {
                        store.nextTrack()
                    } label: {
                        Image(systemName: "forward.fill")
                            .font(.system(size: compactMode ? 11.5 : 13, weight: .semibold))
                            .foregroundStyle(.primary.opacity(0.86))
                            .frame(width: compactMode ? 26 : 32, height: compactMode ? 26 : 32)
                    }
                    .buttonStyle(HoverCircleIconButtonStyle())
                    .help("Next Track")
                }
                .frame(maxWidth: .infinity, alignment: .center)

                if compactMode {
                    Rectangle()
                        .fill(Color.primary.opacity(0.08))
                        .frame(height: 0.75)

                    inlineLyricsFooter
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 9)
            .padding(.bottom, compactMode ? 8 : 11)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.spring(response: 0.28, dampingFraction: 0.86), value: compactMode)
    }

    private func artworkView(isPlaying: Bool, size: CGFloat) -> some View {
        let glowSize = size + 20

        return ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            ambientPalette.ambient.opacity(settings.isDarkSurface ? 0.42 : 0.24),
                            .clear
                        ],
                        center: .center,
                        startRadius: 6,
                        endRadius: glowSize * 0.54
                    )
                )
                .frame(width: glowSize, height: glowSize)
                .allowsHitTesting(false)

            MusicVinylDiscView(
                artwork: store.fullArtwork,
                isPlaying: isPlaying && !store.isDisplayInactive,
                size: size,
                accentColor: glowPalette.accent,
                ambientColor: ambientPalette.ambient,
                isDarkSurface: settings.isDarkSurface
            )
        }
        .frame(width: size + 8, height: size + 8)
    }

    private func sourceAppPill(sourceApp: ResolvedMediaSourceApp?) -> some View {
        HStack(spacing: 6) {
            if let icon = sourceApp?.icon {
                Image(nsImage: icon)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 14, height: 14)
                    .clipShape(RoundedRectangle(cornerRadius: 3.5, style: .continuous))
            } else {
                Image(systemName: sourceApp?.fallbackSymbol ?? "music.note")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(glowPalette.accent)
            }

            Text(sourceApp?.displayName ?? "Now Playing")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(.primary.opacity(0.86))
                .lineLimit(1)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            Capsule()
                .fill(Color.primary.opacity(0.06))
                .overlay(
                    Capsule()
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.6)
                )
        )
    }

    private func phase2TrailingSlot() -> some View {
        HStack(spacing: 5) {
            if isInlineLyricsActive {
                if case .synced = store.lyricsState {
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
                        HStack(spacing: 3) {
                            Text(MusicStore.formatSync(store.lyricTimeOffset))
                                .monospacedDigit()
                            Image(systemName: "chevron.down")
                                .font(.system(size: 7.5, weight: .bold))
                                .foregroundStyle(.primary.opacity(0.55))
                        }
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(abs(store.lyricTimeOffset) > 0.001 ? glowPalette.accent : .primary.opacity(0.80))
                        .padding(.horizontal, 7)
                        .frame(height: 24)
                        .background(
                            Capsule()
                                .fill(abs(store.lyricTimeOffset) > 0.001 ? glowPalette.accent.opacity(0.16) : Color.primary.opacity(0.08))
                        )
                    }
                    .menuStyle(.button)
                    .buttonStyle(.plain)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .pointerOnHover()
                    .help("Adjust Lyrics Timing Offset")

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
                        HStack(spacing: 3) {
                            Text(MusicStore.formatSpeed(store.lyricSpeedMultiplier))
                                .monospacedDigit()
                            Image(systemName: "chevron.down")
                                .font(.system(size: 7.5, weight: .bold))
                                .foregroundStyle(.primary.opacity(0.55))
                        }
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(abs(store.lyricSpeedMultiplier - 1.0) > 0.001 ? glowPalette.accent : .primary.opacity(0.80))
                        .padding(.horizontal, 7)
                        .frame(height: 24)
                        .background(
                            Capsule()
                                .fill(abs(store.lyricSpeedMultiplier - 1.0) > 0.001 ? glowPalette.accent.opacity(0.16) : Color.primary.opacity(0.08))
                        )
                    }
                    .menuStyle(.button)
                    .buttonStyle(.plain)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .pointerOnHover()
                    .help("Adjust Lyrics Sync Speed")
                }

                Button {
                    showLyricsPicker = true
                    store.loadLyricsCandidatesIfNeeded()
                } label: {
                    Image(systemName: "music.note.list")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(store.isUsingManualLyricsOverride ? glowPalette.accent : .primary.opacity(0.74))
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(HoverCircleIconButtonStyle(
                    normalBackground: store.isUsingManualLyricsOverride ? glowPalette.accent.opacity(0.16) : Color.primary.opacity(0.08),
                    hoverBackground: store.isUsingManualLyricsOverride ? glowPalette.accent.opacity(0.24) : Color.primary.opacity(0.16)
                ))
                .disabled(store.currentTrack == nil)
                .help("Choose Lyrics Version from LRCLIB")
                .popover(isPresented: $showLyricsPicker, arrowEdge: .bottom) {
                    LyricsCandidatePickerView(
                        store: store,
                        accentColor: glowPalette.accent,
                        showPreviewLine: false
                    ) {
                        showLyricsPicker = false
                    }
                }
            }

            Button {
                if !settings.musicLyricsEnabled {
                    promptEnableLyricsIfNeeded {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
                            settings.musicShowInlineLyrics = true
                        }
                    }
                } else {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
                        settings.musicShowInlineLyrics.toggle()
                    }
                }
            } label: {
                Image(systemName: isInlineLyricsActive ? "quote.bubble.fill" : "quote.bubble")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(isInlineLyricsActive ? glowPalette.accent : .primary.opacity(0.72))
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(HoverCircleIconButtonStyle(
                normalBackground: isInlineLyricsActive ? glowPalette.accent.opacity(0.16) : Color.primary.opacity(0.08),
                hoverBackground: isInlineLyricsActive ? glowPalette.accent.opacity(0.24) : Color.primary.opacity(0.16)
            ))
            .help(isInlineLyricsActive ? "Hide Inline Lyrics" : "Show Inline Lyrics")

            Button {
                promptEnableLyricsIfNeeded {
                    onOpenFullscreenLyrics()
                }
            } label: {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.primary.opacity(0.74))
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(HoverCircleIconButtonStyle(
                normalBackground: Color.primary.opacity(0.08),
                hoverBackground: Color.primary.opacity(0.16)
            ))
            .help("Open Fullscreen Lyrics")
        }
        .frame(minHeight: 24, alignment: .trailing)
    }

    private func promptEnableLyricsIfNeeded(then action: @escaping () -> Void) {
        if settings.musicLyricsEnabled {
            action()
            return
        }
        DispatchQueue.main.async {
            NotchNativeAlert.confirm(
                title: "Enable Online Synced Lyrics?",
                message: "Track title, artist, and duration will be queried from lrclib.net when lyrics are opened. Results are cached locally for offline reuse.",
                confirmTitle: "Enable",
                isDestructive: false
            ) {
                settings.musicLyricsEnabled = true
                action()
            }
        }
    }

    @ViewBuilder
    private var inlineLyricsFooter: some View {
        Group {
            switch store.lyricsState {
            case .idle, .loading:
                Text("Loading lyrics...")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .opacity(isLoadingPulse ? 0.45 : 0.85)
                    .animation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: isLoadingPulse)
                    .onAppear { isLoadingPulse = true }
                    .onDisappear { isLoadingPulse = false }

            case .notFound:
                Text("No lyrics found")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)

            case .instrumental:
                HStack(spacing: 5) {
                    Image(systemName: "music.quarternote.3")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(glowPalette.accent)
                    Text("Instrumental")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.secondary)
                }

            case .plain(let lines):
                HStack(alignment: .center, spacing: 8) {
                    Text("Unsynced")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(glowPalette.accent)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            Capsule()
                                .fill(glowPalette.accent.opacity(0.14))
                        )

                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 2) {
                            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                                if !line.isEmpty {
                                    Text(line)
                                        .font(.system(size: 11.5, weight: .medium))
                                        .foregroundStyle(.primary.opacity(0.86))
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .lineLimit(1)
                                }
                            }
                        }
                        .padding(.vertical, 1)
                    }
                    .frame(maxWidth: .infinity, maxHeight: 34)
                }

            case .synced(let lines):
                let activeIdx = store.activeLyricLineIndex
                let pair = MusicStore.syncedLyricPair(in: lines, activeIndex: activeIdx)

                VStack(spacing: 1.5) {
                    Text(pair.active)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .id("inline-active-\(activeIdx ?? -1)")
                        .transition(
                            .asymmetric(
                                insertion: .move(edge: .bottom).combined(with: .opacity),
                                removal: .move(edge: .top).combined(with: .opacity)
                            )
                        )

                    if let nextText = pair.next {
                        Text(nextText)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.secondary.opacity(0.62))
                            .lineLimit(1)
                            .id("inline-next-\(activeIdx ?? -1)")
                            .transition(
                                .asymmetric(
                                    insertion: .move(edge: .bottom).combined(with: .opacity),
                                    removal: .move(edge: .top).combined(with: .opacity)
                                )
                            )
                    }
                }
                .clipped()
                .animation(.spring(response: 0.42, dampingFraction: 0.86), value: activeIdx)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 34, maxHeight: 38, alignment: .center)
    }

    // MARK: - Empty State

    private var emptyStateView: some View {
        VStack(spacing: 8) {
            ZStack {
                Circle()
                    .fill(glowPalette.accent.opacity(0.12))
                    .frame(width: 42, height: 42)
                Image(systemName: "music.note")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(glowPalette.accent)
            }

            Text("Nothing Playing")
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(.primary)

            Text(
                store.adapterStatus == .unavailable
                    ? "Media controller is unavailable on this macOS version"
                    : "Play media from any app or browser to see it here."
            )
            .font(.system(size: 11.5))
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.primary.opacity(0.055))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.09), lineWidth: 0.75)
                )
        )
    }
}

struct MusicLiveSeekBarContainer: View {
    @ObservedObject var clock: MusicPlaybackClock
    let duration: TimeInterval
    let accentColor: Color
    var textColor: Color = .secondary
    var trackBackgroundColor: Color = Color.primary.opacity(0.14)
    let onSeek: (TimeInterval) -> Void

    var body: some View {
        MusicSeekBarView(
            elapsedTime: clock.elapsedTime,
            duration: duration,
            accentColor: accentColor,
            textColor: textColor,
            trackBackgroundColor: trackBackgroundColor,
            onSeek: onSeek
        )
    }
}

struct MusicSeekBarView: View {
    let elapsedTime: TimeInterval
    let duration: TimeInterval
    let accentColor: Color
    var textColor: Color = .secondary
    var trackBackgroundColor: Color = Color.primary.opacity(0.14)
    let onSeek: (TimeInterval) -> Void

    @State private var isDragging = false
    @State private var dragSeconds: TimeInterval = 0
    @State private var isHovered = false

    private var canSeek: Bool {
        duration.isFinite && duration > 0
    }

    private var displayedElapsed: TimeInterval {
        let raw = isDragging ? dragSeconds : elapsedTime
        if canSeek {
            return min(duration, max(0, raw))
        }
        return max(0, raw)
    }

    private var progress: CGFloat {
        guard canSeek else { return 0 }
        return CGFloat(min(1.0, max(0.0, displayedElapsed / duration)))
    }

    var body: some View {
        HStack(spacing: 8) {
            Text(NowPlayingTrack.formatTimestamp(displayedElapsed))
                .font(.system(size: 10.5, weight: .medium, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(textColor)
                .frame(width: 38, alignment: .leading)

            GeometryReader { geo in
                let width = max(1, geo.size.width)
                let trackHeight: CGFloat = (isHovered || isDragging) && canSeek ? 6.5 : 4.5
                let filledWidth = width * progress

                ZStack(alignment: .leading) {
                    Capsule(style: .continuous)
                        .fill(trackBackgroundColor)
                        .frame(height: trackHeight)

                    Capsule(style: .continuous)
                        .fill(accentColor)
                        .frame(width: max(0, filledWidth), height: trackHeight)

                    if (isHovered || isDragging) && canSeek {
                        Circle()
                            .fill(Color.white)
                            .frame(width: 11, height: 11)
                            .overlay(
                                Circle()
                                    .strokeBorder(accentColor, lineWidth: 1.5)
                            )
                            .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
                            .offset(x: max(0, min(width - 11, filledWidth - 5.5)))
                            .transition(.opacity.combined(with: .scale(scale: 0.75)))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            guard canSeek else { return }
                            let fraction = min(1.0, max(0.0, value.location.x / width))
                            if !isDragging {
                                isDragging = true
                            }
                            dragSeconds = duration * Double(fraction)
                        }
                        .onEnded { value in
                            guard canSeek else { return }
                            let fraction = min(1.0, max(0.0, value.location.x / width))
                            let target = duration * Double(fraction)
                            dragSeconds = target
                            isDragging = false
                            onSeek(target)
                        }
                )
            }
            .frame(height: 16)
            .onHover { hovering in
                guard hovering != isHovered else { return }
                withAnimation(.easeOut(duration: 0.14)) {
                    isHovered = hovering
                }
                if hovering && canSeek {
                    NSCursor.pointingHand.push()
                } else if !hovering && canSeek {
                    NSCursor.pop()
                }
            }
            .onDisappear {
                if isHovered {
                    isHovered = false
                    NSCursor.pop()
                }
            }
            .animation(.easeOut(duration: 0.14), value: isHovered || isDragging)

            Text(canSeek ? NowPlayingTrack.formatTimestamp(duration) : "--:--")
                .font(.system(size: 10.5, weight: .medium, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(textColor)
                .frame(width: 38, alignment: .trailing)
        }
    }
}

private struct MusicPrimaryTransportButtonStyle: ButtonStyle {
    let palette: NotchAccentPalette
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                Circle()
                    .fill(palette.buttonFill.opacity(configuration.isPressed ? 0.82 : (isHovered ? 0.92 : 1.0)))
                    .overlay(
                        Circle()
                            .strokeBorder(palette.buttonBorder, lineWidth: 0.75)
                    )
            )
            .shadow(color: palette.ambient.opacity(isHovered ? 0.45 : 0.25), radius: isHovered ? 10 : 6, y: 2)
            .scaleEffect(configuration.isPressed ? 0.92 : (isHovered ? 1.06 : 1.0))
            .animation(.easeOut(duration: 0.12), value: isHovered)
            .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
            .onHover { hovering in
                guard hovering != isHovered else { return }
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
