import SwiftUI

private struct PrayerArcPath: Shape {
    var startT: Double = 0.0
    var endT: Double = 1.0

    func path(in rect: CGRect) -> Path {
        let steps = 60
        let t0 = max(0, min(1, startT))
        let t1 = max(t0, min(1, endT))

        var path = Path()
        for i in 0...steps {
            let t = t0 + (t1 - t0) * (Double(i) / Double(steps))
            let pt = Self.point(at: t, in: rect)
            if i == 0 {
                path.move(to: pt)
            } else {
                path.addLine(to: pt)
            }
        }
        return path
    }

    static func point(at t: Double, in rect: CGRect) -> CGPoint {
        let clamped = max(0.0, min(1.0, t))
        // Smooth bell/sine curve: flat at ends (t=0, t=1), peaks cleanly at center (t=0.5).
        let x = rect.minX + rect.width * CGFloat(clamped)
        let s = sin(.pi * clamped)
        let y = rect.maxY - rect.height * CGFloat(s * s)
        return CGPoint(x: x, y: y)
    }
}

private struct PrayerSkyBackdropView: View {
    let phase: Double
    let arcProgress: Double
    let accentColor: Color
    let isDarkSurface: Bool

    private struct RGB {
        let r: Double
        let g: Double
        let b: Double

        func mix(with other: RGB, t: Double) -> RGB {
            let f = max(0.0, min(1.0, t))
            return RGB(
                r: r + (other.r - r) * f,
                g: g + (other.g - g) * f,
                b: b + (other.b - b) * f
            )
        }

        func scaled(_ factor: Double) -> RGB {
            RGB(r: r * factor, g: g * factor, b: b * factor)
        }

        func calibrated(isDark: Bool) -> Color {
            if isDark {
                let s = scaled(0.76)
                return Color(red: min(1, max(0, s.r)), green: min(1, max(0, s.g)), blue: min(1, max(0, s.b)))
            } else {
                let luma = 0.2126 * r + 0.7152 * g + 0.0722 * b
                let desaturated = RGB(
                    r: luma + (r - luma) * 0.52,
                    g: luma + (g - luma) * 0.52,
                    b: luma + (b - luma) * 0.52
                )
                let lightBg = desaturated.mix(with: RGB(r: 0.94, g: 0.96, b: 0.99), t: 0.58)
                return Color(red: min(1, max(0, lightBg.r)), green: min(1, max(0, lightBg.g)), blue: min(1, max(0, lightBg.b)))
            }
        }
    }

    private func smootherstep(_ x: Double) -> Double {
        let t = max(0.0, min(1.0, x))
        return t * t * t * (t * (t * 6.0 - 15.0) + 10.0)
    }

    private var accentRGB: RGB {
        let ns = NSColor(accentColor).usingColorSpace(.sRGB)
            ?? NSColor(srgbRed: 0.20, green: 0.78, blue: 0.45, alpha: 1.0)
        return RGB(r: Double(ns.redComponent), g: Double(ns.greenComponent), b: Double(ns.blueComponent))
    }

    private var skyState: (core: Color, mid: Color, outer: Color, bloom: Color, bloomOpacity: Double, nightWeight: Double) {
        let p = max(0.0, phase).truncatingRemainder(dividingBy: 4.0)

        let fajrTop = RGB(r: 0.14, g: 0.26, b: 0.48)
        let fajrMid = RGB(r: 0.20, g: 0.30, b: 0.50)
        let fajrHor = RGB(r: 0.58, g: 0.38, b: 0.46)

        let dayTop  = RGB(r: 0.16, g: 0.44, b: 0.68)
        let dayMid  = RGB(r: 0.22, g: 0.50, b: 0.72)
        let dayHor  = RGB(r: 0.36, g: 0.58, b: 0.74)

        let magTop  = RGB(r: 0.34, g: 0.22, b: 0.40)
        let magMid  = RGB(r: 0.54, g: 0.26, b: 0.32)
        let magHor  = RGB(r: 0.84, g: 0.46, b: 0.24)

        let ishaTop = RGB(r: 0.08, g: 0.13, b: 0.28)
        let ishaMid = RGB(r: 0.10, g: 0.15, b: 0.30)
        let ishaHor = RGB(r: 0.08, g: 0.12, b: 0.24)

        let topRaw: RGB
        let midRaw: RGB
        let horRaw: RGB
        var dawnWeight = 0.0
        var duskWeight = 0.0
        var nightWeight = 0.0

        if p < 1.0 {
            let t = smootherstep(p)
            topRaw = fajrTop.mix(with: dayTop, t: t)
            midRaw = fajrMid.mix(with: dayMid, t: t)
            horRaw = fajrHor.mix(with: dayHor, t: t)
            dawnWeight = 1.0 - t
        } else if p < 2.0 {
            let t = smootherstep(p - 1.0)
            topRaw = dayTop.mix(with: magTop, t: t)
            midRaw = dayMid.mix(with: magMid, t: t)
            horRaw = dayHor.mix(with: magHor, t: t)
            duskWeight = t
        } else if p < 3.0 {
            let t = smootherstep(p - 2.0)
            topRaw = magTop.mix(with: ishaTop, t: t)
            midRaw = magMid.mix(with: ishaMid, t: t)
            horRaw = magHor.mix(with: ishaHor, t: t)
            duskWeight = 1.0 - t
            nightWeight = t
        } else {
            let t = smootherstep(p - 3.0)
            topRaw = ishaTop.mix(with: fajrTop, t: t)
            midRaw = ishaMid.mix(with: fajrMid, t: t)
            horRaw = ishaHor.mix(with: fajrHor, t: t)
            nightWeight = 1.0 - t
            dawnWeight = t
        }

        let accent = accentRGB
        let core = topRaw.mix(with: topRaw.mix(with: accent, t: 0.28), t: 0.14).calibrated(isDark: isDarkSurface)
        let mid = midRaw.mix(with: midRaw.mix(with: accent, t: 0.28), t: 0.14).calibrated(isDark: isDarkSurface)
        let outer = horRaw.mix(with: horRaw.mix(with: accent, t: 0.22), t: 0.12).calibrated(isDark: isDarkSurface)

        let bloomRGB = RGB(r: 1.0, g: 0.64, b: 0.38).mix(with: accent, t: 0.20)
        let bloomColor = Color(red: bloomRGB.r, green: bloomRGB.g, blue: bloomRGB.b)
        let bloomOpacity = (dawnWeight * 0.22 + duskWeight * 0.30) * (isDarkSurface ? 1.0 : 0.45)

        return (core, mid, outer, bloomColor, bloomOpacity, nightWeight)
    }

    var body: some View {
        let state = skyState
        let clampedArc = max(0.12, min(0.88, arcProgress))
        let sArc = sin(.pi * clampedArc)
        let moonY = max(0.12, min(0.42, 0.44 - 0.28 * sArc * sArc))

        GeometryReader { geo in
            let w = max(1, geo.size.width)
            let h = max(1, geo.size.height)

            ZStack {
                // Primary convex top-center dome: brightest at top-center, curving down in the middle
                // and fading smoothly toward left, right, and bottom edges.
                EllipticalGradient(
                    stops: [
                        .init(color: state.core.opacity(isDarkSurface ? 0.96 : 0.56), location: 0.0),
                        .init(color: state.mid.opacity(isDarkSurface ? 0.72 : 0.40), location: 0.36),
                        .init(color: state.outer.opacity(isDarkSurface ? 0.28 : 0.16), location: 0.68),
                        .init(color: .clear, location: 1.0)
                    ],
                    center: UnitPoint(x: 0.5, y: 0.0),
                    startRadiusFraction: 0.0,
                    endRadiusFraction: 0.85
                )
                .frame(width: w * 1.12, height: h * 0.92)
                .position(x: w * 0.5, y: h * 0.46)

                // Soft inner glow crest right under the notch top edge for depth
                EllipticalGradient(
                    stops: [
                        .init(color: state.core.opacity(isDarkSurface ? 0.45 : 0.22), location: 0.0),
                        .init(color: state.mid.opacity(isDarkSurface ? 0.20 : 0.10), location: 0.50),
                        .init(color: .clear, location: 1.0)
                    ],
                    center: UnitPoint(x: 0.5, y: 0.0),
                    startRadiusFraction: 0.0,
                    endRadiusFraction: 0.58
                )
                .frame(width: w * 0.90, height: h * 0.64)
                .position(x: w * 0.5, y: h * 0.32)

                // Soft dawn / Maghrib horizon bloom following the same convex dome
                if state.bloomOpacity > 0.01 {
                    EllipticalGradient(
                        stops: [
                            .init(color: state.bloom.opacity(state.bloomOpacity), location: 0.0),
                            .init(color: .clear, location: 1.0)
                        ],
                        center: UnitPoint(x: 0.5, y: 0.08),
                        startRadiusFraction: 0.0,
                        endRadiusFraction: 0.72
                    )
                    .frame(width: w * 0.96, height: h * 0.72)
                    .position(x: w * 0.5, y: h * 0.36)
                }

                // Subtle static moon halo during Isha / night following arcProgress
                if state.nightWeight > 0.05 && isDarkSurface {
                    RadialGradient(
                        stops: [
                            .init(color: Color(red: 0.84, green: 0.91, blue: 1.0).opacity(0.24 * state.nightWeight), location: 0.0),
                            .init(color: Color(red: 0.84, green: 0.91, blue: 1.0).opacity(0.08 * state.nightWeight), location: 0.35),
                            .init(color: .clear, location: 1.0)
                        ],
                        center: UnitPoint(x: clampedArc, y: moonY),
                        startRadius: 0,
                        endRadius: 56
                    )
                }
            }
            .frame(width: w, height: h)
        }
        .allowsHitTesting(false)
    }
}


private struct PrayerArcCanvasView: View, Animatable {
    var progress: Double
    let accentGlowColor: Color
    let prayers: [PrayerEntry]
    let next: PrayerEntry?
    let now: Date
    let isPulsing: Bool

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    private func slotT(for index: Int, count: Int) -> Double {
        guard count > 0 else { return 0.5 }
        return (Double(index) + 0.5) / Double(count)
    }

    var body: some View {
        GeometryReader { geo in
            let arcRect = CGRect(
                x: 0,
                y: 12,
                width: max(40, geo.size.width),
                height: max(20, geo.size.height - 20)
            )
            let clamped = max(0.0, min(1.0, progress))

            ZStack {
                // Remaining solid curve
                PrayerArcPath(startT: clamped, endT: 1.0)
                    .stroke(
                        Color.primary.opacity(0.20),
                        style: StrokeStyle(lineWidth: 2.2, lineCap: .round)
                    )
                    .frame(width: arcRect.width, height: arcRect.height)
                    .position(x: arcRect.midX, y: arcRect.midY)

                // Elapsed solid arc
                if clamped > 0 {
                    PrayerArcPath(startT: 0.0, endT: clamped)
                        .stroke(
                            accentGlowColor,
                            style: StrokeStyle(lineWidth: 2.6, lineCap: .round)
                        )
                        .frame(width: arcRect.width, height: arcRect.height)
                        .position(x: arcRect.midX, y: arcRect.midY)
                }

                // 5 Prayer dots aligned directly above each of the 5 equal-width schedule columns
                ForEach(0..<prayers.count, id: \.self) { index in
                    let entry = prayers[index]
                    let t = slotT(for: index, count: prayers.count)
                    let pt = PrayerArcPath.point(at: t, in: arcRect)
                    let isUpcoming = entry.prayer == next?.prayer
                    let isPassed = entry.date <= now && !isUpcoming

                    ZStack {
                        if isPassed {
                            Circle()
                                .fill(accentGlowColor)
                                .frame(width: 9, height: 9)
                                .overlay(
                                    Circle()
                                        .strokeBorder(Color.primary.opacity(0.90), lineWidth: 1.5)
                                )
                        } else {
                            Circle()
                                .fill(Color(nsColor: .windowBackgroundColor))
                                .frame(width: 9, height: 9)
                                .overlay(
                                    Circle()
                                        .strokeBorder(
                                            isUpcoming ? accentGlowColor.opacity(0.85) : Color.primary.opacity(0.55),
                                            lineWidth: 1.8
                                        )
                                )
                        }
                    }
                    .position(x: pt.x, y: pt.y)
                }

                // Current time marker: white center + accent border + pulsing accent glow ring
                let markerPt = PrayerArcPath.point(at: clamped, in: arcRect)
                ZStack {
                    Circle()
                        .fill(accentGlowColor.opacity(isPulsing ? 0.14 : 0.36))
                        .frame(width: isPulsing ? 24 : 15, height: isPulsing ? 24 : 15)
                    Circle()
                        .fill(Color.white)
                        .frame(width: 10, height: 10)
                        .overlay(
                            Circle()
                                .strokeBorder(accentGlowColor, lineWidth: 2.5)
                        )
                        .shadow(color: accentGlowColor.opacity(0.8), radius: 5)
                }
                .position(x: markerPt.x, y: markerPt.y)
            }
        }
    }
}

struct PrayerTimesView: View {
    @ObservedObject var store: PrayerTimesStore
    @ObservedObject var settings: AppSettings

    @State private var revealProgress: CGFloat = 0
    @State private var isMarkerPulsing = false

    private var obligatoryEntries: [PrayerEntry] {
        store.todaySchedule.filter { $0.prayer.isObligatoryPrayer }
    }

    private var accentGlowColor: Color {
        settings.prayerGlowColor.palette(darkSurface: settings.isDarkSurface).accent
    }

    private var cityCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = store.activeCoordinates.timeZone
        return cal
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1.0)) { context in
            if store.isReminderGlowActive, let reminder = store.activeReminderEntry ?? store.nextPrayer {
                NotchCompletionView(
                    icon: "moon",
                    tint: accentGlowColor,
                    title: "Prayer Time",
                    subtitlePrefix: "It's time for ",
                    subtitleHighlight: reminder.prayer.title,
                    subtitleSuffix: " — \(reminder.formattedTime).",
                    primaryTitle: "Mark Prayed",
                    primaryAction: {
                        store.dismissReminder()
                    },
                    dismissAction: {
                        store.dismissReminder()
                    }
                )
            } else {
                let now = context.date
                let prayers = obligatoryEntries
                let next = store.nextPrayer
                let prev = previousPrayer(before: next, from: prayers, now: now)
                let cycleProgress = intervalProgress(from: prev, to: next, now: now)
                let arcProgress = dailyArcProgress(prayers: prayers, now: now)
                let skyPhase = skyPhaseValue(prayers: prayers, now: now)

                ZStack(alignment: .top) {
                    // Lightweight native SwiftUI top-dome sky gradient fading into the clean bottom surface
                    PrayerSkyBackdropView(
                        phase: skyPhase,
                        arcProgress: arcProgress,
                        accentColor: accentGlowColor,
                        isDarkSurface: settings.isDarkSurface
                    )

                    VStack(spacing: 8) {
                        headerRow(next: next, prev: prev, now: now, progress: cycleProgress)

                        // Full-width smooth bell curve with 5 column-aligned prayer dots + pulsing current marker
                        PrayerArcCanvasView(
                            progress: arcProgress * Double(revealProgress),
                            accentGlowColor: accentGlowColor,
                            prayers: prayers,
                            next: next,
                            now: now,
                            isPulsing: isMarkerPulsing
                        )
                        .frame(height: 54)

                        // Full-width 5-column prayer schedule row
                        scheduleRow(prayers: prayers, next: next)
                    }
                    .padding(.horizontal, 12)
                    .padding(.top, 16)
                    .padding(.bottom, 10)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
        .onAppear {
            store.recalculateIfNeeded()
            revealProgress = 0
            withAnimation(.easeOut(duration: 0.65)) {
                revealProgress = 1
            }
            isMarkerPulsing = false
            withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) {
                isMarkerPulsing = true
            }
        }
        .onDisappear {
            revealProgress = 0
            isMarkerPulsing = false
        }
    }

    // MARK: - Top Header Row

    private func headerRow(
        next: PrayerEntry?,
        prev: PrayerEntry?,
        now: Date,
        progress: Double
    ) -> some View {
        HStack(alignment: .top, spacing: 12) {
            // Left: Next prayer + time, and live countdown
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(next?.prayer.title ?? "--")
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .foregroundStyle(.primary)
                    Text(next?.formattedTime ?? "--:--")
                        .font(.system(size: 14, weight: .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.primary.opacity(0.60))
                }

                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(formattedLiveCountdown(to: next?.date, now: now))
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                    Text("left")
                        .font(.system(size: 11.5, weight: .regular))
                        .foregroundStyle(.primary.opacity(0.48))
                }
            }

            Spacer(minLength: 8)

            // Right: City, calculation method, and inline prev -> next progress bar
            VStack(alignment: .trailing, spacing: 3) {
                Text(store.activeLocationName.uppercased())
                    .font(.system(size: 10.5, weight: .medium))
                    .tracking(0.6)
                    .foregroundStyle(.primary.opacity(0.55))
                    .lineLimit(1)

                Text(settings.prayerCalculationMethod.displayName)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.primary.opacity(0.90))
                    .lineLimit(1)

                HStack(spacing: 6) {
                    Text(prev?.prayer.title ?? "")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.primary.opacity(0.55))

                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(Color.primary.opacity(0.16))
                            Capsule()
                                .fill(accentGlowColor)
                                .frame(width: max(0, geo.size.width * progress * revealProgress))
                        }
                    }
                    .frame(width: 68, height: 4.5)

                    Text(next?.prayer.title ?? "")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.primary.opacity(0.72))
                }
                .padding(.top, 5)
            }
        }
    }

    // MARK: - Bottom 5-Column Prayer Schedule Row

    private func scheduleRow(prayers: [PrayerEntry], next: PrayerEntry?) -> some View {
        HStack(spacing: 0) {
            ForEach(prayers) { entry in
                let isUpcoming = next?.prayer == entry.prayer
                VStack(spacing: 2) {
                    Text(entry.prayer.title)
                        .font(.system(size: 11, weight: isUpcoming ? .bold : .regular))
                        .foregroundStyle(isUpcoming ? Color.primary : Color.primary.opacity(0.52))
                        .lineLimit(1)

                    Text(entry.formattedTime)
                        .font(.system(size: 12, weight: isUpcoming ? .bold : .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(isUpcoming ? Color.primary : Color.primary.opacity(0.60))
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    // MARK: - Helpers

    private func previousPrayer(before next: PrayerEntry?, from prayers: [PrayerEntry], now: Date) -> PrayerEntry? {
        guard !prayers.isEmpty else { return nil }
        if let next, let idx = prayers.firstIndex(where: { $0.prayer == next.prayer }) {
            return idx > 0 ? prayers[idx - 1] : prayers.last
        }
        return prayers.last(where: { $0.date <= now }) ?? prayers.last
    }

    private func intervalProgress(from prev: PrayerEntry?, to next: PrayerEntry?, now: Date) -> Double {
        guard let prev, let next else { return 0 }
        let prevDate: Date
        if prev.date >= next.date {
            prevDate = cityCalendar.date(byAdding: .day, value: -1, to: prev.date) ?? prev.date.addingTimeInterval(-86400)
        } else {
            prevDate = prev.date
        }
        let span = next.date.timeIntervalSince(prevDate)
        guard span > 0 else { return 0 }
        return max(0, min(1, now.timeIntervalSince(prevDate) / span))
    }

    /// Maps real-world prayer windows to continuous sky phases:
    /// 0.0 = Fajr dawn, 1.0 = Dhuhr bright sky, 1.18 = Asr soft afternoon, 2.0 = Maghrib sunset, 3.0 = Isha night.
    private func skyPhaseValue(prayers: [PrayerEntry], now: Date) -> Double {
        guard prayers.count == 5 else { return 1.0 }
        let cal = cityCalendar
        let fajr = prayers[0].date
        let dhuhr = prayers[1].date
        let asr = prayers[2].date
        let maghrib = prayers[3].date
        let isha = prayers[4].date

        if now < fajr {
            let prevIsha = cal.date(byAdding: .day, value: -1, to: isha) ?? isha.addingTimeInterval(-86400)
            let span = max(1, fajr.timeIntervalSince(prevIsha))
            let frac = max(0, min(1, now.timeIntervalSince(prevIsha) / span))
            return frac < 0.80 ? (3.0 + frac * 0.45) : (3.36 + ((frac - 0.80) / 0.20) * 0.64)
        }
        if now < dhuhr {
            let span = max(1, dhuhr.timeIntervalSince(fajr))
            let frac = max(0, min(1, now.timeIntervalSince(fajr) / span))
            return frac < 0.35 ? (frac / 0.35) * 0.85 : (0.85 + ((frac - 0.35) / 0.65) * 0.15)
        }
        if now < asr {
            let span = max(1, asr.timeIntervalSince(dhuhr))
            let frac = max(0, min(1, now.timeIntervalSince(dhuhr) / span))
            return 1.0 + frac * 0.18
        }
        if now < maghrib {
            let span = max(1, maghrib.timeIntervalSince(asr))
            let frac = max(0, min(1, now.timeIntervalSince(asr) / span))
            return 1.18 + pow(frac, 1.35) * 0.82
        }
        if now < isha {
            let span = max(1, isha.timeIntervalSince(maghrib))
            let frac = max(0, min(1, now.timeIntervalSince(maghrib) / span))
            return 2.0 + frac
        }
        let nextFajr = cal.date(byAdding: .day, value: 1, to: fajr) ?? fajr.addingTimeInterval(86400)
        let span = max(1, nextFajr.timeIntervalSince(isha))
        let frac = max(0, min(1, now.timeIntervalSince(isha) / span))
        return frac < 0.80 ? (3.0 + frac * 0.45) : (3.36 + ((frac - 0.80) / 0.20) * 0.64)
    }

    private func dailyArcProgress(prayers: [PrayerEntry], now: Date) -> Double {
        let count = prayers.count
        guard count == 5 else { return 0 }
        let cal = cityCalendar

        func slotT(_ index: Int) -> Double {
            (Double(index) + 0.5) / Double(count)
        }

        let ishaSlot = slotT(count - 1)
        let fajrDate = prayers[0].date
        let ishaDate = prayers[count - 1].date

        if now < fajrDate {
            let prevIsha = cal.date(byAdding: .day, value: -1, to: ishaDate) ?? ishaDate.addingTimeInterval(-86400)
            let nightSpan = max(1, fajrDate.timeIntervalSince(prevIsha))
            let frac = max(0, min(1, now.timeIntervalSince(prevIsha) / nightSpan))
            return ishaSlot + (1.0 - ishaSlot) * frac
        }
        if now >= ishaDate {
            let nextFajr = cal.date(byAdding: .day, value: 1, to: fajrDate) ?? fajrDate.addingTimeInterval(86400)
            let nightSpan = max(1, nextFajr.timeIntervalSince(ishaDate))
            let frac = max(0, min(1, now.timeIntervalSince(ishaDate) / nightSpan))
            return ishaSlot + (1.0 - ishaSlot) * frac
        }

        for i in 0..<(count - 1) {
            let start = prayers[i].date
            let end = prayers[i + 1].date
            if now >= start && now < end {
                let span = end.timeIntervalSince(start)
                let frac = span > 0 ? max(0, min(1, now.timeIntervalSince(start) / span)) : 0
                return slotT(i) + (slotT(i + 1) - slotT(i)) * frac
            }
        }
        return slotT(count - 1)
    }

    private func formattedLiveCountdown(to target: Date?, now: Date) -> String {
        guard let target else { return "--:--:--" }
        let remaining = max(0, Int(ceil(target.timeIntervalSince(now))))
        let hours = remaining / 3600
        let minutes = (remaining % 3600) / 60
        let seconds = remaining % 60
        return String(format: "%02d:%02d:%02d", hours, minutes, seconds)
    }
}
