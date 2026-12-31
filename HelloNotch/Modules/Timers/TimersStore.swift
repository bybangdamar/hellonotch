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

    // Work Mode & Eye Rest (20-20-20) state
    @Published private(set) var isEyeRestDue = false
    @Published private(set) var eyeRestRemainingSeconds = 0
    @Published private(set) var nextEyeRestDate: Date?
    @Published private(set) var isWithinWorkModeNow = false
    @Published private(set) var isOnLunchBreakNow = false

    private let settings: AppSettings
    private var targetEndTime: Date?
    private var pomodoroCompletionItem: DispatchWorkItem?
    private var countdownCompletionItem: DispatchWorkItem?

    private var eyeRestWorkItem: DispatchWorkItem?
    private var workModeBoundaryItem: DispatchWorkItem?
    private var eyeRestCompletionItem: DispatchWorkItem?
    private var eyeRestEndTime: Date?
    private var settingsCancellable: AnyCancellable?
    private var workspaceObservers: [NSObjectProtocol] = []
    private var distributedObservers: [NSObjectProtocol] = []
    private var isScreenLockedOrSleeping = false

    private var lastEnableTimers: Bool
    private var lastWorkModeEnabled: Bool
    private var lastEyeRestEnabled: Bool
    private var lastEyeRestIntervalMinutes: Int
    private var lastWorkModeScheduleKey: String

    init(settings: AppSettings = .shared) {
        self.settings = settings
        let initial = max(1, settings.timersDefaultMinutes)
        self.selectedMinutes = initial
        self.remainingSeconds = TimeInterval(initial * 60)

        self.lastEnableTimers = settings.enableTimers
        self.lastWorkModeEnabled = settings.workModeEnabled
        self.lastEyeRestEnabled = settings.eyeRestEnabled
        self.lastEyeRestIntervalMinutes = settings.eyeRestIntervalMinutes
        self.lastWorkModeScheduleKey = Self.scheduleKey(for: settings)

        setupEyeRestObservers()
        evaluateEyeRestSchedule(forceReset: false)
    }

    deinit {
        pomodoroCompletionItem?.cancel()
        countdownCompletionItem?.cancel()
        cancelEyeRestTimers()
        workModeBoundaryItem?.cancel()
        workModeBoundaryItem = nil
        let wsCenter = NSWorkspace.shared.notificationCenter
        for observer in workspaceObservers {
            wsCenter.removeObserver(observer)
        }
        let distCenter = DistributedNotificationCenter.default()
        for observer in distributedObservers {
            distCenter.removeObserver(observer)
        }
    }

    var isAnyTimerRunning: Bool {
        isRunning || isCountdownRunning || isStopwatchRunning
    }

    func currentPomodoroRemaining(at now: Date = Date()) -> TimeInterval {
        if isRunning, let targetEndTime {
            return max(0, targetEndTime.timeIntervalSince(now))
        }
        return max(0, remainingSeconds)
    }

    func formattedPomodoroRemaining(at now: Date = Date()) -> String {
        Self.formatMMSS(currentPomodoroRemaining(at: now))
    }

    func currentCountdownRemaining(at now: Date = Date()) -> TimeInterval {
        if isCountdownRunning, let countdownTargetEnd {
            return max(0, countdownTargetEnd.timeIntervalSince(now))
        }
        return max(0, countdownRemaining)
    }

    func formattedCountdownMMSS(at now: Date = Date()) -> String {
        Self.formatMMSS(currentCountdownRemaining(at: now))
    }

    func currentStopwatchElapsed(at now: Date = Date()) -> TimeInterval {
        if isStopwatchRunning, let stopwatchStartTime {
            return stopwatchAccumulated + max(0, now.timeIntervalSince(stopwatchStartTime))
        }
        return stopwatchElapsed
    }

    func formattedStopwatchMMSS(at now: Date = Date()) -> String {
        Self.formatMMSS(currentStopwatchElapsed(at: now))
    }

    var formattedRemaining: String {
        formattedPomodoroRemaining()
    }

    var formattedCountdownRemaining: String {
        formattedCountdownMMSS()
    }

    var formattedStopwatch: String {
        Self.formatStopwatch(currentStopwatchElapsed())
    }

    func formattedStopwatchMS(at now: Date) -> String {
        Self.formatMMSSms(currentStopwatchElapsed(at: now))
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
            return formattedStopwatchMMSS()
        }
        return nil
    }

    var progress: Double {
        let total = max(1, Double(selectedMinutes * 60))
        return max(0, min(1, 1.0 - (currentPomodoroRemaining() / total)))
    }

    var countdownProgress: Double {
        let total = max(1, countdownTotal)
        return max(0, min(1, 1.0 - (currentCountdownRemaining() / total)))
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
        schedulePomodoroCompletion(after: remainingSeconds)
        if isBreakMode {
            pauseEyeRestForBreak()
        }
    }

    private func pausePomodoro() {
        let wasBreakRunning = isRunning && isBreakMode
        pomodoroCompletionItem?.cancel()
        pomodoroCompletionItem = nil
        if let targetEndTime {
            remainingSeconds = max(0, targetEndTime.timeIntervalSinceNow)
        }
        targetEndTime = nil
        isRunning = false
        if wasBreakRunning {
            evaluateEyeRestSchedule(forceReset: false)
        }
    }

    private func schedulePomodoroCompletion(after delay: TimeInterval) {
        pomodoroCompletionItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                self?.handlePomodoroCompleted()
            }
        }
        pomodoroCompletionItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0.05, delay), execute: item)
    }

    private func handlePomodoroCompleted() {
        pomodoroCompletionItem = nil
        guard isRunning else { return }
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
                ? "Ready to start your next Focus session."
                : "Great work! Take a short break."
        )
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
        scheduleCountdownCompletion(after: countdownRemaining)
    }

    private func pauseCountdown() {
        countdownCompletionItem?.cancel()
        countdownCompletionItem = nil
        if let countdownTargetEnd {
            countdownRemaining = max(0, countdownTargetEnd.timeIntervalSinceNow)
        }
        countdownTargetEnd = nil
        isCountdownRunning = false
    }

    private func scheduleCountdownCompletion(after delay: TimeInterval) {
        countdownCompletionItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                self?.handleCountdownCompleted()
            }
        }
        countdownCompletionItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0.05, delay), execute: item)
    }

    private func handleCountdownCompleted() {
        countdownCompletionItem = nil
        guard isCountdownRunning else { return }
        countdownRemaining = 0
        pauseCountdown()
        isCountdownStarted = false
        isCountdownComplete = true
        sendCompletionNotification(
            title: "Timer Complete",
            body: "Your countdown timer has finished."
        )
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
    }

    private func pauseStopwatch() {
        if let stopwatchStartTime {
            stopwatchAccumulated += Date().timeIntervalSince(stopwatchStartTime)
        }
        stopwatchStartTime = nil
        stopwatchElapsed = stopwatchAccumulated
        isStopwatchRunning = false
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
        cancelEyeRestTimers()
        workModeBoundaryItem?.cancel()
        workModeBoundaryItem = nil
    }

    // MARK: - Work Mode & Eye Rest (20-20-20)

    var formattedEyeRestCountdown: String {
        formattedEyeRestCountdown()
    }

    func formattedEyeRestCountdown(at now: Date = Date()) -> String {
        let total: Int
        if isEyeRestDue, let eyeRestEndTime {
            total = max(0, Int(ceil(eyeRestEndTime.timeIntervalSince(now))))
        } else {
            total = max(0, eyeRestRemainingSeconds)
        }
        let minutes = total / 60
        let seconds = total % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }

    var isEyeRestPausedForBreak: Bool {
        isRunning && isBreakMode
    }

    func eyeRestMinutesRemaining(at date: Date = Date()) -> Int? {
        guard let nextEyeRestDate else { return nil }
        let remaining = nextEyeRestDate.timeIntervalSince(date)
        guard remaining > 0 else { return 1 }
        return max(1, Int(ceil(remaining / 60.0)))
    }

    func isWithinWorkMode(at date: Date = Date()) -> Bool {
        guard settings.workModeEnabled else { return false }
        let calendar = Calendar.current
        let weekday = calendar.component(.weekday, from: date)
        guard settings.workModeActiveDays.contains(weekday) else { return false }

        let hour = calendar.component(.hour, from: date)
        let start = settings.workModeStartHour
        let end = settings.workModeEndHour
        if start == end {
            return false
        }
        if start < end {
            return hour >= start && hour < end
        }
        return hour >= start || hour < end
    }

    var isOnLunchBreak: Bool {
        isOnLunchBreak(at: Date())
    }

    func isOnLunchBreak(at date: Date) -> Bool {
        guard settings.workModeEnabled, settings.workModeLunchBreakEnabled else { return false }
        let calendar = Calendar.current
        let weekday = calendar.component(.weekday, from: date)
        guard settings.workModeActiveDays.contains(weekday) else { return false }

        let start = settings.workModeLunchBreakStartMinutes
        let end = settings.workModeLunchBreakEndMinutes
        guard start >= 0, end <= 24 * 60, start < end else { return false }

        let hour = calendar.component(.hour, from: date)
        let minute = calendar.component(.minute, from: date)
        let nowMinutes = hour * 60 + minute
        return nowMinutes >= start && nowMinutes < end
    }

    func completeEyeRest() {
        dismissEyeRestAndReschedule()
    }

    func skipEyeRest() {
        dismissEyeRestAndReschedule()
    }

    private func dismissEyeRestAndReschedule() {
        eyeRestCompletionItem?.cancel()
        eyeRestCompletionItem = nil
        eyeRestEndTime = nil
        isEyeRestDue = false
        eyeRestRemainingSeconds = 0
        evaluateEyeRestSchedule(forceReset: true)
    }

    private func setupEyeRestObservers() {
        settingsCancellable = settings.objectWillChange
            .debounce(for: .milliseconds(150), scheduler: RunLoop.main)
            .sink { [weak self] _ in
                self?.handleSettingsChanged()
            }

        let wsCenter = NSWorkspace.shared.notificationCenter
        workspaceObservers.append(
            wsCenter.addObserver(
                forName: NSWorkspace.screensDidSleepNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.handleScreenLockedOrSleeping()
                }
            }
        )
        workspaceObservers.append(
            wsCenter.addObserver(
                forName: NSWorkspace.screensDidWakeNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.handleScreenUnlockedOrWoke()
                }
            }
        )
        workspaceObservers.append(
            wsCenter.addObserver(
                forName: NSWorkspace.willSleepNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.handleScreenLockedOrSleeping()
                }
            }
        )
        workspaceObservers.append(
            wsCenter.addObserver(
                forName: NSWorkspace.didWakeNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.handleScreenUnlockedOrWoke()
                }
            }
        )

        let distCenter = DistributedNotificationCenter.default()
        distributedObservers.append(
            distCenter.addObserver(
                forName: Notification.Name("com.apple.screenIsLocked"),
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.handleScreenLockedOrSleeping()
                }
            }
        )
        distributedObservers.append(
            distCenter.addObserver(
                forName: Notification.Name("com.apple.screenIsUnlocked"),
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.handleScreenUnlockedOrWoke()
                }
            }
        )
    }

    private static func scheduleKey(for settings: AppSettings) -> String {
        "\(settings.workModeStartHour)-\(settings.workModeEndHour)-\(settings.workModeActiveDaysRaw)-\(settings.workModeLunchBreakEnabled)-\(settings.workModeLunchBreakStartMinutes)-\(settings.workModeLunchBreakEndMinutes)"
    }

    private func handleSettingsChanged() {
        let newEnableTimers = settings.enableTimers
        let newWorkMode = settings.workModeEnabled
        let newEyeRest = settings.eyeRestEnabled
        let newInterval = settings.eyeRestIntervalMinutes
        let newScheduleKey = Self.scheduleKey(for: settings)

        let relevantChanged = newEnableTimers != lastEnableTimers
            || newWorkMode != lastWorkModeEnabled
            || newEyeRest != lastEyeRestEnabled
            || newInterval != lastEyeRestIntervalMinutes
            || newScheduleKey != lastWorkModeScheduleKey

        guard relevantChanged else { return }

        let intervalChanged = newInterval != lastEyeRestIntervalMinutes
        let featureTurnedOn = (!lastWorkModeEnabled && newWorkMode)
            || (!lastEyeRestEnabled && newEyeRest)
            || (!lastEnableTimers && newEnableTimers)
        let featureTurnedOff = (lastWorkModeEnabled && !newWorkMode)
            || (lastEyeRestEnabled && !newEyeRest)
            || (lastEnableTimers && !newEnableTimers)

        lastEnableTimers = newEnableTimers
        lastWorkModeEnabled = newWorkMode
        lastEyeRestEnabled = newEyeRest
        lastEyeRestIntervalMinutes = newInterval
        lastWorkModeScheduleKey = newScheduleKey

        if featureTurnedOff {
            cancelEyeRestTimers()
            workModeBoundaryItem?.cancel()
            workModeBoundaryItem = nil
            isEyeRestDue = false
            eyeRestRemainingSeconds = 0
            nextEyeRestDate = nil
            isWithinWorkModeNow = isWithinWorkMode()
            isOnLunchBreakNow = isOnLunchBreak
            return
        }

        evaluateEyeRestSchedule(forceReset: featureTurnedOn || intervalChanged)
    }

    private func handleScreenLockedOrSleeping() {
        isScreenLockedOrSleeping = true
        cancelEyeRestTimers()
        isEyeRestDue = false
        eyeRestRemainingSeconds = 0
        nextEyeRestDate = nil
    }

    private func handleScreenUnlockedOrWoke() {
        isScreenLockedOrSleeping = false
        reconcileRunningTimersAfterWake()
        evaluateEyeRestSchedule(forceReset: true)
    }

    private func reconcileRunningTimersAfterWake() {
        let now = Date()
        if isRunning, let end = targetEndTime {
            let remaining = end.timeIntervalSince(now)
            if remaining <= 0 {
                handlePomodoroCompleted()
            } else {
                schedulePomodoroCompletion(after: remaining)
            }
        }
        if isCountdownRunning, let end = countdownTargetEnd {
            let remaining = end.timeIntervalSince(now)
            if remaining <= 0 {
                handleCountdownCompleted()
            } else {
                scheduleCountdownCompletion(after: remaining)
            }
        }
    }

    private func pauseEyeRestForBreak() {
        eyeRestWorkItem?.cancel()
        eyeRestWorkItem = nil
        eyeRestCompletionItem?.cancel()
        eyeRestCompletionItem = nil
        eyeRestEndTime = nil
        isEyeRestDue = false
        eyeRestRemainingSeconds = 0
        nextEyeRestDate = nil
    }

    private func cancelEyeRestTimers() {
        eyeRestWorkItem?.cancel()
        eyeRestWorkItem = nil
        eyeRestCompletionItem?.cancel()
        eyeRestCompletionItem = nil
        eyeRestEndTime = nil
    }

    private func evaluateEyeRestSchedule(forceReset: Bool) {
        let now = Date()
        let inWindow = isWithinWorkMode(at: now)
        let inLunch = isOnLunchBreak(at: now)
        if isWithinWorkModeNow != inWindow {
            isWithinWorkModeNow = inWindow
        }
        if isOnLunchBreakNow != inLunch {
            isOnLunchBreakNow = inLunch
        }

        workModeBoundaryItem?.cancel()
        workModeBoundaryItem = nil

        guard settings.enableTimers, settings.workModeEnabled else {
            cancelEyeRestTimers()
            isEyeRestDue = false
            eyeRestRemainingSeconds = 0
            nextEyeRestDate = nil
            return
        }

        // Schedule a single lightweight check at the next hour boundary so Work Mode
        // and Lunch Break transitions happen automatically without a polling loop.
        scheduleNextHourBoundaryCheck(from: now)

        guard settings.eyeRestEnabled, inWindow else {
            cancelEyeRestTimers()
            isEyeRestDue = false
            eyeRestRemainingSeconds = 0
            nextEyeRestDate = nil
            return
        }

        if inLunch || isScreenLockedOrSleeping || isEyeRestPausedForBreak {
            pauseEyeRestForBreak()
            return
        }

        // Keep an active countdown running if already showing.
        if isEyeRestDue && !forceReset {
            return
        }

        let intervalSeconds = TimeInterval(max(10, min(60, settings.eyeRestIntervalMinutes)) * 60)
        if !forceReset, let existing = nextEyeRestDate, existing > now {
            scheduleEyeRestWorkItem(at: existing)
            return
        }

        let targetDate = now.addingTimeInterval(intervalSeconds)
        nextEyeRestDate = targetDate
        scheduleEyeRestWorkItem(at: targetDate)
    }

    private func scheduleEyeRestWorkItem(at targetDate: Date) {
        eyeRestWorkItem?.cancel()
        let delay = max(0.5, targetDate.timeIntervalSinceNow)
        let workItem = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                self?.triggerEyeRestIfEligible()
            }
        }
        eyeRestWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: workItem)
    }

    private func scheduleNextHourBoundaryCheck(from now: Date) {
        let calendar = Calendar.current
        let minute = calendar.component(.minute, from: now)
        let nextBoundaryMinute = minute < 30 ? 30 : 0
        guard let nextBoundary = calendar.nextDate(
            after: now,
            matching: DateComponents(minute: nextBoundaryMinute, second: 1),
            matchingPolicy: .nextTime
        ) else { return }

        let delay = max(5.0, nextBoundary.timeIntervalSince(now))
        let item = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                self?.evaluateEyeRestSchedule(forceReset: false)
            }
        }
        workModeBoundaryItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    private func triggerEyeRestIfEligible() {
        eyeRestWorkItem = nil
        let now = Date()
        let inWindow = isWithinWorkMode(at: now)
        let inLunch = isOnLunchBreak(at: now)
        isWithinWorkModeNow = inWindow
        isOnLunchBreakNow = inLunch

        guard settings.enableTimers,
              settings.workModeEnabled,
              settings.eyeRestEnabled,
              inWindow,
              !inLunch,
              !isScreenLockedOrSleeping,
              !isEyeRestPausedForBreak else {
            evaluateEyeRestSchedule(forceReset: false)
            return
        }

        nextEyeRestDate = nil
        let duration = max(10, min(60, settings.eyeRestDurationSeconds))
        eyeRestEndTime = now.addingTimeInterval(TimeInterval(duration))
        eyeRestRemainingSeconds = duration
        isEyeRestDue = true

        sendEyeRestNotification(durationSeconds: duration)

        eyeRestCompletionItem?.cancel()
        let completion = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.isEyeRestDue else { return }
                self.dismissEyeRestAndReschedule()
            }
        }
        eyeRestCompletionItem = completion
        DispatchQueue.main.asyncAfter(deadline: .now() + TimeInterval(duration), execute: completion)
    }

    private func sendEyeRestNotification(durationSeconds: Int) {
        if settings.timersNotificationSound {
            NSSound(named: "Glass")?.play()
        }

        guard settings.timersNotificationAlert,
              Bundle.main.bundleURL.pathExtension == "app" else { return }

        requestNotificationAuthorizationIfNeeded()

        let content = UNMutableNotificationContent()
        content.title = "Eye Rest"
        content.body = "Look 20 ft away for \(durationSeconds) seconds."
        if settings.timersNotificationSound {
            content.sound = .default
        }

        let request = UNNotificationRequest(
            identifier: "id.hello.notch.eyerest.\(UUID().uuidString)",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request) { _ in }
    }

    // MARK: - Notifications

    private func requestNotificationAuthorizationIfNeeded() {
        guard Bundle.main.bundleURL.pathExtension == "app" else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    private func sendCompletionNotification(title: String, body: String) {
        if settings.timersNotificationSound {
            NotificationSoundPlayer.play(fallbackSystemSound: "Glass")
        }

        guard settings.timersNotificationAlert,
              Bundle.main.bundleURL.pathExtension == "app" else { return }

        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body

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
