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

    var body: some View {
        let isTiny = size < 32

        VinylSpinningLayerView(
            artwork: artwork,
            isPlaying: isPlaying,
            size: size,
            accentColor: accentColor,
            ambientColor: ambientColor,
            isDarkSurface: isDarkSurface,
            isTiny: isTiny,
            rotationDuration: rotationDuration
        )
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
}

/// GPU CoreAnimation-backed pure CALayer spinning disc with exact QA1673 pause/resume semantics.
/// Using a standalone sublayer avoids AppKit resetting anchorPoint/position on NSView backing layers.
private struct VinylSpinningLayerView: NSViewRepresentable {
    let artwork: NSImage?
    let isPlaying: Bool
    let size: CGFloat
    let accentColor: Color
    let ambientColor: Color
    let isDarkSurface: Bool
    let isTiny: Bool
    let rotationDuration: Double

    func makeNSView(context: Context) -> VinylSpinningContainerView {
        let view = VinylSpinningContainerView(rotationDuration: rotationDuration)
        view.update(
            artwork: artwork,
            size: size,
            accentColor: NSColor(accentColor),
            ambientColor: NSColor(ambientColor),
            isDarkSurface: isDarkSurface,
            isTiny: isTiny
        )
        view.setPlaying(isPlaying)
        return view
    }

    func updateNSView(_ nsView: VinylSpinningContainerView, context: Context) {
        nsView.update(
            artwork: artwork,
            size: size,
            accentColor: NSColor(accentColor),
            ambientColor: NSColor(ambientColor),
            isDarkSurface: isDarkSurface,
            isTiny: isTiny
        )
        nsView.setPlaying(isPlaying)
    }
}

private final class VinylSpinningContainerView: NSView {
    private static var spinAnimationKey: String { "helloNotch.vinylSpin" }

    private let rotationDuration: Double
    private let spinLayer = CALayer()
    private let gradientLayer = CAGradientLayer()
    private let artworkLayer = CALayer()
    private let noteLayer = CALayer()
    private let outerGrooveLayer = CALayer()
    private let innerGrooveLayer = CALayer()
    private let collarLayer = CALayer()
    private let holeLayer = CALayer()

    private var currentSize: CGFloat = 0
    private var currentIsTiny = false
    private var currentIsDarkSurface = true
    private var currentArtworkID: ObjectIdentifier?
    private var hasArtwork = false
    private var isSpinning = false
    private var hasInstalledAnimation = false

    init(rotationDuration: Double) {
        self.rotationDuration = rotationDuration
        super.init(frame: .zero)

        wantsLayer = true
        layer?.masksToBounds = false

        spinLayer.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        spinLayer.masksToBounds = true

        gradientLayer.startPoint = CGPoint(x: 0, y: 1)
        gradientLayer.endPoint = CGPoint(x: 1, y: 0)

        artworkLayer.contentsGravity = .resizeAspectFill
        artworkLayer.masksToBounds = true

        noteLayer.contentsGravity = .resizeAspect

        spinLayer.addSublayer(gradientLayer)
        spinLayer.addSublayer(artworkLayer)
        spinLayer.addSublayer(noteLayer)
        spinLayer.addSublayer(outerGrooveLayer)
        spinLayer.addSublayer(innerGrooveLayer)
        spinLayer.addSublayer(collarLayer)
        spinLayer.addSublayer(holeLayer)

        layer?.addSublayer(spinLayer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        updateContentsScale()
    }

    private func updateContentsScale() {
        let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        spinLayer.contentsScale = scale
        artworkLayer.contentsScale = scale
        noteLayer.contentsScale = scale
        outerGrooveLayer.contentsScale = scale
        innerGrooveLayer.contentsScale = scale
        collarLayer.contentsScale = scale
        holeLayer.contentsScale = scale
        CATransaction.commit()
    }

    override func layout() {
        super.layout()
        let side = min(bounds.width, bounds.height)
        guard side > 0 else { return }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        spinLayer.bounds = CGRect(x: 0, y: 0, width: side, height: side)
        spinLayer.position = CGPoint(x: bounds.midX, y: bounds.midY)
        spinLayer.cornerRadius = side / 2.0

        let fullRect = CGRect(x: 0, y: 0, width: side, height: side)
        gradientLayer.frame = fullRect
        artworkLayer.frame = fullRect

        let noteSide = side * 0.36
        noteLayer.frame = CGRect(
            x: (side - noteSide) / 2.0,
            y: (side - noteSide) / 2.0,
            width: noteSide,
            height: noteSide
        )

        let outerInset = side * 0.08
        outerGrooveLayer.frame = fullRect.insetBy(dx: outerInset, dy: outerInset)
        outerGrooveLayer.cornerRadius = outerGrooveLayer.bounds.width / 2.0

        let innerInset = side * 0.16
        innerGrooveLayer.frame = fullRect.insetBy(dx: innerInset, dy: innerInset)
        innerGrooveLayer.cornerRadius = innerGrooveLayer.bounds.width / 2.0

        let centerRingSize = currentIsTiny ? max(5.6, side * 0.31) : max(18, side * 0.25)
        collarLayer.frame = CGRect(
            x: (side - centerRingSize) / 2.0,
            y: (side - centerRingSize) / 2.0,
            width: centerRingSize,
            height: centerRingSize
        )
        collarLayer.cornerRadius = centerRingSize / 2.0

        let holeSize = currentIsTiny ? max(3.2, side * 0.18) : max(10, side * 0.16)
        holeLayer.frame = CGRect(
            x: (side - holeSize) / 2.0,
            y: (side - holeSize) / 2.0,
            width: holeSize,
            height: holeSize
        )
        holeLayer.cornerRadius = holeSize / 2.0
        CATransaction.commit()
    }

    func update(
        artwork: NSImage?,
        size: CGFloat,
        accentColor: NSColor,
        ambientColor: NSColor,
        isDarkSurface: Bool,
        isTiny: Bool
    ) {
        let sizeChanged = abs(currentSize - size) > 0.25 || currentIsTiny != isTiny
        currentSize = size
        currentIsTiny = isTiny
        currentIsDarkSurface = isDarkSurface

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        let newArtworkID = artwork.map(ObjectIdentifier.init)
        if newArtworkID != currentArtworkID {
            currentArtworkID = newArtworkID
            if let artwork {
                artworkLayer.contents = artwork
                artworkLayer.isHidden = false
                gradientLayer.isHidden = true
                noteLayer.isHidden = true
                hasArtwork = true
            } else {
                artworkLayer.contents = nil
                artworkLayer.isHidden = true
                gradientLayer.isHidden = false
                noteLayer.isHidden = false
                hasArtwork = false
            }
        }

        if !hasArtwork {
            gradientLayer.colors = [
                ambientColor.withAlphaComponent(0.45).cgColor,
                ambientColor.withAlphaComponent(0.18).cgColor
            ]
            let config = NSImage.SymbolConfiguration(pointSize: size * 0.28, weight: .semibold)
                .applying(.init(paletteColors: [accentColor]))
            noteLayer.contents = NSImage(systemSymbolName: "music.note", accessibilityDescription: nil)?
                .withSymbolConfiguration(config)
        }

        outerGrooveLayer.isHidden = isTiny
        innerGrooveLayer.isHidden = isTiny
        outerGrooveLayer.borderColor = NSColor.black.withAlphaComponent(0.14).cgColor
        outerGrooveLayer.borderWidth = size >= 180 ? 1.2 : 0.6
        innerGrooveLayer.borderColor = NSColor.white.withAlphaComponent(0.08).cgColor
        innerGrooveLayer.borderWidth = size >= 180 ? 0.8 : 0.4

        collarLayer.backgroundColor = (isDarkSurface
            ? NSColor.white.withAlphaComponent(0.16)
            : NSColor.black.withAlphaComponent(0.12)).cgColor
        collarLayer.borderColor = NSColor.white.withAlphaComponent(0.28).cgColor
        collarLayer.borderWidth = size >= 180 ? 1.0 : (isTiny ? 0.4 : 0.6)

        holeLayer.backgroundColor = (isDarkSurface
            ? NSColor(white: 0.09, alpha: 1.0)
            : NSColor(white: 0.95, alpha: 1.0)).cgColor
        holeLayer.borderColor = NSColor.black.withAlphaComponent(0.35).cgColor
        holeLayer.borderWidth = size >= 180 ? 1.2 : (isTiny ? 0.4 : 0.6)

        CATransaction.commit()

        if sizeChanged {
            needsLayout = true
            layoutSubtreeIfNeeded()
        }
        updateContentsScale()
    }

    func setPlaying(_ shouldPlay: Bool) {
        if shouldPlay {
            if !hasInstalledAnimation || spinLayer.animation(forKey: Self.spinAnimationKey) == nil {
                installSpinAnimation(on: spinLayer)
            }
            if !isSpinning {
                let pausedTime = spinLayer.timeOffset
                spinLayer.speed = 1.0
                spinLayer.timeOffset = 0.0
                spinLayer.beginTime = 0.0
                let timeSincePause = spinLayer.convertTime(CACurrentMediaTime(), from: nil) - pausedTime
                spinLayer.beginTime = timeSincePause
                isSpinning = true
            }
        } else {
            if hasInstalledAnimation && isSpinning {
                let pausedTime = spinLayer.convertTime(CACurrentMediaTime(), from: nil)
                spinLayer.speed = 0.0
                spinLayer.timeOffset = pausedTime
                isSpinning = false
            } else if !hasInstalledAnimation {
                spinLayer.speed = 0.0
                isSpinning = false
            }
        }
    }

    private func installSpinAnimation(on spinLayer: CALayer) {
        let animation = CABasicAnimation(keyPath: "transform.rotation.z")
        // Negative Z rotation spins clockwise in macOS AppKit's non-flipped layer coordinates.
        animation.fromValue = 0.0
        animation.toValue = -Double.pi * 2.0
        animation.duration = rotationDuration
        animation.repeatCount = .infinity
        animation.isCumulative = true
        animation.isRemovedOnCompletion = false
        spinLayer.add(animation, forKey: Self.spinAnimationKey)
        hasInstalledAnimation = true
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
