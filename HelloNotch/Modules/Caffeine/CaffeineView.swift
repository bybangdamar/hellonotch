import SwiftUI

private struct CaffeineAnimatedDurationText: View, Animatable {
    var seconds: Double

    var animatableData: Double {
        get { seconds }
        set { seconds = newValue }
    }

    var body: some View {
        let total = max(0, Int(seconds.rounded()))
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 {
            Text(String(format: "%d:%02d:%02d", h, m, s))
        } else {
            Text(String(format: "%02d:%02d", m, s))
        }
    }
}

struct CaffeineView: View {
    @ObservedObject var manager: CaffeineManager
    @ObservedObject var settings: AppSettings

    @State private var isEditingCustom = false
    @State private var customMinutesText = "30"
    @State private var revealProgress: CGFloat = 0

    private var amber: Color {
        settings.caffeineGlowColor.palette(darkSurface: settings.skinMode != .light).buttonFill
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
                VStack(spacing: 8) {
                    // Empty Row 1 spacer matching Timers' modeSegmentedControl height
                    Color.clear
                        .frame(height: 24)

                    VStack(alignment: .center, spacing: 6) {
                    // Row 2: Centered duration preset pills (matching Timers)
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
                            normalBackground: isSelected ? amber : Color.primary.opacity(0.08),
                            hoverBackground: isSelected ? amber.opacity(0.88) : Color.primary.opacity(0.18),
                            normalForeground: isSelected ? contrastForeground(on: amber) : .primary.opacity(0.75),
                            hoverForeground: isSelected ? contrastForeground(on: amber) : .primary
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
                        normalBackground: isCustomActive ? amber : Color.primary.opacity(0.08),
                        hoverBackground: isCustomActive ? amber.opacity(0.88) : Color.primary.opacity(0.18),
                        normalForeground: isCustomActive ? contrastForeground(on: amber) : .primary.opacity(0.75),
                        hoverForeground: isCustomActive ? contrastForeground(on: amber) : .primary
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
                                .foregroundStyle(.primary)
                                .multilineTextAlignment(.center)
                                .frame(width: 78)
                                .padding(.vertical, 3)
                                .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.10)))
                                .onChange(of: customMinutesText) { _, newValue in
                                    let filtered = String(newValue.filter(\.isNumber).prefix(3))
                                    if filtered != newValue { customMinutesText = filtered }
                                }
                                .onSubmit {
                                    applyCustomMinutes()
                                }

                            Text(":")
                                .font(.system(size: 26, weight: .bold))
                                .foregroundStyle(.primary.opacity(0.6))

                            Text("00")
                                .font(.system(size: 28, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(.primary.opacity(0.45))
                                .frame(width: 78)
                                .padding(.vertical, 3)
                                .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.06)))
                        }
                    } else if manager.isActive {
                        Text(manager.formattedCountdown(at: context.date))
                            .font(.system(size: 38, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(amber)
                    } else {
                        CaffeineAnimatedDurationText(seconds: Double(manager.selectedMinutes * 60) * Double(revealProgress))
                            .font(.system(size: 38, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.primary)
                            .animation(.easeOut(duration: 0.35), value: manager.selectedMinutes)
                    }
                }
                .frame(height: 46, alignment: .center)

                // Row 3: Status description
                Text(statusDescription)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.primary.opacity(0.55))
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
                                normalBackground: Color.primary.opacity(0.12),
                                hoverBackground: Color.primary.opacity(0.22),
                                normalForeground: .primary.opacity(0.88),
                                hoverForeground: .primary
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
                                normalForeground: contrastForeground(on: amber),
                                hoverForeground: contrastForeground(on: amber)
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
                                normalBackground: manager.isActive ? Color.primary.opacity(0.14) : amber,
                                hoverBackground: manager.isActive ? Color.primary.opacity(0.24) : amber.opacity(0.88),
                                normalForeground: manager.isActive ? .primary : contrastForeground(on: amber),
                                hoverForeground: manager.isActive ? .primary : contrastForeground(on: amber)
                            ))

                            Toggle("Keep display on", isOn: $manager.keepDisplayOn)
                                .toggleStyle(.switch)
                                .controlSize(.mini)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.primary.opacity(0.78))
                        }
                    }
                }
                .frame(height: 32, alignment: .center)

                Spacer(minLength: 0)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }
        .onAppear {
            revealProgress = 0
            withAnimation(.easeOut(duration: 0.45)) {
                revealProgress = 1
            }
        }
        .onDisappear {
            revealProgress = 0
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
