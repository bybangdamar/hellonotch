import SwiftUI

struct BatteryView: View {
    @ObservedObject var manager: BatteryManager
    @ObservedObject var settings: AppSettings

    @State private var revealProgress: CGFloat = 0
    @State private var isVisible = false

    private var fullGlowColor: Color {
        settings.batteryFullGlowColor.palette(darkSurface: settings.isDarkSurface).accent
    }

    private var isEnergyFlowActive: Bool {
        manager.isCharging && isVisible
    }

    private var adaptiveColor: Color {
        let isDarkSurface = settings.isDarkSurface
        if manager.percentage < 5 {
            return .red
        }
        if manager.percentage <= settings.batteryLowAlertThreshold {
            return settings.batteryLowGlowColor.palette(darkSurface: isDarkSurface).accent
        }
        return settings.batteryFullGlowColor.palette(darkSurface: isDarkSurface).accent
    }

    private var targetBadgeText: String? {
        if manager.isCharging && settings.batteryFullAlertEnabled {
            return "TARGET \(settings.batteryFullAlertThreshold)%"
        }
        if !manager.isPluggedIn && settings.batteryLowAlertEnabled {
            return "LOW \(settings.batteryLowAlertThreshold)%"
        }
        return nil
    }

    var body: some View {
        VStack(spacing: 8) {
            if let alert = manager.activeAlert {
                switch alert {
                case .lowBattery(let pct):
                    NotchAlertBanner(
                        icon: "battery.25",
                        tint: pct < 5 ? .red : settings.batteryLowGlowColor.color,
                        title: "Low Battery",
                        subtitle: "\(pct)% remaining. Connect your charger.",
                        dismissAction: {
                            manager.dismissAlert()
                        }
                    )
                case .chargeLimitReached(let pct, let isFull):
                    NotchAlertBanner(
                        icon: "battery.100.bolt",
                        tint: settings.batteryFullGlowColor.color,
                        title: isFull ? "Battery Fully Charged" : "Charge Limit Reached",
                        subtitle: "\(pct)% reached. You can unplug your charger.",
                        dismissAction: {
                            manager.dismissAlert()
                        }
                    )
                }
            }

            HStack(spacing: 10) {
                primaryBatteryCard
                    .frame(maxWidth: settings.batteryShowDetailedMetrics ? 200 : .infinity, maxHeight: .infinity)

                if settings.batteryShowDetailedMetrics {
                    VStack(spacing: 10) {
                        powerDrawCard
                            .frame(maxWidth: .infinity, maxHeight: .infinity)

                        HStack(spacing: 10) {
                            cyclesBentoCard
                            metricBentoCard(
                                title: "POWER",
                                value: manager.isCharging ? "Charging" : (manager.isPluggedIn ? "AC Power" : "Battery"),
                                leadingIcon: manager.isCharging ? "bolt.fill" : nil,
                                iconColor: fullGlowColor
                            )
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.top, 2)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            isVisible = true
            manager.refresh()
            revealProgress = 0
            withAnimation(.easeOut(duration: 0.7)) {
                revealProgress = 1
            }
        }
        .onDisappear {
            isVisible = false
            revealProgress = 0
        }
    }

    // MARK: - Left Bento Card (Segmented Ring)

    private var primaryBatteryCard: some View {
        VStack(spacing: 12) {
            ZStack {
                BatterySegmentedRingView(
                    percentage: manager.percentage,
                    color: adaptiveColor,
                    fullGlowColor: fullGlowColor,
                    segmentCount: 24,
                    revealProgress: revealProgress,
                    isChargingActive: isEnergyFlowActive
                )
                .frame(width: 112, height: 112)

                BatteryAnimatedText(value: Double(manager.percentage) * Double(revealProgress), format: .percent)
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
            }

            Text(manager.timeRemainingText)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.primary.opacity(0.85))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        .padding(.vertical, 10)
        .padding(.horizontal, 12)
        .background(bentoCardBackground)
    }

    // MARK: - Right Top Power Draw Card

    private var powerDrawCard: some View {
        let samples = manager.wattageHistory
        let peakVal = samples.max(by: { abs($0) < abs($1) }) ?? manager.wattageW
        let avgVal: Double? = samples.isEmpty
            ? manager.wattageW
            : (samples.reduce(0, +) / Double(samples.count))

        return VStack(spacing: 0) {
            // Top label + current wattage
            HStack(alignment: .firstTextBaseline) {
                Text("POWER DRAW")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(0.6)
                    .foregroundStyle(.primary.opacity(0.48))

                Spacer()

                if let wattage = manager.wattageW {
                    BatteryAnimatedText(value: wattage * Double(revealProgress), format: .wattage)
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                } else {
                    Text("--")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 9)
            .padding(.bottom, 4)

            // Full-width smooth Line Gradient Chart
            PowerSparklineView(samples: samples, color: adaptiveColor, revealProgress: revealProgress)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.vertical, 2)

            Rectangle()
                .fill(Color.primary.opacity(0.08))
                .frame(height: 0.75)

            // Bottom Peak & Avg row
            HStack {
                HStack(spacing: 4) {
                    Text("Peak")
                        .foregroundStyle(.primary.opacity(0.45))
                    if let peakVal {
                        BatteryAnimatedText(value: peakVal * Double(revealProgress), format: .wattage)
                            .monospacedDigit()
                            .foregroundStyle(.primary.opacity(0.85))
                    } else {
                        Text("--")
                            .monospacedDigit()
                            .foregroundStyle(.primary.opacity(0.85))
                    }
                }
                Spacer()
                HStack(spacing: 4) {
                    Text("Avg")
                        .foregroundStyle(.primary.opacity(0.45))
                    if let avgVal {
                        BatteryAnimatedText(value: avgVal * Double(revealProgress), format: .wattage)
                            .monospacedDigit()
                            .foregroundStyle(.primary.opacity(0.85))
                    } else {
                        Text("--")
                            .monospacedDigit()
                            .foregroundStyle(.primary.opacity(0.85))
                    }
                }
            }
            .font(.system(size: 9.5, weight: .medium, design: .rounded))
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .background(bentoCardBackground)
    }

    // MARK: - Right Bottom Metric Cards

    private var cyclesBentoCard: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("CYCLES")
                .font(.system(size: 10, weight: .semibold))
                .tracking(0.6)
                .foregroundStyle(.primary.opacity(0.50))

            if let cycleCount = manager.cycleCount {
                BatteryAnimatedText(value: Double(cycleCount) * Double(revealProgress), format: .integer)
                    .font(.system(size: 21, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
                    .lineLimit(1)
            } else {
                Text("--")
                    .font(.system(size: 21, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(bentoCardBackground)
    }

    private func metricBentoCard(
        title: String,
        value: String,
        leadingIcon: String? = nil,
        iconColor: Color? = nil
    ) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 10, weight: .semibold))
                .tracking(0.6)
                .foregroundStyle(.primary.opacity(0.50))

            HStack(spacing: 5) {
                if let leadingIcon {
                    Image(systemName: leadingIcon)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(iconColor ?? .primary)
                }

                Text(value)
                    .font(.system(size: 21, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(bentoCardBackground)
    }

    private var bentoCardBackground: some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(Color.primary.opacity(0.055))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.09), lineWidth: 0.75)
            )
    }
}

private struct BatteryAnimatedText: View, Animatable {
    enum Format {
        case wattage
        case percent
        case integer
    }

    var value: Double
    let format: Format

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        switch format {
        case .wattage:
            Text(String(format: "%+.1fW", value))
        case .percent:
            Text("\(Int(value.rounded()))%")
        case .integer:
            Text("\(Int(value.rounded()))")
        }
    }
}

private struct BatterySegmentedRingView: View, Animatable {
    let percentage: Int
    let color: Color
    let fullGlowColor: Color
    let segmentCount: Int
    var revealProgress: CGFloat
    let isChargingActive: Bool

    var animatableData: CGFloat {
        get { revealProgress }
        set { revealProgress = newValue }
    }

    private var activeSegments: Int {
        let clamped = max(0, min(100, percentage))
        return Int((Double(clamped) / 100.0 * Double(segmentCount)).rounded())
    }

    var body: some View {
        let revealedCount = Int((Double(activeSegments) * Double(revealProgress)).rounded())

        if isChargingActive && revealedCount > 0 {
            TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: false)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                let cycle = (t / 2.2).truncatingRemainder(dividingBy: 1.0)
                let wavePos = cycle * Double(revealedCount)
                let leadPulse = 0.35 + 0.35 * (0.5 + 0.5 * sin(t * 3.4))

                ZStack {
                    ForEach(0..<segmentCount, id: \.self) { index in
                        let isActive = index < revealedCount
                        let angle = Double(index) * (360.0 / Double(segmentCount))

                        if isActive {
                            let isLeadingTick = (index == revealedCount - 1)
                            let rawDist = wavePos - Double(index)
                            let wrappedDist = (rawDist + Double(revealedCount)).truncatingRemainder(dividingBy: Double(revealedCount))
                            let waveStrength = exp(-(wrappedDist * wrappedDist) / 5.5)
                            let glowAmount = isLeadingTick ? max(waveStrength, leadPulse) : waveStrength

                            Capsule()
                                .fill(color)
                                .overlay(
                                    Capsule()
                                        .fill(fullGlowColor.opacity(0.45 * glowAmount))
                                )
                                .overlay(
                                    Capsule()
                                        .fill(Color.white.opacity(isLeadingTick ? 0.52 * leadPulse : 0.42 * waveStrength))
                                )
                                .frame(width: 4.5, height: 12)
                                .shadow(
                                    color: glowAmount > 0.12 ? fullGlowColor.opacity(0.65 * glowAmount) : .clear,
                                    radius: isLeadingTick ? (3.5 + 3.0 * leadPulse) : (4.5 * waveStrength)
                                )
                                .offset(y: -48)
                                .rotationEffect(.degrees(angle))
                        } else {
                            Capsule()
                                .fill(Color.primary.opacity(0.14))
                                .frame(width: 4.5, height: 12)
                                .offset(y: -48)
                                .rotationEffect(.degrees(angle))
                        }
                    }
                }
            }
        } else {
            ZStack {
                ForEach(0..<segmentCount, id: \.self) { index in
                    let isActive = index < revealedCount
                    let angle = Double(index) * (360.0 / Double(segmentCount))

                    Capsule()
                        .fill(isActive ? color : Color.primary.opacity(0.14))
                        .frame(width: 4.5, height: 12)
                        .offset(y: -48)
                        .rotationEffect(.degrees(angle))
                }
            }
        }
    }
}

private struct PowerSparklineView: View {
    let samples: [Double]
    let color: Color
    let revealProgress: CGFloat

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let points = chartPoints(width: w, height: h)

            ZStack {
                // Subtle horizontal dashed gridlines
                Path { path in
                    for frac in [0.33, 0.66] {
                        let y = h * frac
                        path.move(to: CGPoint(x: 0, y: y))
                        path.addLine(to: CGPoint(x: w, y: y))
                    }
                }
                .stroke(
                    Color.primary.opacity(0.08),
                    style: StrokeStyle(lineWidth: 0.75, dash: [4, 4])
                )

                if let linePath = smoothPath(from: points),
                   let first = points.first,
                   let last = points.last {
                    // Vertical gradient area fill under the line
                    Path { area in
                        area.addPath(linePath)
                        area.addLine(to: CGPoint(x: last.x, y: h))
                        area.addLine(to: CGPoint(x: first.x, y: h))
                        area.closeSubpath()
                    }
                    .fill(
                        LinearGradient(
                            colors: [color.opacity(0.32), color.opacity(0.02)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )

                    // Smooth bright line stroke
                    linePath
                        .stroke(color, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))

                    // Static glowing live endpoint dot
                    ZStack {
                        Circle()
                            .fill(color.opacity(0.35))
                            .frame(width: 14, height: 14)
                        Circle()
                            .fill(Color.white)
                            .frame(width: 7, height: 7)
                            .overlay(Circle().strokeBorder(color, lineWidth: 1.5))
                    }
                    .position(x: last.x, y: last.y)
                    .opacity(revealProgress > 0.85 ? 1 : 0)
                }
            }
            .mask(alignment: .leading) {
                Rectangle()
                    .frame(width: max(0, w * revealProgress))
            }
        }
    }

    private func chartPoints(width: CGFloat, height: CGFloat) -> [CGPoint] {
        let values = displaySamples
        guard values.count >= 2 else { return [] }

        let minVal = values.min() ?? 0
        let maxVal = values.max() ?? 1
        let span = max(0.5, maxVal - minVal)
        let padTop: CGFloat = 8
        let padBottom: CGFloat = 6
        let usableHeight = max(8, height - padTop - padBottom)
        let plotWidth = max(10, width - 8)
        let stepX = plotWidth / CGFloat(values.count - 1)

        return values.enumerated().map { index, val in
            let x = CGFloat(index) * stepX
            let normalized = (val - minVal) / span
            let y = height - padBottom - CGFloat(normalized) * usableHeight
            return CGPoint(x: x, y: y)
        }
    }

    private func smoothPath(from points: [CGPoint]) -> Path? {
        guard points.count >= 2 else { return nil }
        var path = Path()
        path.move(to: points[0])
        for i in 1..<points.count {
            let prev = points[i - 1]
            let curr = points[i]
            let midX = (prev.x + curr.x) / 2
            path.addCurve(
                to: curr,
                control1: CGPoint(x: midX, y: prev.y),
                control2: CGPoint(x: midX, y: curr.y)
            )
        }
        return path
    }

    private var displaySamples: [Double] {
        if samples.count >= 2 {
            return samples
        }
        let base = samples.first ?? 0
        return [base, base]
    }
}
