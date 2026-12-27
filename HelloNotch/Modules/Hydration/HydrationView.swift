import Foundation
import SwiftUI

private struct AnimatedHydrationCountdownText: View, Animatable {
    var seconds: Double

    var animatableData: Double {
        get { seconds }
        set { seconds = newValue }
    }

    var body: some View {
        let total = max(0, Int(ceil(seconds)))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 {
            Text(String(format: "%d:%02d:%02d", hours, minutes, secs))
        } else {
            Text(String(format: "%02d:%02d", minutes, secs))
        }
    }
}

private struct AnimatedCountText: View, Animatable {
    var value: Double
    var suffix: String = ""

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        Text("\(Int(value.rounded()))\(suffix)")
    }
}

private struct OceanWaveShape: Shape {
    /// Horizontal phase in radians.
    var phase: Double
    /// Normalized fill level from bottom (0 = empty, 1 = full).
    var level: CGFloat
    /// Wave crest amplitude in points.
    var amplitude: CGFloat
    /// Number of wave cycles across the width.
    var frequency: Double

    var animatableData: AnimatablePair<Double, CGFloat> {
        get { AnimatablePair(phase, level) }
        set {
            phase = newValue.first
            level = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let clampedLevel = max(0.0, min(1.0, level))
        let baseY = rect.height * (1.0 - clampedLevel)
        let width = max(1, rect.width)
        let steps = Int(max(40, width / 4))

        path.move(to: CGPoint(x: 0, y: rect.height))
        for i in 0...steps {
            let x = (CGFloat(i) / CGFloat(steps)) * width
            let normalizedX = Double(x / width)
            let y = baseY + sin(normalizedX * frequency * 2.0 * .pi + phase) * amplitude
            path.addLine(to: CGPoint(x: x, y: y))
        }
        path.addLine(to: CGPoint(x: width, y: rect.height))
        path.closeSubpath()
        return path
    }
}

private struct DeepOceanParallaxBackground: View, Animatable {
    var progress: Double
    let baseColor: Color

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    private var resolvedBaseNSColor: NSColor {
        let base = NSColor(baseColor).usingColorSpace(.sRGB) ?? NSColor.cyan
        let lum = 0.299 * base.redComponent + 0.587 * base.greenComponent + 0.114 * base.blueComponent
        // Lift ultra-dark presets (e.g. Dark glow) so wave layers stay visible on dark notch surfaces.
        if lum < 0.28 {
            return base.blended(withFraction: 0.36, of: .white) ?? NSColor(white: 0.42, alpha: 1.0)
        }
        // Deepen ultra-light presets (e.g. Light glow) so wave layers stay visible on light notch surfaces.
        if lum > 0.85 {
            return NSColor(red: 0.56, green: 0.58, blue: 0.62, alpha: 1.0)
        }
        return base
    }

    private func shadedColor(mixBlack: CGFloat) -> Color {
        let base = resolvedBaseNSColor
        let mixed = base.blended(withFraction: mixBlack, of: .black) ?? base
        return Color(nsColor: mixed)
    }

    private func tintedColor(mixWhite: CGFloat) -> Color {
        let base = resolvedBaseNSColor
        let mixed = base.blended(withFraction: mixWhite, of: .white) ?? base
        return Color(nsColor: mixed)
    }

    var body: some View {
        let clamped = max(0.0, min(1.0, progress))
        let animatedLevel = CGFloat(0.12 + clamped * 0.78)
        let backWaveColor = shadedColor(mixBlack: 0.72)
        let midWaveColor = shadedColor(mixBlack: 0.44)
        let frontWaveColor = tintedColor(mixWhite: 0.22)
        let midGradientColor = shadedColor(mixBlack: 0.24)
        let deepGradientColor = shadedColor(mixBlack: 0.70)

        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            let phaseBack = (t / 30.0) * 2.0 * .pi
            let phaseMid = -(t / 24.0) * 2.0 * .pi + 1.4
            let phaseFront = (t / 18.0) * 2.0 * .pi + 2.8

            Canvas(rendersAsynchronously: false) { context, size in
                let rect = CGRect(origin: .zero, size: size)

                // Layer 1 (Back - 30s slow wave)
                let backPath = OceanWaveShape(
                    phase: phaseBack,
                    level: min(0.95, animatedLevel + 0.06),
                    amplitude: 11,
                    frequency: 1.35
                ).path(in: rect)
                context.fill(backPath, with: .color(backWaveColor.opacity(0.92)))

                // Layer 2 (Middle - 24s slow reverse wave)
                let midPath = OceanWaveShape(
                    phase: phaseMid,
                    level: min(0.93, animatedLevel + 0.03),
                    amplitude: 9,
                    frequency: 1.65
                ).path(in: rect)
                context.fill(midPath, with: .color(midWaveColor.opacity(0.92)))

                // Layer 3 (Front - 18s slow wave blended into deep dark gradient at bottom)
                let frontPath = OceanWaveShape(
                    phase: phaseFront,
                    level: animatedLevel,
                    amplitude: 7.5,
                    frequency: 1.9
                ).path(in: rect)
                context.fill(
                    frontPath,
                    with: .linearGradient(
                        Gradient(stops: [
                            .init(color: frontWaveColor, location: 0.0),
                            .init(color: midGradientColor, location: 0.58),
                            .init(color: deepGradientColor, location: 1.0)
                        ]),
                        startPoint: .zero,
                        endPoint: CGPoint(x: 0, y: size.height)
                    )
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .allowsHitTesting(false)
    }
}

struct HydrationView: View {
    @ObservedObject var store: HydrationStore
    @ObservedObject var settings: AppSettings

    @State private var showIntervalPicker = false
    @State private var revealProgress: CGFloat = 0
    @State private var animatedProgress: Double = 0
    private let intervalOptions = [15, 30, 45, 60, 90, 120]

    private var hydrationPalette: NotchAccentPalette {
        settings.hydrationGlowColor.palette(darkSurface: settings.skinMode != .light)
    }

    private var oceanCyan: Color {
        hydrationPalette.buttonFill
    }

    private var accentGlowColor: Color {
        hydrationPalette.ambient
    }

    private var buttonAccentForeground: Color {
        hydrationPalette.buttonForeground
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1.0)) { context in
            let countdown = store.formattedCountdown(at: context.date)
            let isDue = store.isDue(at: context.date)

            if isDue {
                let goal = max(1, settings.hydrationDailyGoal)
                let pct = Int((min(1.0, Double(store.glassesCount) / Double(goal)) * 100.0).rounded())
                NotchCompletionView(
                    icon: "drop",
                    tint: accentGlowColor,
                    title: "Stay Hydrated",
                    subtitlePrefix: "Daily intake: ",
                    subtitleHighlight: "\(store.glassesCount)/\(goal)",
                    subtitleSuffix: " glasses (\(pct)%).",
                    primaryTitle: "+Drink",
                    primaryAction: {
                        store.addGlass()
                    },
                    dismissAction: {
                        store.dismissReminder()
                    }
                )
            } else {
                let remaining = max(0, store.nextReminderDate.timeIntervalSince(context.date))
                ZStack {
                    DeepOceanParallaxBackground(
                        progress: animatedProgress,
                        baseColor: accentGlowColor
                    )

                    VStack(spacing: 8) {
                        heroCard(countdown: countdown, remainingSeconds: remaining, isDue: false)
                        dailyGoalBar
                    }
                    .padding(.horizontal, 10)
                    .padding(.bottom, 10)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
        .onAppear {
            revealProgress = 0
            animatedProgress = 0
            withAnimation(.easeOut(duration: 0.7)) {
                revealProgress = 1
                animatedProgress = store.progress
            }
        }
        .onChange(of: store.progress) { _, newValue in
            withAnimation(.spring(response: 0.55, dampingFraction: 0.86)) {
                animatedProgress = newValue
            }
        }
        .onDisappear {
            revealProgress = 0
            animatedProgress = 0
        }
    }

    private func heroCard(countdown: String, remainingSeconds: Double, isDue: Bool) -> some View {
        let useDarkInk = settings.skinMode == .light && animatedProgress < 0.55
        let heroTextColor: Color = useDarkInk ? .black : .white
        let heroMutedColor: Color = useDarkInk ? .black.opacity(0.62) : .white.opacity(0.88)
        let heroShadowColor: Color = useDarkInk ? .clear : .black.opacity(0.30)

        return VStack(spacing: 5) {
            Text(store.isGoalReached ? "DAILY GOAL REACHED" : (isDue ? "TIME TO DRINK" : "NEXT REMINDER"))
                .font(.system(size: 10, weight: .bold))
                .tracking(1.3)
                .foregroundStyle(heroTextColor.opacity(useDarkInk ? 0.72 : 0.95))
                .shadow(color: heroShadowColor, radius: 3, y: 1)

            if store.isGoalReached || isDue {
                Text(countdown)
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(heroTextColor)
                    .shadow(color: heroShadowColor, radius: 6, y: 2)
                    .padding(.vertical, -2)
            } else {
                AnimatedHydrationCountdownText(seconds: remainingSeconds * Double(revealProgress))
                    .font(.system(size: 42, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(heroTextColor)
                    .shadow(color: heroShadowColor, radius: 6, y: 2)
                    .padding(.vertical, -2)
            }

            if store.isGoalReached {
                Text("Nice work! Reminders are paused until tomorrow.")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(heroMutedColor)
                    .padding(.top, 2)
            } else if showIntervalPicker {
                HStack(spacing: 4) {
                    ForEach(intervalOptions, id: \.self) { mins in
                        let isSelected = settings.hydrationIntervalMinutes == mins
                        Button {
                            settings.hydrationIntervalMinutes = mins
                            withAnimation(.easeOut(duration: 0.14)) {
                                showIntervalPicker = false
                            }
                        } label: {
                            Text("\(mins)m")
                                .font(.system(size: 10.5, weight: isSelected ? .bold : .medium))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                        }
                        .buttonStyle(HoverCapsuleButtonStyle(
                            normalBackground: isSelected ? oceanCyan.opacity(0.95) : Color.black.opacity(0.34),
                            hoverBackground: isSelected ? oceanCyan : Color.black.opacity(0.5),
                            normalForeground: isSelected ? buttonAccentForeground : .white.opacity(0.9),
                            hoverForeground: isSelected ? buttonAccentForeground : .white
                        ))
                        .help("Remind every \(mins) minutes")
                    }

                    Button {
                        withAnimation(.easeOut(duration: 0.14)) {
                            showIntervalPicker = false
                        }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.white.opacity(0.85))
                            .frame(width: 20, height: 20)
                    }
                    .buttonStyle(HoverCircleIconButtonStyle(
                        normalBackground: Color.black.opacity(0.34),
                        hoverBackground: Color.black.opacity(0.5)
                    ))
                    .help("Close interval selector")
                }
            } else {
                HStack(spacing: 8) {
                    Text("\(String(format: "%02d:00", settings.hydrationStartHour))–\(String(format: "%02d:00", settings.hydrationEndHour))")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(heroMutedColor)

                    Circle()
                        .fill(heroTextColor.opacity(0.45))
                        .frame(width: 3, height: 3)

                    Button {
                        withAnimation(.easeOut(duration: 0.14)) {
                            showIntervalPicker = true
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text("Every \(settings.hydrationIntervalMinutes)m")
                                .font(.system(size: 11, weight: .semibold))
                            Image(systemName: "chevron.down")
                                .font(.system(size: 8.5, weight: .bold))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 3)
                        .overlay(Capsule().strokeBorder(heroTextColor.opacity(0.20), lineWidth: 0.75))
                    }
                    .buttonStyle(HoverCapsuleButtonStyle(
                        normalBackground: useDarkInk ? Color.black.opacity(0.08) : Color.black.opacity(0.36),
                        hoverBackground: useDarkInk ? Color.black.opacity(0.14) : Color.black.opacity(0.52),
                        normalForeground: heroTextColor.opacity(0.92),
                        hoverForeground: heroTextColor
                    ))
                    .help("Change reminder interval")
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var dailyGoalBar: some View {
        let goal = max(1, settings.hydrationDailyGoal)
        let segmentCount = min(goal, 16)
        let filledSegments = goal <= 16
            ? min(segmentCount, store.glassesCount)
            : Int((store.progress * Double(segmentCount)).rounded())
        let percentValue = store.progress * 100.0

        return HStack(spacing: 12) {
            VStack(spacing: 7) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Daily Goal")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.84))

                    Spacer()

                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        HStack(spacing: 1) {
                            AnimatedCountText(value: Double(store.glassesCount) * Double(revealProgress))
                                .font(.system(size: 12.5, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                            Text("/\(goal)")
                                .font(.system(size: 12, weight: .medium, design: .rounded))
                                .foregroundStyle(.white.opacity(0.55))
                        }

                        AnimatedCountText(value: percentValue * Double(revealProgress), suffix: "%")
                            .font(.system(size: 11.5, weight: .bold, design: .rounded))
                            .foregroundStyle(oceanCyan)
                    }
                    .monospacedDigit()
                }

                // Segmented progress capsules
                HStack(spacing: 4) {
                    ForEach(0..<segmentCount, id: \.self) { index in
                        let isFilled = index < filledSegments
                        Capsule()
                            .fill(isFilled ? oceanCyan : Color.white.opacity(0.18))
                            .frame(height: 6)
                            .shadow(color: isFilled ? oceanCyan.opacity(0.45) : .clear, radius: 4, y: 0)
                            .animation(.easeOut(duration: 0.25), value: filledSegments)
                    }
                }
            }
            .frame(maxWidth: .infinity)

            HStack(spacing: 6) {
                Button {
                    withAnimation(.spring(response: 0.55, dampingFraction: 0.86)) {
                        store.addGlass()
                    }
                } label: {
                    Text("+1")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .frame(width: 42, height: 32)
                }
                .buttonStyle(HydrationActionButtonStyle(
                    normalBackground: oceanCyan,
                    hoverBackground: oceanCyan.opacity(0.86),
                    normalForeground: buttonAccentForeground,
                    hoverForeground: buttonAccentForeground,
                    strokeColor: hydrationPalette.buttonBorder
                ))
                .shadow(color: oceanCyan.opacity(0.50), radius: 9, y: 0)
                .help("Log one glass of water")

                Button {
                    withAnimation(.spring(response: 0.55, dampingFraction: 0.86)) {
                        store.removeGlass()
                    }
                } label: {
                    Image(systemName: "minus")
                        .font(.system(size: 11.5, weight: .bold))
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(HydrationActionButtonStyle(
                    normalBackground: Color.white.opacity(0.12),
                    hoverBackground: Color.white.opacity(0.22),
                    normalForeground: .white.opacity(store.glassesCount == 0 ? 0.35 : 0.92),
                    hoverForeground: .white,
                    strokeColor: Color.white.opacity(0.14)
                ))
                .disabled(store.glassesCount == 0)
                .help("Remove one glass from today's count")

                Button {
                    withAnimation(.spring(response: 0.55, dampingFraction: 0.86)) {
                        store.resetToday()
                    }
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 11.5, weight: .semibold))
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(HydrationActionButtonStyle(
                    normalBackground: Color.white.opacity(0.12),
                    hoverBackground: Color.red.opacity(0.55),
                    normalForeground: .white.opacity(0.88),
                    hoverForeground: .white,
                    strokeColor: Color.white.opacity(0.14)
                ))
                .help("Reset today's water count to 0")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.black.opacity(0.36))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.white.opacity(0.16), lineWidth: 0.75)
        )
        .environment(\.colorScheme, .dark)
    }
}

private struct HydrationActionButtonStyle: ButtonStyle {
    let normalBackground: Color
    let hoverBackground: Color
    let normalForeground: Color
    let hoverForeground: Color
    let strokeColor: Color

    @State private var isHovered = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(isHovered && isEnabled ? hoverForeground : normalForeground)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(isHovered && isEnabled ? hoverBackground : normalBackground)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(strokeColor, lineWidth: strokeColor == .clear ? 0 : 0.75)
            )
            .scaleEffect(configuration.isPressed && isEnabled ? 0.94 : 1.0)
            .animation(.easeOut(duration: 0.12), value: isHovered)
            .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
            .onHover { hovering in
                guard isEnabled else {
                    if isHovered {
                        isHovered = false
                        NSCursor.pop()
                    }
                    return
                }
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
