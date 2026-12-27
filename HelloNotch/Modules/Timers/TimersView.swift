import Foundation
import SwiftUI

private struct AnimatedDurationText: View, Animatable {
    var seconds: Double

    var animatableData: Double {
        get { seconds }
        set { seconds = newValue }
    }

    var body: some View {
        let total = max(0, Int(seconds.rounded()))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 {
            Text(String(format: "%02d:%02d:%02d", hours, minutes, secs))
        } else {
            Text(String(format: "%02d:%02d", minutes, secs))
        }
    }
}

struct TimersView: View {
    @ObservedObject var store: TimersStore
    @ObservedObject var settings: AppSettings

    @State private var timerMinutesText = "5"
    @State private var timerSecondsText = "00"
    @State private var isEditingTimerCustom = false
    @State private var isEditingPomodoroCustom = false
    @State private var customPomodoroMinutes = 30
    @State private var customPomodoroText = "30"
    @State private var didCopyLaps = false
    @State private var copyLapsTask: Task<Void, Never>?
    @State private var selectedBreakPromptMinutes: Int?
    @State private var isEditingBreakPromptCustom = false
    @State private var breakPromptCustomText = "10"
    @State private var revealProgress: CGFloat = 0

    var body: some View {
        VStack(spacing: 8) {
            modeSegmentedControl

            switch store.mode {
            case .pomodoro:
                pomodoroContent
            case .timer:
                customTimerContent
            case .stopwatch:
                stopwatchContent
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear {
            timerMinutesText = "\(store.customTimerMinutes)"
            timerSecondsText = String(format: "%02d", store.customTimerSeconds)
            triggerRevealAnimation()
        }
        .onDisappear {
            revealProgress = 0
        }
        .onChange(of: store.mode) { _, _ in
            triggerRevealAnimation()
        }
        .onChange(of: store.isBreakMode) { _, _ in
            triggerRevealAnimation()
        }
    }

    private func triggerRevealAnimation() {
        revealProgress = 0
        withAnimation(.easeOut(duration: 0.45)) {
            revealProgress = 1
        }
    }

    private var modeSegmentedControl: some View {
        HStack {
            Picker("Timer Mode", selection: Binding(
                get: { store.mode },
                set: { newValue in
                    guard newValue != store.mode else { return }
                    DispatchQueue.main.async {
                        store.mode = newValue
                    }
                }
            )) {
                ForEach(TimerMode.allCases) { mode in
                    Text(mode.displayName).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .controlSize(.small)
            .tint(activeModeGlow)
            .fixedSize()

            Spacer(minLength: 6)

            if store.mode == .pomodoro && settings.workModeEnabled && store.isWithinWorkModeNow {
                HStack(spacing: 5) {
                    workModeHeaderBadge
                    if settings.eyeRestEnabled {
                        eyeRestHeaderBadge
                    }
                }
            }

            topResetButton {
                switch store.mode {
                case .pomodoro:
                    isEditingPomodoroCustom = false
                    store.reset()
                case .timer:
                    isEditingTimerCustom = false
                    store.resetCountdown()
                    timerMinutesText = "\(store.customTimerMinutes)"
                    timerSecondsText = String(format: "%02d", store.customTimerSeconds)
                case .stopwatch:
                    store.resetStopwatch()
                }
            }
        }
    }

    private var pomodoroGlow: Color {
        settings.timersPomodoroGlowColor.palette(darkSurface: settings.skinMode != .light).buttonFill
    }
    private var countdownGlow: Color {
        settings.timersCountdownGlowColor.palette(darkSurface: settings.skinMode != .light).buttonFill
    }
    private var stopwatchGlow: Color {
        settings.timersStopwatchGlowColor.palette(darkSurface: settings.skinMode != .light).buttonFill
    }

    private var activeModeGlow: Color {
        switch store.mode {
        case .pomodoro:
            return pomodoroGlow
        case .timer:
            return countdownGlow
        case .stopwatch:
            return stopwatchGlow
        }
    }

    // MARK: - Pomodoro (4 Rows)

    private var pomodoroContent: some View {
        Group {
            if store.isEyeRestDue {
                eyeRestBannerView
            } else if store.isBreakPromptDue {
                let breakChoice = selectedBreakPromptMinutes ?? settings.timersBreakMinutes
                let breakTint = Color.orange
                let isCustomBreak = isEditingBreakPromptCustom || !TimersStore.breakPresetMinutes.contains(breakChoice)
                VStack(spacing: 8) {
                    Spacer(minLength: 0)

                    if !isEditingBreakPromptCustom {
                        ZStack {
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .fill(breakTint.opacity(0.16))
                                .frame(width: 34, height: 34)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                                        .strokeBorder(breakTint.opacity(0.32), lineWidth: 0.75)
                                )
                            Image(systemName: "chair.lounge")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundStyle(breakTint)
                        }

                        Text("Time to break")
                            .font(.system(size: 17, weight: .bold, design: .rounded))
                            .foregroundStyle(.primary)

                        (
                            Text("Focus complete — recharge for ")
                                .foregroundStyle(.primary.opacity(0.60))
                            + Text("\(breakChoice)m")
                                .foregroundStyle(breakTint)
                                .fontWeight(.semibold)
                            + Text(".")
                                .foregroundStyle(.primary.opacity(0.60))
                        )
                        .font(.system(size: 11.5, weight: .regular))
                    }

                    if isEditingBreakPromptCustom {
                        Spacer(minLength: 0)

                        HStack(spacing: 6) {
                            TextField("10", text: $breakPromptCustomText)
                                .textFieldStyle(.plain)
                                .font(.system(size: 28, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(.primary)
                                .multilineTextAlignment(.center)
                                .frame(width: 78)
                                .padding(.vertical, 3)
                                .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.10)))
                                .onChange(of: breakPromptCustomText) { _, newValue in
                                    let filtered = String(newValue.filter(\.isNumber).prefix(3))
                                    if filtered != newValue { breakPromptCustomText = filtered }
                                    if let val = Int(filtered), val >= 1 {
                                        selectedBreakPromptMinutes = min(999, val)
                                    }
                                }
                                .onSubmit {
                                    if let val = Int(breakPromptCustomText), val >= 1 {
                                        selectedBreakPromptMinutes = min(999, val)
                                    }
                                    isEditingBreakPromptCustom = false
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
                        .frame(height: 46, alignment: .center)

                        Text("Choose a custom duration (1–999 min)")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.primary.opacity(0.55))
                            .lineLimit(1)
                            .frame(height: 22, alignment: .center)

                        HStack(spacing: 10) {
                            secondaryButton(title: "Cancel", icon: nil) {
                                withAnimation(.easeInOut(duration: 0.15)) {
                                    isEditingBreakPromptCustom = false
                                }
                            }
                            primaryButton(title: "Set Time", icon: nil, tint: breakTint) {
                                if let val = Int(breakPromptCustomText), val >= 1 {
                                    selectedBreakPromptMinutes = min(999, val)
                                }
                                withAnimation(.easeInOut(duration: 0.15)) {
                                    isEditingBreakPromptCustom = false
                                }
                            }
                        }
                        .frame(height: 32, alignment: .center)

                        Spacer(minLength: 0)
                    } else {
                        HStack(spacing: 5) {
                            ForEach(TimersStore.breakPresetMinutes, id: \.self) { minutes in
                                let isSelected = breakChoice == minutes
                                Button {
                                    withAnimation(.easeInOut(duration: 0.14)) {
                                        selectedBreakPromptMinutes = minutes
                                    }
                                } label: {
                                    Text("\(minutes)m")
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 3.5)
                                }
                                .buttonStyle(HoverCapsuleButtonStyle(
                                    normalBackground: isSelected ? breakTint : Color.primary.opacity(0.08),
                                    hoverBackground: isSelected ? breakTint.opacity(0.88) : Color.primary.opacity(0.18),
                                    normalForeground: isSelected ? contrastForeground(on: pomodoroGlow) : .primary.opacity(0.78),
                                    hoverForeground: isSelected ? contrastForeground(on: pomodoroGlow) : .primary
                                ))
                            }

                            Button {
                                withAnimation(.easeInOut(duration: 0.14)) {
                                    breakPromptCustomText = "\(breakChoice)"
                                    isEditingBreakPromptCustom = true
                                }
                            } label: {
                                Text(isCustomBreak ? "\(breakChoice)m" : "Custom")
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 3.5)
                            }
                            .buttonStyle(HoverCapsuleButtonStyle(
                                normalBackground: isCustomBreak ? breakTint : Color.primary.opacity(0.08),
                                hoverBackground: isCustomBreak ? breakTint.opacity(0.88) : Color.primary.opacity(0.18),
                                normalForeground: isCustomBreak ? contrastForeground(on: pomodoroGlow) : .primary.opacity(0.78),
                                hoverForeground: isCustomBreak ? contrastForeground(on: pomodoroGlow) : .primary
                            ))
                        }
                    }

                    if !isEditingBreakPromptCustom {
                        HStack(spacing: 8) {
                            Button {
                                store.startBreakFromBanner(minutes: breakChoice)
                                selectedBreakPromptMinutes = nil
                                isEditingBreakPromptCustom = false
                            } label: {
                                Text("Start Break")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .padding(.horizontal, 18)
                                    .padding(.vertical, 5.5)
                            }
                            .buttonStyle(HoverCapsuleButtonStyle(
                                normalBackground: breakTint,
                                hoverBackground: breakTint.opacity(0.86),
                                normalForeground: .white,
                                hoverForeground: .white
                            ))

                            Button {
                                selectedBreakPromptMinutes = nil
                                isEditingBreakPromptCustom = false
                                store.dismissBreakPrompt()
                            } label: {
                                Text("Dismiss")
                                    .font(.system(size: 11.5, weight: .medium))
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 5.5)
                            }
                            .buttonStyle(HoverCapsuleButtonStyle(
                                normalBackground: Color.primary.opacity(0.10),
                                hoverBackground: Color.primary.opacity(0.20),
                                normalForeground: .primary.opacity(0.85),
                                hoverForeground: .primary
                            ))
                        }
                    }

                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                VStack(alignment: .center, spacing: 6) {
                    // Row 1: Centered presets (Work or Break depending on mode) + Custom
                    let activePresets = store.isBreakMode ? TimersStore.breakPresetMinutes : TimersStore.quickPresetMinutes
                    HStack(spacing: 4) {
                ForEach(activePresets, id: \.self) { minutes in
                    let isSelected = !isEditingPomodoroCustom && store.selectedMinutes == minutes
                    Button {
                        withAnimation(.easeInOut(duration: 0.15)) {
                            isEditingPomodoroCustom = false
                            if store.isBreakMode {
                                store.selectBreakMinutes(minutes)
                            } else {
                                store.selectMinutes(minutes)
                            }
                        }
                    } label: {
                        Text("\(minutes)m")
                            .font(.system(size: 10.5, weight: .semibold))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 3.5)
                    }
                    .buttonStyle(HoverCapsuleButtonStyle(
                        normalBackground: isSelected ? pomodoroGlow : Color.primary.opacity(0.08),
                        hoverBackground: isSelected ? pomodoroGlow.opacity(0.88) : Color.primary.opacity(0.18),
                        normalForeground: isSelected ? contrastForeground(on: pomodoroGlow) : .primary.opacity(0.78),
                        hoverForeground: isSelected ? contrastForeground(on: pomodoroGlow) : .primary
                    ))
                }

                let isCustomActive = isEditingPomodoroCustom || !activePresets.contains(store.selectedMinutes)
                Button {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        if isEditingPomodoroCustom {
                            isEditingPomodoroCustom = false
                        } else {
                            customPomodoroMinutes = store.selectedMinutes
                            customPomodoroText = "\(store.selectedMinutes)"
                            isEditingPomodoroCustom = true
                        }
                    }
                } label: {
                    Text(!isEditingPomodoroCustom && isCustomActive ? "\(store.selectedMinutes)m" : "Custom")
                        .font(.system(size: 10.5, weight: .semibold))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3.5)
                }
                .buttonStyle(HoverCapsuleButtonStyle(
                    normalBackground: isCustomActive ? pomodoroGlow : Color.primary.opacity(0.08),
                    hoverBackground: isCustomActive ? pomodoroGlow.opacity(0.88) : Color.primary.opacity(0.18),
                    normalForeground: isCustomActive ? contrastForeground(on: pomodoroGlow) : .primary.opacity(0.78),
                    hoverForeground: isCustomActive ? contrastForeground(on: pomodoroGlow) : .primary
                ))
            }
            .frame(maxWidth: .infinity, alignment: .center)
            .frame(height: 26, alignment: .center)

            Spacer(minLength: 0)

            // Row 2: Timer display (or inline Custom editor matching Timer reference)
            Group {
                if isEditingPomodoroCustom {
                    HStack(spacing: 6) {
                        TextField("30", text: $customPomodoroText)
                            .textFieldStyle(.plain)
                            .font(.system(size: 28, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.primary)
                            .multilineTextAlignment(.center)
                            .frame(width: 78)
                            .padding(.vertical, 3)
                            .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.10)))
                            .onChange(of: customPomodoroText) { _, newValue in
                                let filtered = String(newValue.filter(\.isNumber).prefix(3))
                                if filtered != newValue { customPomodoroText = filtered }
                                if let val = Int(filtered) {
                                    customPomodoroMinutes = max(1, min(999, val))
                                }
                            }
                            .onSubmit {
                                applyCustomPomodoroMinutes()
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
                } else {
                    let targetSeconds = store.isRunning ? store.remainingSeconds : store.remainingSeconds * Double(revealProgress)
                    AnimatedDurationText(seconds: targetSeconds)
                        .font(.system(size: 38, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                        .animation(store.isRunning ? nil : .easeOut(duration: 0.35), value: store.remainingSeconds)
                }
            }
            .frame(height: 46, alignment: .center)

            // Row 3: Description based on timer state
            Text(pomodoroDescription)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.primary.opacity(0.55))
                .lineLimit(1)
                .frame(height: 22, alignment: .center)

            // Row 4: Primary action buttons
            Group {
                if isEditingPomodoroCustom {
                    HStack(spacing: 10) {
                        secondaryButton(title: "Cancel", icon: nil) {
                            withAnimation(.easeInOut(duration: 0.15)) {
                                isEditingPomodoroCustom = false
                            }
                        }
                        primaryButton(title: "Set Time", icon: nil, tint: pomodoroGlow) {
                            applyCustomPomodoroMinutes()
                        }
                    }
                } else {
                    HStack(spacing: 10) {
                        primaryButton(
                            title: store.isRunning ? "Pause" : "Start",
                            icon: store.isRunning ? "pause.fill" : "play.fill",
                            tint: pomodoroGlow
                        ) {
                            store.startOrPause()
                        }

                        if store.isRunning || (store.remainingSeconds < Double(store.selectedMinutes * 60) && store.remainingSeconds > 0) {
                            secondaryButton(title: "Stop", icon: "stop.fill") {
                                store.reset()
                            }
                        }

                        Button {
                            withAnimation(.easeInOut(duration: 0.15)) {
                                isEditingPomodoroCustom = false
                                store.toggleBreakMode()
                            }
                        } label: {
                            Label(store.isBreakMode ? "Break" : "Focus", systemImage: store.isBreakMode ? "chair.lounge.fill" : "flame.fill")
                                .font(.system(size: 11.5, weight: .medium))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 5.5)
                        }
                        .buttonStyle(HoverCapsuleButtonStyle(
                            normalBackground: Color.primary.opacity(store.isBreakMode ? 0.18 : 0.12),
                            hoverBackground: Color.primary.opacity(0.24),
                            normalForeground: store.isBreakMode ? .orange : .primary.opacity(0.88),
                            hoverForeground: store.isBreakMode ? .orange : .primary
                        ))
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

    private var eyeRestBannerView: some View {
        let palette = settings.eyeRestGlowColor.palette(darkSurface: settings.skinMode != .light)
        let tint = palette.accent
        return VStack(spacing: 8) {
            Spacer(minLength: 0)

            ZStack {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(tint.opacity(0.16))
                    .frame(width: 34, height: 34)
                    .overlay(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .strokeBorder(tint.opacity(0.32), lineWidth: 0.75)
                    )
                Image(systemName: "eye.fill")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(tint)
            }

            Text("Look 20 ft away")
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundStyle(.primary)

            Text(store.formattedEyeRestCountdown)
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(tint)

            HStack(spacing: 8) {
                Button {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        store.completeEyeRest()
                    }
                } label: {
                    Text("Done")
                        .font(.system(size: 11.5, weight: .semibold))
                        .padding(.horizontal, 18)
                        .padding(.vertical, 5.5)
                        .overlay(
                            Capsule()
                                .strokeBorder(palette.buttonBorder, lineWidth: palette.buttonBorder == .clear ? 0 : 0.75)
                        )
                }
                .buttonStyle(HoverCapsuleButtonStyle(
                    normalBackground: palette.buttonFill,
                    hoverBackground: palette.buttonFill.opacity(0.86),
                    normalForeground: palette.buttonForeground,
                    hoverForeground: palette.buttonForeground
                ))

                Button {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        store.skipEyeRest()
                    }
                } label: {
                    Text("Skip (+\(settings.eyeRestIntervalMinutes)m)")
                        .font(.system(size: 11.5, weight: .medium))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 5.5)
                }
                .buttonStyle(HoverCapsuleButtonStyle(
                    normalBackground: Color.primary.opacity(0.10),
                    hoverBackground: Color.primary.opacity(0.20),
                    normalForeground: .primary.opacity(0.85),
                    hoverForeground: .primary
                ))
            }

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var workModeHeaderBadge: some View {
        let isInWork = store.isWithinWorkModeNow
        let isLunch = store.isOnLunchBreakNow
        let tint: Color = isLunch ? .orange : pomodoroGlow
        let isActive = isInWork && !isLunch
        let label: String = {
            if !isInWork { return "Off Hours" }
            if isLunch { return "Lunch Break" }
            return "Work"
        }()

        return Text(label)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle((isActive || isLunch) ? Color.primary.opacity(0.86) : Color.primary.opacity(0.48))
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.vertical, 3.5)
            .background(
                Capsule()
                    .fill((isActive || isLunch) ? tint.opacity(0.14) : Color.primary.opacity(0.07))
            )
            .overlay(
                Capsule()
                    .strokeBorder((isActive || isLunch) ? tint.opacity(0.28) : Color.primary.opacity(0.09), lineWidth: 0.5)
            )
    }

    private var eyeRestHeaderBadge: some View {
        let isLunch = store.isOnLunchBreakNow
        let isPaused = !store.isWithinWorkModeNow || isLunch || store.isEyeRestPausedForBreak
        let tint = pomodoroGlow
        let text = isPaused ? "Eye Rest Paused" : "Eye Rest"

        return Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(isPaused ? Color.primary.opacity(0.48) : Color.primary.opacity(0.86))
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.vertical, 3.5)
            .background(
                Capsule()
                    .fill(isPaused ? Color.primary.opacity(0.07) : tint.opacity(0.14))
            )
            .overlay(
                Capsule()
                    .strokeBorder(isPaused ? Color.primary.opacity(0.09) : tint.opacity(0.28), lineWidth: 0.5)
            )
    }

    private var pomodoroDescription: String {
        if isEditingPomodoroCustom {
            return "Choose a custom duration (1–999 min)"
        }
        if store.isRunning {
            return store.isBreakMode ? "Break in progress — relax and recharge" : "Focus session in progress"
        }
        if store.remainingSeconds < Double(store.selectedMinutes * 60) && store.remainingSeconds > 0 {
            return "Paused — \(store.formattedRemaining) remaining"
        }
        return store.isBreakMode
            ? "\(store.selectedMinutes)m break session ready"
            : "\(store.selectedMinutes)m focus session ready"
    }

    private func applyCustomPomodoroMinutes() {
        let clamped = max(1, min(999, Int(customPomodoroText) ?? customPomodoroMinutes))
        customPomodoroMinutes = clamped
        customPomodoroText = "\(clamped)"
        if store.isBreakMode {
            store.selectBreakMinutes(clamped)
        } else {
            store.selectMinutes(clamped)
        }
        withAnimation(.easeInOut(duration: 0.15)) {
            isEditingPomodoroCustom = false
        }
    }

    // MARK: - Timer (4 Rows, Milliseconds)

    private var customTimerContent: some View {
        Group {
            if store.isCountdownComplete {
                NotchCompletionView(
                    icon: "timer",
                    tint: countdownGlow,
                    title: "Timer Done",
                    subtitlePrefix: "Countdown complete — reached ",
                    subtitleHighlight: "00:00",
                    subtitleSuffix: ".",
                    primaryTitle: "Restart",
                    primaryAction: {
                        store.resetCountdown()
                        store.startOrPauseCountdown()
                    },
                    dismissAction: {
                        store.resetCountdown()
                    }
                )
            } else {
                VStack(alignment: .center, spacing: 6) {
                    // Row 1: Centered 1m-Custom presets
                    HStack(spacing: 4) {
                ForEach([1, 5, 10, 15], id: \.self) { mins in
                    let isSelected = !isEditingTimerCustom && !store.isCountdownStarted && store.customTimerMinutes == mins && store.customTimerSeconds == 0
                    Button {
                        isEditingTimerCustom = false
                        timerMinutesText = "\(mins)"
                        timerSecondsText = "00"
                        store.applyCustomCountdown(minutes: mins, seconds: 0)
                    } label: {
                        Text("\(mins)m")
                            .font(.system(size: 10.5, weight: .semibold))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 3.5)
                    }
                    .buttonStyle(HoverCapsuleButtonStyle(
                        normalBackground: isSelected ? countdownGlow : Color.primary.opacity(0.08),
                        hoverBackground: isSelected ? countdownGlow.opacity(0.88) : Color.primary.opacity(0.18),
                        normalForeground: isSelected ? contrastForeground(on: countdownGlow) : .primary.opacity(0.78),
                        hoverForeground: isSelected ? contrastForeground(on: countdownGlow) : .primary
                    ))
                }

                let isCustomActive = isEditingTimerCustom || (![1, 5, 10, 15].contains(store.customTimerMinutes) || store.customTimerSeconds != 0)
                Button {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        if store.isCountdownRunning {
                            store.startOrPauseCountdown()
                        }
                        isEditingTimerCustom.toggle()
                    }
                } label: {
                    Text("Custom")
                        .font(.system(size: 10.5, weight: .semibold))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3.5)
                }
                .buttonStyle(HoverCapsuleButtonStyle(
                    normalBackground: isCustomActive ? countdownGlow : Color.primary.opacity(0.08),
                    hoverBackground: isCustomActive ? countdownGlow.opacity(0.88) : Color.primary.opacity(0.18),
                    normalForeground: isCustomActive ? contrastForeground(on: countdownGlow) : .primary.opacity(0.78),
                    hoverForeground: isCustomActive ? contrastForeground(on: countdownGlow) : .primary
                ))
            }
            .frame(maxWidth: .infinity, alignment: .center)
            .frame(height: 26, alignment: .center)

            Spacer(minLength: 0)

            // Row 2: Timer with milliseconds (or inline min:sec custom input)
            Group {
                if isEditingTimerCustom {
                    HStack(spacing: 6) {
                        TextField("5", text: $timerMinutesText)
                            .textFieldStyle(.plain)
                            .font(.system(size: 28, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.primary)
                            .multilineTextAlignment(.center)
                            .frame(width: 78)
                            .padding(.vertical, 3)
                            .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.10)))
                            .onChange(of: timerMinutesText) { _, newValue in
                                let filtered = String(newValue.filter(\.isNumber).prefix(3))
                                if filtered != newValue { timerMinutesText = filtered }
                                syncCustomTimerFromFields()
                            }

                        Text(":")
                            .font(.system(size: 26, weight: .bold))
                            .foregroundStyle(.primary.opacity(0.6))

                        TextField("00", text: $timerSecondsText)
                            .textFieldStyle(.plain)
                            .font(.system(size: 28, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.primary)
                            .multilineTextAlignment(.center)
                            .frame(width: 78)
                            .padding(.vertical, 3)
                            .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.10)))
                            .onChange(of: timerSecondsText) { _, newValue in
                                let filtered = String(newValue.filter(\.isNumber).prefix(2))
                                if filtered != newValue { timerSecondsText = filtered }
                                syncCustomTimerFromFields()
                            }
                    }
                } else if store.isCountdownRunning {
                    TimelineView(.periodic(from: .now, by: 0.05)) { context in
                        Text(store.formattedCountdownMS(at: context.date))
                            .font(.system(size: 36, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.primary)
                    }
                } else if store.isCountdownStarted {
                    Text(store.formattedCountdownMS(at: Date()))
                        .font(.system(size: 36, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                } else {
                    AnimatedDurationText(seconds: store.countdownRemaining * Double(revealProgress))
                        .font(.system(size: 36, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                        .animation(.easeOut(duration: 0.35), value: store.countdownRemaining)
                }
            }
            .frame(height: 46, alignment: .center)

            // Row 3: Description based on timer state
            Text(timerDescription)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.primary.opacity(0.55))
                .lineLimit(1)
                .frame(height: 22, alignment: .center)

            // Row 4: Start -> Pause & Stop
            HStack(spacing: 10) {
                if isEditingTimerCustom {
                    secondaryButton(title: "Cancel", icon: nil) {
                        isEditingTimerCustom = false
                    }
                    primaryButton(title: "Set Time", icon: nil, tint: countdownGlow) {
                        syncCustomTimerFromFields()
                        isEditingTimerCustom = false
                    }
                } else if store.isCountdownStarted {
                    primaryButton(
                        title: store.isCountdownRunning ? "Pause" : "Resume",
                        icon: store.isCountdownRunning ? "pause.fill" : "play.fill",
                        tint: countdownGlow
                    ) {
                        store.startOrPauseCountdown()
                    }
                    secondaryButton(title: "Stop", icon: "stop.fill") {
                        store.stopCountdown()
                    }
                } else {
                    primaryButton(title: "Start", icon: "play.fill", tint: countdownGlow) {
                        syncCustomTimerFromFields()
                        store.startOrPauseCountdown()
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

    private var timerDescription: String {
        if isEditingTimerCustom {
            return "Enter custom minutes and seconds"
        }
        if store.isCountdownRunning {
            return "Countdown running..."
        }
        if store.isCountdownStarted {
            return "Paused — resume or stop timer"
        }
        if store.customTimerSeconds > 0 {
            return "\(store.customTimerMinutes)m \(store.customTimerSeconds)s countdown ready"
        }
        return "\(store.customTimerMinutes)m countdown ready"
    }

    // MARK: - Stopwatch (Left Main + Conditional Right Laps Sidebar)

    private var stopwatchContent: some View {
        HStack(spacing: 12) {
            VStack(alignment: .center, spacing: 6) {
                // Row 1: Reserved spacer to keep vertical symmetry with Pomodoro & Timer
                Color.clear
                    .frame(height: 26)

                Spacer(minLength: 0)

                // Row 2: Stopwatch with milliseconds
                Group {
                    if store.isStopwatchRunning {
                        TimelineView(.periodic(from: .now, by: 0.05)) { context in
                            Text(store.formattedStopwatchMS(at: context.date))
                                .font(.system(size: 36, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(.primary)
                        }
                    } else {
                        Text(store.isStopwatchStarted ? store.formattedStopwatchMS(at: Date()) : TimersStore.formatMMSS(store.stopwatchElapsed))
                            .font(.system(size: 36, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.primary)
                    }
                }
                .frame(height: 46, alignment: .center)

                // Row 3: Description text
                Text(stopwatchDescription)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.primary.opacity(0.50))
                    .lineLimit(1)
                    .frame(height: 22, alignment: .center)

                // Row 4: Start -> Pause, Lap, Stop
                HStack(spacing: 10) {
                    if store.isStopwatchStarted {
                        primaryButton(
                            title: store.isStopwatchRunning ? "Pause" : "Resume",
                            icon: store.isStopwatchRunning ? "pause.fill" : "play.fill",
                            tint: stopwatchGlow
                        ) {
                            store.startOrPauseStopwatch()
                        }
                        secondaryButton(title: "Stop", icon: "stop.fill") {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                                store.stopStopwatch()
                            }
                        }
                        if store.isStopwatchRunning {
                            secondaryButton(title: "Lap", icon: "flag.fill") {
                                withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                                    store.recordLap()
                                }
                            }
                        }
                    } else {
                        primaryButton(title: "Start", icon: "play.fill", tint: stopwatchGlow) {
                            store.startOrPauseStopwatch()
                        }
                    }
                }
                .frame(height: 32, alignment: .center)

                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)

            if !store.laps.isEmpty {
                stopwatchLapsSidebar
                    .frame(width: 170)
                    .frame(maxHeight: .infinity)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.28, dampingFraction: 0.85), value: store.laps.isEmpty)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }

    private var stopwatchDescription: String {
        if store.isStopwatchRunning {
            return store.laps.isEmpty ? "Tap Lap to record a split" : "Stopwatch running..."
        }
        if store.isStopwatchStarted {
            return "Stopwatch paused"
        }
        return "Ready to start stopwatch"
    }

    private var stopwatchLapsSidebar: some View {
        let sortedLaps = store.laps.sorted { $0.index > $1.index }

        return VStack(spacing: 8) {
            HStack(spacing: 6) {
                Text("LAPS")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(0.8)
                    .foregroundStyle(.primary.opacity(0.55))
                Text("\(store.laps.count)")
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.primary.opacity(0.45))
                Spacer()
                Button {
                    guard store.copyLapsToPasteboard() else { return }
                    withAnimation(.easeInOut(duration: 0.15)) {
                        didCopyLaps = true
                    }
                    copyLapsTask?.cancel()
                    copyLapsTask = Task {
                        try? await Task.sleep(for: .seconds(2.0))
                        guard !Task.isCancelled else { return }
                        await MainActor.run {
                            withAnimation(.easeInOut(duration: 0.15)) {
                                didCopyLaps = false
                            }
                        }
                    }
                } label: {
                    Image(systemName: didCopyLaps ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(didCopyLaps ? Color.green : Color.primary.opacity(0.82))
                        .frame(width: 22, height: 22)
                }
                .buttonStyle(HoverCircleIconButtonStyle(
                    normalBackground: didCopyLaps ? Color.green.opacity(0.22) : Color.primary.opacity(0.10),
                    hoverBackground: didCopyLaps ? Color.green.opacity(0.28) : Color.primary.opacity(0.20)
                ))
                .help(didCopyLaps ? "Copied!" : "Copy all recorded laps to clipboard")
            }
            .padding(.horizontal, 2)

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 5) {
                    ForEach(sortedLaps) { lap in
                        HStack {
                            Text("L\(lap.index)")
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .foregroundStyle(stopwatchGlow)
                            Spacer()
                            Text(TimersStore.formatMMSSms(lap.elapsed))
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.primary.opacity(0.92))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.primary.opacity(0.055))
                        )
                    }
                }
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.primary.opacity(0.04))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
                )
        )
    }

    // MARK: - Shared Button Helpers

    private func topResetButton(action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label("Reset", systemImage: "arrow.counterclockwise")
                .font(.system(size: 10.5, weight: .medium))
                .padding(.horizontal, 9)
                .padding(.vertical, 3.5)
        }
        .buttonStyle(HoverCapsuleButtonStyle(
            normalBackground: Color.primary.opacity(0.08),
            hoverBackground: Color.primary.opacity(0.20),
            normalForeground: .primary.opacity(0.82),
            hoverForeground: .primary
        ))
    }

    private func primaryButton(title: String, icon: String?, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Group {
                if let icon {
                    Label(title, systemImage: icon)
                } else {
                    Text(title)
                }
            }
            .font(.system(size: 11.5, weight: .semibold))
            .padding(.horizontal, 18)
            .padding(.vertical, 5.5)
        }
        .buttonStyle(HoverCapsuleButtonStyle(
            normalBackground: tint,
            hoverBackground: tint.opacity(0.86),
            normalForeground: contrastForeground(on: tint),
            hoverForeground: contrastForeground(on: tint)
        ))
    }

    private func secondaryButton(title: String, icon: String?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Group {
                if let icon {
                    Label(title, systemImage: icon)
                } else {
                    Text(title)
                }
            }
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
    }

    private func syncCustomTimerFromFields() {
        let mins = Int(timerMinutesText) ?? 0
        let secs = min(59, Int(timerSecondsText) ?? 0)
        store.applyCustomCountdown(minutes: mins, seconds: secs)
    }
}
