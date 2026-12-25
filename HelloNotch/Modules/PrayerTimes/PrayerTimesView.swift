import SwiftUI

private struct PrayerArcPath: Shape {
    var startT: Double = 0.0
    var endT: Double = 1.0

    func path(in rect: CGRect) -> Path {
        let p0 = CGPoint(x: rect.minX, y: rect.maxY)
        let p2 = CGPoint(x: rect.maxX, y: rect.maxY)
        let control = CGPoint(x: rect.midX, y: rect.minY - rect.height * 0.65)

        let steps = 40
        let t0 = max(0, min(1, startT))
        let t1 = max(t0, min(1, endT))

        var path = Path()
        for i in 0...steps {
            let t = t0 + (t1 - t0) * (Double(i) / Double(steps))
            let pt = Self.point(at: t, p0: p0, control: control, p2: p2)
            if i == 0 {
                path.move(to: pt)
            } else {
                path.addLine(to: pt)
            }
        }
        return path
    }

    static func point(at t: Double, in rect: CGRect) -> CGPoint {
        let p0 = CGPoint(x: rect.minX, y: rect.maxY)
        let p2 = CGPoint(x: rect.maxX, y: rect.maxY)
        let control = CGPoint(x: rect.midX, y: rect.minY - rect.height * 0.65)
        return point(at: max(0, min(1, t)), p0: p0, control: control, p2: p2)
    }

    private static func point(at t: Double, p0: CGPoint, control: CGPoint, p2: CGPoint) -> CGPoint {
        let mt = 1.0 - t
        let x = mt * mt * p0.x + 2 * mt * t * control.x + t * t * p2.x
        let y = mt * mt * p0.y + 2 * mt * t * control.y + t * t * p2.y
        return CGPoint(x: x, y: y)
    }
}

struct PrayerTimesView: View {
    @ObservedObject var store: PrayerTimesStore
    @ObservedObject var settings: AppSettings

    private var obligatoryEntries: [PrayerEntry] {
        store.todaySchedule.filter { $0.prayer.isObligatoryPrayer }
    }

    private var accentGlowColor: Color {
        settings.prayerGlowColor.color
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

                HStack(alignment: .bottom, spacing: 24) {
                    // LEFT COLUMN: Next prayer, live HH:mm:ss countdown, progress bar, city & method
                    leftColumn(next: next, prev: prev, now: now, progress: cycleProgress)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    // RIGHT COLUMN: Wide curved arc with 5 prayer nodes + glowing sun + 5-column row
                    rightColumn(prayers: prayers, next: next, arcProgress: arcProgress, now: now)
                        .frame(maxWidth: .infinity, alignment: .center)
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            }
        }
        .onAppear {
            store.recalculateIfNeeded()
        }
    }

    // MARK: - Left Column

    private func leftColumn(
        next: PrayerEntry?,
        prev: PrayerEntry?,
        now: Date,
        progress: Double
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            // Row 1: Prayer name + scheduled time
            HStack(alignment: .firstTextBaseline) {
                Text(next?.prayer.title ?? "--")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Spacer()
                Text(next?.formattedTime ?? "--:--")
                    .font(.system(size: 19, weight: .medium, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.85))
            }

            // Row 2: Live HH:mm:ss countdown + "left"
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Text(formattedLiveCountdown(to: next?.date, now: now))
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                Text("left")
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(.white.opacity(0.45))
            }
            .padding(.top, 4)

            // Row 3: Thin horizontal progress bar
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.14))
                    Capsule()
                        .fill(accentGlowColor)
                        .frame(width: max(0, geo.size.width * progress))
                }
            }
            .frame(height: 4.5)
            .padding(.top, 12)

            // Row 4: Prev -> Next labels
            HStack {
                Text(prev?.prayer.title ?? "")
                Spacer()
                Text(next?.prayer.title ?? "")
            }
            .font(.system(size: 10.5, weight: .medium))
            .foregroundStyle(.white.opacity(0.42))
            .padding(.top, 6)

            // Row 5: Uppercased City + Method
            HStack {
                Text(store.activeLocationName.uppercased())
                    .font(.system(size: 11, weight: .medium))
                    .tracking(0.6)
                    .foregroundStyle(.white.opacity(0.55))
                    .lineLimit(1)
                Spacer()
                Text(settings.prayerCalculationMethod.displayName)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.82))
            }
            .padding(.top, 16)
        }
    }

    // MARK: - Right Column

    private func rightColumn(
        prayers: [PrayerEntry],
        next: PrayerEntry?,
        arcProgress: (isDaytime: Bool, value: Double),
        now: Date
    ) -> some View {
        VStack(spacing: 10) {
            // Wide gentle curved arc
            GeometryReader { geo in
                let arcRect = CGRect(
                    x: 16,
                    y: 12,
                    width: max(40, geo.size.width - 32),
                    height: max(24, geo.size.height - 20)
                )

                ZStack {
                    // Remaining dashed arc
                    PrayerArcPath(startT: arcProgress.value, endT: 1.0)
                        .stroke(
                            Color.white.opacity(0.22),
                            style: StrokeStyle(lineWidth: 1.8, lineCap: .round, dash: [2.5, 4])
                        )
                        .frame(width: arcRect.width, height: arcRect.height)
                        .position(x: arcRect.midX, y: arcRect.midY)

                    // Elapsed solid arc
                    if arcProgress.value > 0 {
                        PrayerArcPath(startT: 0.0, endT: arcProgress.value)
                            .stroke(
                                accentGlowColor,
                                style: StrokeStyle(lineWidth: 2.0, lineCap: .round)
                            )
                            .frame(width: arcRect.width, height: arcRect.height)
                            .position(x: arcRect.midX, y: arcRect.midY)
                    }

                    // 5 Prayer dots placed proportionally by actual elapsed time (Fajr -> Isha)
                    ForEach(0..<prayers.count, id: \.self) { index in
                        let entry = prayers[index]
                        let t = prayerTimePosition(for: entry.date, prayers: prayers)
                        let pt = PrayerArcPath.point(at: t, in: arcRect)
                        let isUpcoming = entry.prayer == next?.prayer
                        let isPassed = entry.date < now && !isUpcoming

                        Circle()
                            .fill(isUpcoming ? accentGlowColor : (isPassed ? accentGlowColor.opacity(0.75) : Color.white.opacity(0.32)))
                            .frame(width: isUpcoming ? 7 : 5, height: isUpcoming ? 7 : 5)
                            .position(x: pt.x, y: pt.y)
                    }

                    // Glowing sun / moon marker along the arc
                    let markerPt = PrayerArcPath.point(at: arcProgress.value, in: arcRect)
                    if arcProgress.isDaytime {
                        Circle()
                            .fill(Color(red: 1.0, green: 0.88, blue: 0.30))
                            .frame(width: 15, height: 15)
                            .shadow(color: Color.yellow.opacity(0.75), radius: 8)
                            .shadow(color: Color.orange.opacity(0.45), radius: 14)
                            .position(x: markerPt.x, y: markerPt.y)
                    } else {
                        Image(systemName: "moon.fill")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(Color(red: 0.78, green: 0.84, blue: 1.0))
                            .shadow(color: Color.indigo.opacity(0.7), radius: 6)
                            .position(x: markerPt.x, y: markerPt.y)
                    }
                }
            }
            .frame(height: 86)

            // 5-column prayer schedule row
            HStack(spacing: 4) {
                ForEach(prayers) { entry in
                    let isUpcoming = next?.prayer == entry.prayer
                    VStack(spacing: 3) {
                        Text(entry.prayer.title)
                            .font(.system(size: 11, weight: isUpcoming ? .bold : .regular))
                            .foregroundStyle(isUpcoming ? .white : .white.opacity(0.48))
                            .lineLimit(1)

                        Text(entry.formattedTime)
                            .font(.system(size: 12, weight: isUpcoming ? .bold : .medium, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(isUpcoming ? .white : .white.opacity(0.55))
                    }
                    .frame(maxWidth: .infinity)
                }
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

    private func prayerTimePosition(for date: Date, prayers: [PrayerEntry]) -> Double {
        guard let fajr = prayers.first,
              let isha = prayers.last else {
            return 0
        }
        let totalSpan = isha.date.timeIntervalSince(fajr.date)
        guard totalSpan > 0 else { return 0 }
        return max(0, min(1, date.timeIntervalSince(fajr.date) / totalSpan))
    }

    private func dailyArcProgress(prayers: [PrayerEntry], now: Date) -> (isDaytime: Bool, value: Double) {
        guard prayers.count == 5,
              let fajr = prayers.first,
              let maghrib = prayers.first(where: { $0.prayer == .maghrib }),
              let isha = prayers.last else {
            return (false, 0)
        }

        if now < fajr.date {
            return (false, 0.0)
        }
        if now >= isha.date {
            return (false, 1.0)
        }

        let t = prayerTimePosition(for: now, prayers: prayers)
        let isDay = now >= fajr.date && now < maghrib.date
        return (isDay, t)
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
