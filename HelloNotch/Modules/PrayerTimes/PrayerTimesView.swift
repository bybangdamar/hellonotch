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
        settings.prayerGlowColor.palette(darkSurface: settings.skinMode != .light).accent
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

                VStack(spacing: 6) {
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
                    .frame(height: 56)

                    // Full-width 5-column prayer schedule row
                    scheduleRow(prayers: prayers, next: next)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 2)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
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
        let span = next.date.timeIntervalSince(prev.date)
        guard span > 0 else { return 0 }
        return max(0, min(1, now.timeIntervalSince(prev.date) / span))
    }

    private func dailyArcProgress(prayers: [PrayerEntry], now: Date) -> Double {
        let count = prayers.count
        guard count == 5 else { return 0 }

        func slotT(_ index: Int) -> Double {
            (Double(index) + 0.5) / Double(count)
        }

        let ishaSlot = slotT(count - 1)
        let fajrDate = prayers[0].date
        let ishaDate = prayers[count - 1].date

        if now < fajrDate {
            // After midnight, approaching today's Fajr: show progress nearing the end past Isha (0.95 -> 1.0)
            let prevIsha = Calendar.current.date(byAdding: .day, value: -1, to: ishaDate) ?? ishaDate.addingTimeInterval(-86400)
            let nightSpan = max(1, fajrDate.timeIntervalSince(prevIsha))
            let frac = max(0, min(1, now.timeIntervalSince(prevIsha) / nightSpan))
            return ishaSlot + (1.0 - ishaSlot) * frac
        }
        if now >= ishaDate {
            // After today's Isha, moving past the Isha dot toward tomorrow's Fajr (0.9 -> 1.0)
            let nextFajr = Calendar.current.date(byAdding: .day, value: 1, to: fajrDate) ?? fajrDate.addingTimeInterval(86400)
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
