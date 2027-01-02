import Foundation
import SwiftUI

private enum SplashPhysics {
    /// Matches kSplashLifetime in HydrationLiquidShader.metal.
    static let totalDuration: TimeInterval = 2.25
    /// Fixed 4 slots matching splash0...splash3 in the Metal shader.
    static let maxConcurrentSplashes = 4
    /// Fixed 2 slots matching drain0...drain1 in the Metal shader.
    static let maxConcurrentDrains = 2
    /// Initial smooth water-fill duration when HydrationView first appears.
    static let startupRevealDuration: TimeInterval = 0.72

    /// Underdamped spring step response (0 before dt <= 0, subtle overshoot, settles at 1.0).
    static func dampedStepResponse(dt: Double, zeta: Double, omega: Double) -> Double {
        guard dt > 0 else { return 0 }
        if dt >= 1.95 { return 1.0 }
        let root = sqrt(max(0.001, 1.0 - zeta * zeta))
        let wd = omega * root
        let decay = exp(-zeta * omega * dt)
        return 1.0 - decay * (cos(wd * dt) + (zeta / root) * sin(wd * dt))
    }

     /// Continuous C2-smooth drain curve for Reset: vortex spins up first, then water glides down without pausing.
    static func smoothResetDrainCurve(q: Double) -> Double {
        let clampedQ = max(0.0, min(1.0, q))
        if clampedQ <= 0.0 { return 0.0 }
        if clampedQ >= 1.0 { return 1.0 }
        let u = pow(clampedQ, 1.22)
        return u * u * u * (u * (u * 6.0 - 15.0) + 10.0)
    }


    static func frameProgress(
        at relativeNow: TimeInterval,
        baseProgress: Double,
        startupRevealStart: TimeInterval?,
        splashEvents: [SplashEvent],
        drainEvents: [DrainEvent]
    ) -> Double {
        let revealFactor: Double
        if let start = startupRevealStart {
            let u = max(0.0, min(1.0, (relativeNow - start) / startupRevealDuration))
            revealFactor = 1.0 - pow(1.0 - u, 3.0)
        } else {
            revealFactor = 1.0
        }

        var level = baseProgress * revealFactor

        // Add volume strictly after each waterdrop impacts the surface (dt >= 0).
        for event in splashEvents where event.progressDelta > 0 {
            let dt = relativeNow - event.relativeStartTime - Double(event.fallDuration)
            guard dt > 0 else { continue }
            level += event.progressDelta * dampedStepResponse(dt: dt, zeta: 0.58, omega: 9.0)
        }

        // Drain volume smoothly ('-' compact or 'Reset' continuous whirlpool).
        for event in drainEvents where event.progressDelta > 0 {
            let elapsed = relativeNow - event.relativeStartTime
            guard elapsed > 0 else { continue }
            if event.steps >= 2 {
                let q = elapsed / max(Double(event.duration), 0.01)
                level -= event.progressDelta * smoothResetDrainCurve(q: q)
            } else {
                level -= event.progressDelta * dampedStepResponse(dt: elapsed, zeta: 0.76, omega: 5.2)
            }
        }


        return max(0.0, min(1.0, level))
    }
}

private struct SplashEvent: Identifiable, Equatable {
    let id = UUID()
    let relativeStartTime: TimeInterval
    let impactXFraction: Float
    let fallDuration: Float
    let seed: Float
    var progressDelta: Double
}

private struct DrainEvent: Identifiable, Equatable {
    let id = UUID()
    let relativeStartTime: TimeInterval
    let drainXFraction: Float
    let duration: Float
    let strength: Float
    /// 0 for compact '-' drain; 2...4 for staged central 'Reset' whirlpool drain.
    let steps: Float
    var progressDelta: Double
}

private struct MetalLiquidBackground: View {
    let baseProgress: Double
    let startupRevealStart: TimeInterval?
    let baseColor: Color
    let isDarkSurface: Bool
    let shaderEpoch: TimeInterval
    let splashEvents: [SplashEvent]
    let drainEvents: [DrainEvent]
    let isHighFPSActive: Bool

    private var resolvedBaseColor: Color {
        let base = NSColor(baseColor).usingColorSpace(.sRGB) ?? NSColor.cyan
        let lum = 0.299 * base.redComponent + 0.587 * base.greenComponent + 0.114 * base.blueComponent
        if lum < 0.28 {
            return Color(nsColor: base.blended(withFraction: 0.36, of: .white) ?? NSColor(white: 0.42, alpha: 1.0))
        }
        if lum > 0.85 {
            return Color(nsColor: NSColor(red: 0.54, green: 0.58, blue: 0.62, alpha: 1.0))
        }
        return Color(nsColor: base.withAlphaComponent(1.0))
    }

    private func packedSplashSlot(_ index: Int, relativeNow: TimeInterval) -> (Float, Float, Float, Float) {
        guard index < splashEvents.count else {
            return (0, 0, 0, 0)
        }
        let event = splashEvents[index]
        let dtSinceImpact = Float(relativeNow - event.relativeStartTime - Double(event.fallDuration))
        guard dtSinceImpact >= -event.fallDuration - 0.05 && dtSinceImpact < Float(SplashPhysics.totalDuration) else {
            return (0, 0, 0, 0)
        }
        return (event.impactXFraction, dtSinceImpact, event.fallDuration, event.seed)
    }

    private func packedDrainSlot(_ index: Int, relativeNow: TimeInterval) -> (Float, Float, Float, Float, Float) {
        guard index < drainEvents.count else {
            return (0, 0, 0, 0, 0)
        }
        let event = drainEvents[index]
        let elapsed = Float(relativeNow - event.relativeStartTime)
        guard elapsed >= 0 && elapsed < event.duration else {
            return (0, 0, 0, 0, 0)
        }
        return (event.drainXFraction, elapsed, event.duration, event.strength, event.steps)
    }

    var body: some View {
        let shaderBaseColor = resolvedBaseColor

        GeometryReader { geo in
            let viewSize = geo.size

            TimelineView(.animation(minimumInterval: isHighFPSActive ? (1.0 / 60.0) : (1.0 / 24.0))) { timeline in
                let relativeNow = max(0.0, timeline.date.timeIntervalSinceReferenceDate - shaderEpoch)
                let frameLevel = Float(
                    SplashPhysics.frameProgress(
                        at: relativeNow,
                        baseProgress: baseProgress,
                        startupRevealStart: startupRevealStart,
                        splashEvents: splashEvents,
                        drainEvents: drainEvents
                    )
                )

                let s0 = packedSplashSlot(0, relativeNow: relativeNow)
                let s1 = packedSplashSlot(1, relativeNow: relativeNow)
                let s2 = packedSplashSlot(2, relativeNow: relativeNow)
                let s3 = packedSplashSlot(3, relativeNow: relativeNow)
                let d0 = packedDrainSlot(0, relativeNow: relativeNow)
                let d1 = packedDrainSlot(1, relativeNow: relativeNow)

                let shader = ShaderLibrary.hydrationLiquid(
                    .float2(Float(max(1.0, viewSize.width)), Float(max(1.0, viewSize.height))),
                    .float(Float(relativeNow)),
                    .float(frameLevel),
                    .color(shaderBaseColor),
                    .float(isDarkSurface ? 1.0 : 0.0),
                    .float4(s0.0, s0.1, s0.2, s0.3),
                    .float4(s1.0, s1.1, s1.2, s1.3),
                    .float4(s2.0, s2.1, s2.2, s2.3),
                    .float4(s3.0, s3.1, s3.2, s3.3),
                    .float4(d0.0, d0.1, d0.2, d0.3),
                    .float4(d1.0, d1.1, d1.2, d1.3),
                    .float2(d0.4, d1.4)
                )

                Rectangle()
                    .fill(Color.white)
                    .colorEffect(shader)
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
    @State private var baseProgress: Double = 0
    @State private var inkProgress: Double = 0
    @State private var startupRevealStart: TimeInterval?
    @State private var shaderEpoch: TimeInterval = Date.timeIntervalSinceReferenceDate
    @State private var splashEvents: [SplashEvent] = []
    @State private var drainEvents: [DrainEvent] = []
    @State private var isHighFPSActive = false
    @State private var splashCounter = 0
    @State private var effectCleanupTask: Task<Void, Never>?
    @State private var inkSyncTask: Task<Void, Never>?

    private let intervalOptions = [15, 30, 45, 60, 90]

    private var hydrationPalette: NotchAccentPalette {
        settings.hydrationGlowColor.palette(darkSurface: settings.isDarkSurface)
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

    private var currentRelativeNow: TimeInterval {
        max(0.0, Date.timeIntervalSinceReferenceDate - shaderEpoch)
    }

    private var trackedTargetProgress: Double {
        let addSum = splashEvents.reduce(0.0) { $0 + $1.progressDelta }
        let drainSum = drainEvents.reduce(0.0) { $0 + $1.progressDelta }
        return max(0.0, min(1.0, baseProgress + addSum - drainSum))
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
                        handleAddGlass()
                    },
                    dismissAction: {
                        store.dismissReminder()
                    }
                )
            } else {
                ZStack {
                    MetalLiquidBackground(
                        baseProgress: baseProgress,
                        startupRevealStart: startupRevealStart,
                        baseColor: accentGlowColor,
                        isDarkSurface: settings.isDarkSurface,
                        shaderEpoch: shaderEpoch,
                        splashEvents: splashEvents,
                        drainEvents: drainEvents,
                        isHighFPSActive: isHighFPSActive
                    )

                    VStack(spacing: 8) {
                        heroCard(countdown: countdown, isDue: false)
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
            let epoch = Date.timeIntervalSinceReferenceDate
            shaderEpoch = epoch
            baseProgress = store.progress
            inkProgress = store.progress
            if store.isDue(at: Date()) {
                startupRevealStart = nil
                isHighFPSActive = false
            } else {
                startupRevealStart = 0
                isHighFPSActive = true
                scheduleEffectCleanup()
            }
        }
        .onChange(of: store.progress) { _, newValue in
            guard abs(newValue - trackedTargetProgress) > 0.0005 else { return }
            let relNow = currentRelativeNow
            pruneExpiredEvents(at: relNow)
            let residual = newValue - trackedTargetProgress
            baseProgress = max(0.0, min(1.0, baseProgress + residual))
            withAnimation(.easeInOut(duration: 0.25)) {
                inkProgress = newValue
            }
        }
        .onDisappear {
            effectCleanupTask?.cancel()
            effectCleanupTask = nil
            inkSyncTask?.cancel()
            inkSyncTask = nil
            splashEvents.removeAll()
            drainEvents.removeAll()
            startupRevealStart = nil
            isHighFPSActive = false
            baseProgress = store.progress
            inkProgress = store.progress
        }
    }

    // MARK: - Physically Synchronized Water Actions

    private func handleAddGlass() {
        let relNow = currentRelativeNow
        pruneExpiredEvents(at: relNow)

        let visualBefore = SplashPhysics.frameProgress(
            at: relNow,
            baseProgress: baseProgress,
            startupRevealStart: startupRevealStart,
            splashEvents: splashEvents,
            drainEvents: drainEvents
        )
        let prevStoreProgress = store.progress
        store.addGlass()
        let addedDelta = max(0.0, store.progress - prevStoreProgress)

        splashCounter += 1
        let lane: Float
        switch splashCounter % 3 {
        case 1:  lane = 0.50
        case 2:  lane = 0.72
        default: lane = 0.28
        }
        let jitter = Float.random(in: -0.035...0.035)
        let xFraction = min(0.82, max(0.18, lane + jitter))

        let levelAtTap = Float(max(0.0, min(1.0, 0.14 + visualBefore * 0.72)))
        let fallDuration = max(0.28, min(0.44, 0.24 + (1.0 - levelAtTap) * 0.22))

        let event = SplashEvent(
            relativeStartTime: relNow,
            impactXFraction: xFraction,
            fallDuration: fallDuration,
            seed: Float.random(in: 1.0...999.0),
            progressDelta: addedDelta
        )

        if splashEvents.count >= SplashPhysics.maxConcurrentSplashes {
            let evicted = splashEvents.removeFirst()
            baseProgress = max(0.0, min(1.0, baseProgress + evicted.progressDelta))
        }
        splashEvents.append(event)

        isHighFPSActive = true
        scheduleEffectCleanup()

        let targetAfterLand = trackedTargetProgress
        inkSyncTask?.cancel()
        inkSyncTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(Double(fallDuration) + 0.08))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.28)) {
                inkProgress = targetAfterLand
            }
        }
    }

    private func handleRemoveGlass() {
        let relNow = currentRelativeNow
        pruneExpiredEvents(at: relNow)

        let prevStoreProgress = store.progress
        store.removeGlass()
        let removedDelta = max(0.0, prevStoreProgress - store.progress)
        guard removedDelta > 0.0001 || prevStoreProgress > 0.0001 else { return }

        // If a drop is still mid-air (dt < 0), absorb its future rise first.
        var remainingDrain = removedDelta
        for i in splashEvents.indices.reversed() where remainingDrain > 0 {
            let dt = relNow - splashEvents[i].relativeStartTime - Double(splashEvents[i].fallDuration)
            if dt < 0 && splashEvents[i].progressDelta > 0 {
                let absorbed = min(remainingDrain, splashEvents[i].progressDelta)
                splashEvents[i].progressDelta -= absorbed
                remainingDrain -= absorbed
            }
        }

        // Randomly pick left or right side (like water drops), keeping center countdown clean.
        let useRightLane = Bool.random()
        let baseLane: Float = useRightLane ? 0.73 : 0.27
        let xFraction = min(0.82, max(0.18, baseLane + Float.random(in: -0.055...0.055)))
        let strength: Float = remainingDrain > 0 ? 0.88 : 0.52

        let event = DrainEvent(
            relativeStartTime: relNow,
            drainXFraction: xFraction,
            duration: 1.35,
            strength: strength,
            steps: 0,
            progressDelta: remainingDrain
        )

        if drainEvents.count >= SplashPhysics.maxConcurrentDrains {
            let evicted = drainEvents.removeFirst()
            baseProgress = max(0.0, min(1.0, baseProgress - evicted.progressDelta))
        }
        drainEvents.append(event)

        isHighFPSActive = true
        scheduleEffectCleanup()

        inkSyncTask?.cancel()
        withAnimation(.easeInOut(duration: 0.25)) {
            inkProgress = trackedTargetProgress
        }
    }

    private func handleResetToday() {
        let relNow = currentRelativeNow
        pruneExpiredEvents(at: relNow)
        guard store.glassesCount > 0 || trackedTargetProgress > 0.0001 else {
            store.resetToday()
            return
        }

        let currentVisual = SplashPhysics.frameProgress(
            at: relNow,
            baseProgress: baseProgress,
            startupRevealStart: startupRevealStart,
            splashEvents: splashEvents,
            drainEvents: drainEvents
        )
        startupRevealStart = nil
        for i in splashEvents.indices {
            splashEvents[i].progressDelta = 0
        }
        for i in drainEvents.indices {
            drainEvents[i].progressDelta = 0
        }
        baseProgress = currentVisual

        store.resetToday()

        // Scale duration smoothly by remaining water; steps = 2 activates the Reset whirlpool mode in the shader.
        let resetDuration = Float(max(1.85, min(2.90, 1.65 + currentVisual * 1.25)))
        
        let resetDrain = DrainEvent(
            relativeStartTime: relNow,
            drainXFraction: 0.50,
            duration: resetDuration,
            strength: 1.55,
            steps: 2,
            progressDelta: currentVisual
        )
        if drainEvents.count >= SplashPhysics.maxConcurrentDrains {
            drainEvents.removeFirst()
        }
        drainEvents.append(resetDrain)

        isHighFPSActive = true
        scheduleEffectCleanup()

        // Switch hero ink contrast around when the descending waterline crosses mid-height (~55% elapsed).
        let inkDelay = currentVisual > 0.55 ? Double(resetDuration) * 0.55 : 0.16
        inkSyncTask?.cancel()
        inkSyncTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(inkDelay))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.42)) {
                inkProgress = 0
            }
        }
    }

    private func pruneExpiredEvents(at relativeNow: TimeInterval) {
        if let start = startupRevealStart, (relativeNow - start) >= SplashPhysics.startupRevealDuration {
            startupRevealStart = nil
        }

        splashEvents.removeAll { event in
            let expired = relativeNow - event.relativeStartTime > SplashPhysics.totalDuration + Double(event.fallDuration)
            if expired {
                baseProgress = max(0.0, min(1.0, baseProgress + event.progressDelta))
            }
            return expired
        }

        drainEvents.removeAll { event in
            let expired = relativeNow - event.relativeStartTime > Double(event.duration) + 0.55
            if expired {
                baseProgress = max(0.0, min(1.0, baseProgress - event.progressDelta))
            }
            return expired
        }
    }

    private func scheduleEffectCleanup() {
        effectCleanupTask?.cancel()
        effectCleanupTask = Task { @MainActor in
            while !Task.isCancelled {
                let relNow = currentRelativeNow
                pruneExpiredEvents(at: relNow)

                var nextWait: TimeInterval = 0
                if let start = startupRevealStart {
                    nextWait = max(nextWait, (start + SplashPhysics.startupRevealDuration) - relNow)
                }
                for event in splashEvents {
                    nextWait = max(nextWait, (event.relativeStartTime + Double(event.fallDuration) + SplashPhysics.totalDuration) - relNow)
                }
                for event in drainEvents {
                    nextWait = max(nextWait, (event.relativeStartTime + Double(event.duration) + 0.55) - relNow)
                }

                guard nextWait > 0 else {
                    isHighFPSActive = false
                    break
                }
                try? await Task.sleep(for: .seconds(nextWait + 0.05))
            }
        }
    }

    // MARK: - UI Sections

    private func heroCard(countdown: String, isDue: Bool) -> some View {
        let useDarkInk = !settings.isDarkSurface && inkProgress < 0.55
        let heroTextColor: Color = useDarkInk ? .black : .white
        let heroMutedColor: Color = useDarkInk ? .black.opacity(0.62) : .white.opacity(0.88)
        let heroShadowColor: Color = useDarkInk ? .clear : .black.opacity(0.32)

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
                Text(countdown)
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
                            Text("\(store.glassesCount)")
                                .font(.system(size: 12.5, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                            Text("/\(goal)")
                                .font(.system(size: 12, weight: .medium, design: .rounded))
                                .foregroundStyle(.white.opacity(0.55))
                        }

                        Text("\(Int(percentValue.rounded()))%")
                            .font(.system(size: 11.5, weight: .bold, design: .rounded))
                            .foregroundStyle(oceanCyan)
                    }
                    .monospacedDigit()
                }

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
                    handleAddGlass()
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
                    handleRemoveGlass()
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
                    handleResetToday()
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
            .onChange(of: isEnabled) { _, enabled in
                if !enabled && isHovered {
                    isHovered = false
                    NSCursor.pop()
                }
            }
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
