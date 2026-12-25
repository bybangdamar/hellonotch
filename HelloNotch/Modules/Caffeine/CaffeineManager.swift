import AppKit
import Combine
import Foundation
import IOKit.pwr_mgt
import UserNotifications

enum CaffeineDuration: String, CaseIterable, Identifiable, Sendable {
    case m15
    case m30
    case h1
    case h2

    var id: String { rawValue }

    var label: String {
        switch self {
        case .m15: return "15m"
        case .m30: return "30m"
        case .h1: return "1h"
        case .h2: return "2h"
        }
    }

    var minutes: Int {
        switch self {
        case .m15: return 15
        case .m30: return 30
        case .h1: return 60
        case .h2: return 120
        }
    }

    var seconds: TimeInterval {
        TimeInterval(minutes * 60)
    }
}

final class CaffeineManager: ObservableObject {
    @Published private(set) var isActive: Bool = false
    @Published private(set) var isComplete: Bool = false
    @Published private(set) var autoDisabledReason: String?
    @Published var selectedMinutes: Int
    @Published var keepDisplayOn: Bool = true {
        didSet {
            if isActive && oldValue != keepDisplayOn {
                releaseAssertionOnly()
                createAssertion()
            }
        }
    }
    @Published private(set) var endDate: Date?

    private let settings: AppSettings
    private var assertionID: IOPMAssertionID = 0
    private var hasAssertion = false
    private var expiryTimer: Timer?
    private var batteryCancellables: Set<AnyCancellable> = []
    private weak var batteryManager: BatteryManager?

    init(settings: AppSettings = .shared) {
        self.settings = settings
        self.selectedMinutes = settings.caffeineDefaultDuration.minutes
        self.isActive = false
        self.endDate = nil
    }

    deinit {
        deactivate()
    }

    func bindBatteryManager(_ manager: BatteryManager) {
        self.batteryManager = manager
        batteryCancellables.removeAll()

        Publishers.CombineLatest(manager.$percentage, manager.$isPluggedIn)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] percentage, isPluggedIn in
                self?.evaluateLowBatteryAutoDisable(percentage: percentage, isPluggedIn: isPluggedIn)
            }
            .store(in: &batteryCancellables)

        settings.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                DispatchQueue.main.async {
                    guard let self, let manager = self.batteryManager else { return }
                    self.evaluateLowBatteryAutoDisable(percentage: manager.percentage, isPluggedIn: manager.isPluggedIn)
                }
            }
            .store(in: &batteryCancellables)
    }

    private func evaluateLowBatteryAutoDisable(percentage: Int, isPluggedIn: Bool) {
        let threshold = settings.batteryLowAlertThreshold
        guard isActive,
              settings.caffeineAutoDisableOnLowBattery,
              !isPluggedIn,
              percentage < threshold else {
            return
        }
        deactivate()
        let message = "Caffeine turned off — Low battery"
        autoDisabledReason = message
        sendCustomNotification(
            title: "Caffeine Turned Off",
            body: "Battery dropped below \(threshold)% (\(percentage)%). Keep Awake was disabled to save power."
        )
    }

    func toggle() {
        if isActive {
            deactivate()
        } else {
            activate(minutes: selectedMinutes)
        }
    }

    func selectMinutes(_ minutes: Int) {
        let clamped = max(1, min(999, minutes))
        selectedMinutes = clamped
        if isActive {
            scheduleExpiry(seconds: TimeInterval(clamped * 60))
        }
    }

    func activate(minutes: Int) {
        let clamped = max(1, min(999, minutes))
        selectedMinutes = clamped
        isComplete = false
        autoDisabledReason = nil
        releaseAssertionOnly()
        guard createAssertion() else {
            isActive = false
            endDate = nil
            return
        }
        isActive = true
        scheduleExpiry(seconds: TimeInterval(clamped * 60))
    }

    func deactivate() {
        expiryTimer?.invalidate()
        expiryTimer = nil
        releaseAssertionOnly()
        isActive = false
        endDate = nil
    }

    func dismissCompletion() {
        isComplete = false
    }

    func restart() {
        isComplete = false
        activate(minutes: selectedMinutes)
    }

    func formattedCountdown(at now: Date = Date()) -> String {
        let totalSeconds: Int
        if isActive, let endDate {
            totalSeconds = max(0, Int(ceil(endDate.timeIntervalSince(now))))
        } else {
            totalSeconds = selectedMinutes * 60
        }
        let h = totalSeconds / 3600
        let m = (totalSeconds % 3600) / 60
        let s = totalSeconds % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, s)
        }
        return String(format: "%02d:%02d", m, s)
    }

    func collapsedValueText(at now: Date = Date()) -> String {
        guard isActive, let endDate else { return "" }
        let remaining = max(0, Int(ceil(endDate.timeIntervalSince(now) / 60.0)))
        if remaining >= 60 {
            let h = remaining / 60
            let m = remaining % 60
            return m == 0 ? "\(h)h" : "\(h)h\(m)m"
        }
        return "\(remaining)m"
    }

    // MARK: - IOKit Power Management Assertion

    @discardableResult
    private func createAssertion() -> Bool {
        let assertionType: CFString = keepDisplayOn
            ? kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString
            : kIOPMAssertionTypePreventUserIdleSystemSleep as CFString
        let reason: CFString = "Hello Notch Keep Awake (Caffeine)" as CFString

        var id: IOPMAssertionID = 0
        let result = IOPMAssertionCreateWithName(
            assertionType,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            reason,
            &id
        )
        if result == kIOReturnSuccess {
            assertionID = id
            hasAssertion = true
            return true
        }
        return false
    }

    private func releaseAssertionOnly() {
        guard hasAssertion else { return }
        IOPMAssertionRelease(assertionID)
        assertionID = 0
        hasAssertion = false
    }

    private func scheduleExpiry(seconds: TimeInterval) {
        expiryTimer?.invalidate()
        expiryTimer = nil

        let target = Date().addingTimeInterval(seconds)
        endDate = target

        let timer = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { [weak self] _ in
            DispatchQueue.main.async {
                guard let self else { return }
                self.deactivate()
                self.isComplete = true
                self.sendCompletionNotification()
            }
        }
        timer.tolerance = 1.0
        expiryTimer = timer
    }

    private func sendCompletionNotification() {
        sendCustomNotification(
            title: "Keep Awake Ended",
            body: "Your \(selectedMinutes)m Caffeine session is complete. Your Mac can now sleep normally."
        )
    }

    private func sendCustomNotification(title: String, body: String) {
        if settings.caffeineNotificationSound {
            NSSound(named: "Glass")?.play()
        }
        guard settings.caffeineNotificationAlert,
              Bundle.main.bundleURL.pathExtension == "app" else { return }

        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            if self.settings.caffeineNotificationSound {
                content.sound = .default
            }
            let request = UNNotificationRequest(
                identifier: "id.hello.notch.caffeine.\(UUID().uuidString)",
                content: content,
                trigger: nil
            )
            center.add(request) { _ in }
        }
    }
}
