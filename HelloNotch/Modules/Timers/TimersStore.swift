import AppKit
import Combine
import Foundation
import UserNotifications

enum TimerMode: String, CaseIterable, Identifiable, Sendable {
    case pomodoro
    case timer
    case stopwatch

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .pomodoro:
            return "Pomodoro"
        case .timer:
            return "Timer"
        case .stopwatch:
            return "Stopwatch"
        }
    }
}

struct StopwatchLap: Identifiable, Equatable, Sendable {
    let id: UUID
    let index: Int
    let elapsed: TimeInterval
    let split: TimeInterval
}

final class TimersStore: ObservableObject {
    static let quickPresetMinutes: [Int] = [25, 30, 45, 60]
    static let breakPresetMinutes: [Int] = [5, 10, 15, 20]

    @Published var mode: TimerMode = .pomodoro

    // Pomodoro state
    @Published private(set) var isRunning = false
    @Published private(set) var isBreakMode = false
    @Published private(set) var isBreakPromptDue = false
    @Published private(set) var selectedMinutes: Int
    @Published private(set) var remainingSeconds: TimeInterval

    // One-shot custom countdown timer state
    @Published var customTimerMinutes: Int = 5
    @Published var customTimerSeconds: Int = 0
    @Published private(set) var isCountdownRunning = false
    @Published private(set) var isCountdownStarted = false
    @Published private(set) var isCountdownComplete = false
    @Published private(set) var countdownRemaining: TimeInterval = 300
    private var countdownTotal: TimeInterval = 300
    private var countdownTargetEnd: Date?

    // Stopwatch state (computed via Date().timeIntervalSince(startTime))
    @Published private(set) var isStopwatchRunning = false
    @Published private(set) var isStopwatchStarted = false
    @Published private(set) var stopwatchElapsed: TimeInterval = 0
    @Published private(set) var laps: [StopwatchLap] = []
    private var stopwatchStartTime: Date?
    private var stopwatchAccumulated: TimeInterval = 0

    private let settings: AppSettings
    private var targetEndTime: Date?
    private var tickTimer: Timer?

    init(settings: AppSettings = .shared) {
        self.settings = settings
        let initial = max(1, settings.timersDefaultMinutes)
        self.selectedMinutes = initial
        self.remainingSeconds = TimeInterval(initial * 60)
    }

    deinit {
        tickTimer?.invalidate()
    }

    var isAnyTimerRunning: Bool {
        isRunning || isCountdownRunning || isStopwatchRunning
    }

    var formattedRemaining: String {
        Self.formatMMSS(remainingSeconds)
    }

    var formattedCountdownRemaining: String {
        Self.formatMMSS(countdownRemaining)
    }

    func formattedCountdownMS(at now: Date) -> String {
        let value: TimeInterval
        if isCountdownRunning, let countdownTargetEnd {
            value = max(0, countdownTargetEnd.timeIntervalSince(now))
        } else {
            value = max(0, countdownRemaining)
        }
        return Self.formatMMSSms(value)
    }

    var formattedStopwatch: String {
        Self.formatStopwatch(stopwatchElapsed)
    }

    func formattedStopwatchMS(at now: Date) -> String {
        let value: TimeInterval
        if isStopwatchRunning, let stopwatchStartTime {
            value = stopwatchAccumulated + max(0, now.timeIntervalSince(stopwatchStartTime))
        } else {
            value = stopwatchElapsed
        }
        return Self.formatMMSSms(value)
    }

    var collapsedDisplayText: String? {
        guard settings.enableTimers, settings.timersShowCollapsedCountdown else { return nil }
        if isRunning {
            return formattedRemaining
        }
        if isCountdownRunning {
            return formattedCountdownRemaining
        }
        if isStopwatchRunning {
            return Self.formatMMSS(stopwatchElapsed)
        }
        return nil
    }

    var progress: Double {
        let total = max(1, Double(selectedMinutes * 60))
        return max(0, min(1, 1.0 - (remainingSeconds / total)))
    }

    var countdownProgress: Double {
        let total = max(1, countdownTotal)
        return max(0, min(1, 1.0 - (countdownRemaining / total)))
    }

    // MARK: - Pomodoro

    func selectMinutes(_ minutes: Int) {
        pausePomodoro()
        isBreakMode = false
        isBreakPromptDue = false
        selectedMinutes = max(1, minutes)
        remainingSeconds = TimeInterval(selectedMinutes * 60)
    }

    func selectBreakMinutes(_ minutes: Int) {
        pausePomodoro()
        isBreakMode = true
        isBreakPromptDue = false
        selectedMinutes = max(1, minutes)
        remainingSeconds = TimeInterval(selectedMinutes * 60)
    }

    func toggleBreakMode() {
        pausePomodoro()
        isBreakPromptDue = false
        isBreakMode.toggle()
        selectedMinutes = max(1, isBreakMode ? settings.timersBreakMinutes : settings.timersDefaultMinutes)
        remainingSeconds = TimeInterval(selectedMinutes * 60)
    }

    func startBreakFromBanner(minutes: Int? = nil) {
        isBreakPromptDue = false
        isBreakMode = true
        selectedMinutes = max(1, minutes ?? settings.timersBreakMinutes)
        remainingSeconds = TimeInterval(selectedMinutes * 60)
        startPomodoro()
    }

    func dismissBreakPrompt() {
        isBreakPromptDue = false
    }

    func dismissCountdownComplete() {
        isCountdownComplete = false
    }

    func startOrPause() {
        if isRunning {
            pausePomodoro()
        } else {
            startPomodoro()
        }
    }

    func reset() {
        pausePomodoro()
        isBreakPromptDue = false
        remainingSeconds = TimeInterval(selectedMinutes * 60)
    }

    private func startPomodoro() {
        isBreakPromptDue = false
        if remainingSeconds <= 0 {
            remainingSeconds = TimeInterval(selectedMinutes * 60)
        }
        if settings.timersNotificationAlert {
            requestNotificationAuthorizationIfNeeded()
        }
        targetEndTime = Date().addingTimeInterval(remainingSeconds)
        isRunning = true
        ensureTickTimerRunning()
    }

    private func pausePomodoro() {
        if let targetEndTime {
            remainingSeconds = max(0, targetEndTime.timeIntervalSinceNow)
        }
        targetEndTime = nil
        isRunning = false
        stopTickTimerIfIdle()
    }

    // MARK: - One-Shot Custom Timer

    func applyCustomCountdown(minutes: Int, seconds: Int) {
        pauseCountdown()
        isCountdownStarted = false
        isCountdownComplete = false
        let clampedMin = max(0, min(999, minutes))
        let clampedSec = max(0, min(59, seconds))
        customTimerMinutes = clampedMin
        customTimerSeconds = clampedSec
        let total = max(1, TimeInterval(clampedMin * 60 + clampedSec))
        countdownTotal = total
        countdownRemaining = total
    }

    func startOrPauseCountdown() {
        if isCountdownRunning {
            pauseCountdown()
        } else {
            startCountdown()
        }
    }

    func stopCountdown() {
        pauseCountdown()
        isCountdownStarted = false
        isCountdownComplete = false
        countdownRemaining = countdownTotal
    }

    func resetCountdown() {
        pauseCountdown()
        isCountdownStarted = false
        isCountdownComplete = false
        countdownRemaining = countdownTotal
    }

    private func startCountdown() {
        isCountdownComplete = false
        if countdownRemaining <= 0 {
            let total = max(1, TimeInterval(customTimerMinutes * 60 + customTimerSeconds))
            countdownTotal = total
            countdownRemaining = total
        }
        if settings.timersNotificationAlert {
            requestNotificationAuthorizationIfNeeded()
        }
        isCountdownStarted = true
        countdownTargetEnd = Date().addingTimeInterval(countdownRemaining)
        isCountdownRunning = true
        ensureTickTimerRunning()
    }

    private func pauseCountdown() {
        if let countdownTargetEnd {
            countdownRemaining = max(0, countdownTargetEnd.timeIntervalSinceNow)
        }
        countdownTargetEnd = nil
        isCountdownRunning = false
        stopTickTimerIfIdle()
    }

    // MARK: - Stopwatch

    func startOrPauseStopwatch() {
        if isStopwatchRunning {
            pauseStopwatch()
        } else {
            startStopwatch()
        }
    }

    func stopStopwatch() {
        pauseStopwatch()
        isStopwatchStarted = false
        stopwatchAccumulated = 0
        stopwatchElapsed = 0
        laps.removeAll()
    }

    func resetStopwatch() {
        pauseStopwatch()
        isStopwatchStarted = false
        stopwatchAccumulated = 0
        stopwatchElapsed = 0
        laps.removeAll()
    }

    func recordLap() {
        guard isStopwatchRunning || stopwatchElapsed > 0 else { return }
        let current = isStopwatchRunning ? currentStopwatchValue() : stopwatchElapsed
        let previousTotal = laps.first?.elapsed ?? 0
        let lap = StopwatchLap(
            id: UUID(),
            index: laps.count + 1,
            elapsed: current,
            split: max(0, current - previousTotal)
        )
        laps.insert(lap, at: 0)
    }

    @discardableResult
    func copyLapsToPasteboard() -> Bool {
        guard !laps.isEmpty else { return false }
        let ascending = laps.sorted { $0.index < $1.index }
        var lines: [String] = ["Stopwatch Laps"]
        for lap in ascending {
            let totalText = Self.formatMMSSms(lap.elapsed)
            let splitText = Self.formatMMSSms(lap.split)
            lines.append("Lap \(lap.index): \(totalText) (+\(splitText))")
        }
        if let last = ascending.last {
            lines.append("Total: \(Self.formatMMSSms(last.elapsed))")
        }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(lines.joined(separator: "\n"), forType: .string)
        return true
    }

    private func startStopwatch() {
        isStopwatchStarted = true
        stopwatchStartTime = Date()
        isStopwatchRunning = true
        ensureTickTimerRunning()
    }

    private func pauseStopwatch() {
        if let stopwatchStartTime {
            stopwatchAccumulated += Date().timeIntervalSince(stopwatchStartTime)
        }
        stopwatchStartTime = nil
        stopwatchElapsed = stopwatchAccumulated
        isStopwatchRunning = false
        stopTickTimerIfIdle()
    }

    private func currentStopwatchValue() -> TimeInterval {
        guard let stopwatchStartTime else { return stopwatchAccumulated }
        return stopwatchAccumulated + max(0, Date().timeIntervalSince(stopwatchStartTime))
    }

    // MARK: - Shared Low-CPU Timer

    func stopTimer() {
        pausePomodoro()
        pauseCountdown()
        pauseStopwatch()
    }

    private func ensureTickTimerRunning() {
        guard tickTimer == nil else { return }
        let timer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.tick()
            }
        }
        timer.tolerance = 0.15
        RunLoop.main.add(timer, forMode: .common)
        tickTimer = timer
    }

    private func stopTickTimerIfIdle() {
        if !isAnyTimerRunning {
            tickTimer?.invalidate()
            tickTimer = nil
        }
    }

    private func tick() {
        if isRunning, let targetEndTime {
            let remaining = targetEndTime.timeIntervalSinceNow
            if remaining <= 0 {
                let wasBreakMode = isBreakMode
                remainingSeconds = 0
                pausePomodoro()
                if wasBreakMode {
                    isBreakMode = false
                    selectedMinutes = max(1, settings.timersDefaultMinutes)
                    remainingSeconds = TimeInterval(selectedMinutes * 60)
                } else {
                    isBreakPromptDue = true
                }
                sendCompletionNotification(
                    title: wasBreakMode ? "Break Complete" : "Time to Break",
                    body: wasBreakMode
                        ? "Ready to start your next Pomodoro session."
                        : "Great work! Take a short break."
                )
            } else {
                remainingSeconds = remaining
            }
        }

        if isCountdownRunning, let countdownTargetEnd {
            let remaining = countdownTargetEnd.timeIntervalSinceNow
            if remaining <= 0 {
                countdownRemaining = 0
                pauseCountdown()
                isCountdownStarted = false
                isCountdownComplete = true
                sendCompletionNotification(
                    title: "Timer Complete",
                    body: "Your countdown timer has finished."
                )
            } else {
                countdownRemaining = remaining
            }
        }

        if isStopwatchRunning {
            stopwatchElapsed = currentStopwatchValue()
        }
    }

    // MARK: - Notifications

    private func requestNotificationAuthorizationIfNeeded() {
        guard Bundle.main.bundleURL.pathExtension == "app" else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    private func sendCompletionNotification(title: String, body: String) {
        if settings.timersNotificationSound {
            NSSound(named: "Glass")?.play()
        }

        guard settings.timersNotificationAlert,
              Bundle.main.bundleURL.pathExtension == "app" else { return }

        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        if settings.timersNotificationSound {
            content.sound = .default
        }

        let request = UNNotificationRequest(
            identifier: "id.hello.notch.timers.\(UUID().uuidString)",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request) { _ in }
    }

    // MARK: - Formatting

    static func formatMMSS(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(ceil(seconds)))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%02d:%02d", minutes, secs)
    }

    static func formatStopwatch(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(floor(seconds)))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%02d:%02d", minutes, secs)
    }

    static func formatMMSSms(_ seconds: TimeInterval) -> String {
        let clamped = max(0, seconds)
        let totalHundredths = Int((clamped * 100).rounded(.down))
        let hundredths = totalHundredths % 100
        let totalSeconds = totalHundredths / 100
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let secs = totalSeconds % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d.%02d", hours, minutes, secs, hundredths)
        }
        return String(format: "%02d:%02d.%02d", minutes, secs, hundredths)
    }
}
