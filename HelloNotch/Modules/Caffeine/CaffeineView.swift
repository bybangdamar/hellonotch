import SwiftUI

struct CaffeineView: View {
    @ObservedObject var manager: CaffeineManager
    @ObservedObject var settings: AppSettings

    @State private var isEditingCustom = false
    @State private var customMinutesText = "60"

    private var amber: Color {
        settings.caffeineGlowColor.color
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: manager.isActive ? 1.0 : 60.0)) { context in
            if manager.isComplete {
                NotchCompletionView(
                    icon: "cup.and.saucer",
                    tint: amber,
                    title: "Keep Awake Ended",
                    subtitlePrefix: "Session complete — ran for ",
                    subtitleHighlight: "\(manager.selectedMinutes)m",
                    subtitleSuffix: ".",
                    primaryTitle: "Restart",
                    primaryAction: {
                        manager.restart()
                    },
                    dismissAction: {
                        manager.dismissCompletion()
                    }
                )
            } else {
                VStack(alignment: .center, spacing: 6) {
                // Row 1: Centered duration preset pills (matching Timers)
                HStack(spacing: 4) {
                    ForEach(CaffeineDuration.allCases) { preset in
                        let isSelected = !isEditingCustom && manager.selectedMinutes == preset.minutes
                        Button {
                            withAnimation(.easeInOut(duration: 0.15)) {
                                isEditingCustom = false
                                manager.selectMinutes(preset.minutes)
                            }
                        } label: {
                            Text(preset.label)
                                .font(.system(size: 10.5, weight: .semibold))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 3.5)
                        }
                        .buttonStyle(HoverCapsuleButtonStyle(
                            normalBackground: isSelected ? amber : Color.white.opacity(0.08),
                            hoverBackground: isSelected ? amber.opacity(0.88) : Color.white.opacity(0.18),
                            normalForeground: isSelected ? .black : .white.opacity(0.72),
                            hoverForeground: isSelected ? .black : .white
                        ))
                    }

                    let isCustomActive = isEditingCustom || !CaffeineDuration.allCases.map(\.minutes).contains(manager.selectedMinutes)
                    Button {
                        withAnimation(.easeInOut(duration: 0.15)) {
                            if isEditingCustom {
                                isEditingCustom = false
                            } else {
                                customMinutesText = "\(manager.selectedMinutes)"
                                isEditingCustom = true
                            }
                        }
                    } label: {
                        Text(!isEditingCustom && isCustomActive ? "\(manager.selectedMinutes)m" : "Custom")
                            .font(.system(size: 10.5, weight: .semibold))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 3.5)
                    }
                    .buttonStyle(HoverCapsuleButtonStyle(
                        normalBackground: isCustomActive ? amber : Color.white.opacity(0.08),
                        hoverBackground: isCustomActive ? amber.opacity(0.88) : Color.white.opacity(0.18),
                        normalForeground: isCustomActive ? .black : .white.opacity(0.72),
                        hoverForeground: isCustomActive ? .black : .white
                    ))
                }
                .frame(maxWidth: .infinity, alignment: .center)
                .frame(height: 26, alignment: .center)

                Spacer(minLength: 0)

                // Row 2: Live countdown timer (or inline 3-digit custom editor matching Timers)
                Group {
                    if isEditingCustom {
                        HStack(spacing: 6) {
                            TextField("60", text: $customMinutesText)
                                .textFieldStyle(.plain)
                                .font(.system(size: 28, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(.white)
                                .multilineTextAlignment(.center)
                                .frame(width: 78)
                                .padding(.vertical, 3)
                                .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.10)))
                                .onChange(of: customMinutesText) { _, newValue in
                                    let filtered = String(newValue.filter(\.isNumber).prefix(3))
                                    if filtered != newValue { customMinutesText = filtered }
                                }
                                .onSubmit {
                                    applyCustomMinutes()
                                }

                            Text(":")
                                .font(.system(size: 26, weight: .bold))
                                .foregroundStyle(.white.opacity(0.6))

                            Text("00")
                                .font(.system(size: 28, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(.white.opacity(0.45))
                                .frame(width: 78)
                                .padding(.vertical, 3)
                                .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.06)))
                        }
                    } else {
                        Text(manager.formattedCountdown(at: context.date))
                            .font(.system(size: 38, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(manager.isActive ? amber : .white)
                    }
                }
                .frame(height: 46, alignment: .center)

                // Row 3: Status description
                Text(statusDescription)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.55))
                    .lineLimit(1)
                    .frame(height: 22, alignment: .center)

                // Row 4: Action buttons
                Group {
                    if isEditingCustom {
                        HStack(spacing: 10) {
                            Button {
                                withAnimation(.easeInOut(duration: 0.15)) {
                                    isEditingCustom = false
                                }
                            } label: {
                                Text("Cancel")
                                    .font(.system(size: 11.5, weight: .medium))
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 5.5)
                            }
                            .buttonStyle(HoverCapsuleButtonStyle(
                                normalBackground: Color.white.opacity(0.12),
                                hoverBackground: Color.white.opacity(0.22),
                                normalForeground: .white.opacity(0.88),
                                hoverForeground: .white
                            ))

                            Button {
                                applyCustomMinutes()
                            } label: {
                                Text("Set Time")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .padding(.horizontal, 18)
                                    .padding(.vertical, 5.5)
                            }
                            .buttonStyle(HoverCapsuleButtonStyle(
                                normalBackground: amber,
                                hoverBackground: amber.opacity(0.88),
                                normalForeground: .black,
                                hoverForeground: .black
                            ))
                        }
                    } else {
                        HStack(spacing: 14) {
                            Button {
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    manager.toggle()
                                }
                            } label: {
                                Label(
                                    manager.isActive ? "Turn Off" : "Keep Awake",
                                    systemImage: manager.isActive ? "moon.zzz.fill" : "cup.and.saucer.fill"
                                )
                                .font(.system(size: 11.5, weight: .semibold))
                                .padding(.horizontal, 18)
                                .padding(.vertical, 5.5)
                            }
                            .buttonStyle(HoverCapsuleButtonStyle(
                                normalBackground: manager.isActive ? Color.white.opacity(0.14) : amber,
                                hoverBackground: manager.isActive ? Color.white.opacity(0.24) : amber.opacity(0.88),
                                normalForeground: manager.isActive ? .white : .black,
                                hoverForeground: manager.isActive ? .white : .black
                            ))

                            Toggle("Keep display on", isOn: $manager.keepDisplayOn)
                                .toggleStyle(.switch)
                                .controlSize(.mini)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.white.opacity(0.78))
                        }
                    }
                }
                .frame(height: 32, alignment: .center)

                Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            }
        }
    }

    private var statusDescription: String {
        if isEditingCustom {
            return "Choose a custom duration (1–999 min)"
        }
        if manager.isActive {
            return manager.keepDisplayOn
                ? "Keeping Mac & display awake"
                : "Keeping system awake (display may sleep)"
        }
        if let reason = manager.autoDisabledReason {
            return reason
        }
        return "Sleep prevention is off"
    }

    private func applyCustomMinutes() {
        let clamped = max(1, min(999, Int(customMinutesText) ?? manager.selectedMinutes))
        customMinutesText = "\(clamped)"
        manager.selectMinutes(clamped)
        withAnimation(.easeInOut(duration: 0.15)) {
            isEditingCustom = false
        }
    }
}
