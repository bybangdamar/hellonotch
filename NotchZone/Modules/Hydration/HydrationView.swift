import Foundation
import SwiftUI

struct HydrationView: View {
    @ObservedObject var store: HydrationStore
    @ObservedObject var settings: AppSettings

    @State private var showIntervalPicker = false
    private let intervalOptions = [15, 30, 45, 60, 90, 120]

    private var accentGlowColor: Color {
        settings.hydrationGlowColor.color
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
                VStack(spacing: 8) {
                    heroCard(countdown: countdown, isDue: false)
                    dailyGoalBar
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }
    }

    private func heroCard(countdown: String, isDue: Bool) -> some View {
        VStack(spacing: 5) {
            HStack(spacing: 5) {
                Circle()
                    .fill(store.isGoalReached ? Color.green : accentGlowColor)
                    .frame(width: 6, height: 6)
                Text(store.isGoalReached ? "DAILY GOAL REACHED" : (isDue ? "TIME TO DRINK" : "NEXT REMINDER"))
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(1.2)
                    .foregroundStyle(
                        store.isGoalReached
                            ? Color.green.opacity(0.95)
                            : (isDue ? accentGlowColor.opacity(0.95) : Color.white.opacity(0.75))
                    )
            }

            Text(countdown)
                .font(.system(size: (isDue || store.isGoalReached) ? 28 : 42, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.white)
                .padding(.vertical, -2)

            if store.isGoalReached {
                Text("Nice work! Reminders are paused until tomorrow.")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.65))
                    .padding(.top, 2)
            } else if isDue {
                NotchAlertBanner(
                    icon: "drop.fill",
                    tint: accentGlowColor,
                    title: "Time to drink water",
                    subtitle: "Goal: \(store.glassesCount) / \(settings.hydrationDailyGoal) glasses today.",
                    primaryTitle: "+ Drink",
                    primaryAction: {
                        store.addGlass()
                    },
                    dismissAction: {
                        store.dismissReminder()
                    }
                )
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
                            normalBackground: isSelected ? accentGlowColor.opacity(0.9) : Color.white.opacity(0.08),
                            hoverBackground: isSelected ? accentGlowColor : Color.white.opacity(0.18),
                            normalForeground: isSelected ? .black : .white.opacity(0.82),
                            hoverForeground: isSelected ? .black : .white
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
                            .foregroundStyle(.white.opacity(0.7))
                            .frame(width: 20, height: 20)
                    }
                    .buttonStyle(HoverCircleIconButtonStyle())
                    .help("Close interval selector")
                }
            } else {
                HStack(spacing: 8) {
                    Text("\(String(format: "%02d:00", settings.hydrationStartHour))–\(String(format: "%02d:00", settings.hydrationEndHour))")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.55))

                    Circle()
                        .fill(Color.white.opacity(0.28))
                        .frame(width: 3, height: 3)

                    Button {
                        withAnimation(.easeOut(duration: 0.14)) {
                            showIntervalPicker = true
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text("Every \(settings.hydrationIntervalMinutes)m")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.88))
                            Image(systemName: "chevron.down")
                                .font(.system(size: 8.5, weight: .bold))
                                .foregroundStyle(.white.opacity(0.65))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 3)
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.16), lineWidth: 0.75))
                    }
                    .buttonStyle(HoverCapsuleButtonStyle(
                        normalBackground: Color.white.opacity(0.06),
                        hoverBackground: Color.white.opacity(0.14),
                        normalForeground: .white.opacity(0.88),
                        hoverForeground: .white
                    ))
                    .help("Change reminder interval")
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var dailyGoalBar: some View {
        HStack(spacing: 12) {
            VStack(spacing: 5) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Daily Goal")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.62))
                    Spacer()
                    HStack(spacing: 2) {
                        Text("\(store.glassesCount)")
                            .font(.system(size: 12.5, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                        Text("/ \(settings.hydrationDailyGoal)")
                            .font(.system(size: 11.5, weight: .medium, design: .rounded))
                            .foregroundStyle(.white.opacity(0.5))
                    }
                    .monospacedDigit()
                }

                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.white.opacity(0.12))
                        Capsule()
                            .fill(accentGlowColor)
                            .frame(width: max(0, proxy.size.width * store.progress))
                            .animation(.spring(response: 0.35, dampingFraction: 0.8), value: store.progress)
                    }
                }
                .frame(height: 5)
            }
            .frame(maxWidth: .infinity)

            HStack(spacing: 6) {
                Button {
                    store.addGlass()
                } label: {
                    Text("+1")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                }
                .buttonStyle(HoverCapsuleButtonStyle(
                    normalBackground: accentGlowColor.opacity(0.92),
                    hoverBackground: accentGlowColor,
                    normalForeground: .black,
                    hoverForeground: .black
                ))
                .help("Log one glass of water")

                Button {
                    store.removeGlass()
                } label: {
                    Image(systemName: "minus")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white.opacity(store.glassesCount == 0 ? 0.3 : 0.88))
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(HoverCircleIconButtonStyle(
                    normalBackground: Color.white.opacity(0.08),
                    hoverBackground: Color.white.opacity(0.20)
                ))
                .disabled(store.glassesCount == 0)
                .help("Remove one glass from today's count")

                Button {
                    store.resetToday()
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.75))
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(HoverCircleIconButtonStyle(
                    normalBackground: Color.white.opacity(0.08),
                    hoverBackground: Color.red.opacity(0.55)
                ))
                .help("Reset today's water count to 0")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.white.opacity(0.035))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.75)
        )
    }
}
