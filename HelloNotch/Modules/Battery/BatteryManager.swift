import AppKit
import Combine
import Foundation
import IOKit
import IOKit.ps
import UserNotifications

enum BatteryAlert: Equatable, Sendable {
    case lowBattery(percentage: Int)
    case chargeLimitReached(percentage: Int, isFull: Bool)
}

final class BatteryManager: ObservableObject {
    @Published private(set) var percentage: Int = 100
    @Published private(set) var isCharging: Bool = false
    @Published private(set) var isPluggedIn: Bool = false
    @Published private(set) var timeRemainingText: String = "Calculating..."
    @Published private(set) var powerSourceLabel: String = "Battery"

    // Secondary metrics (optional, read locally from AppleSmartBattery if available)
    @Published private(set) var batteryHealthPercent: Int?
    @Published private(set) var batteryCondition: String?
    @Published private(set) var cycleCount: Int?
    @Published private(set) var temperatureC: Double?
    @Published private(set) var wattageW: Double?
    @Published private(set) var wattageHistory: [Double] = []
    @Published private(set) var bluetoothDevices: [BluetoothBatteryDevice] = []

    // Smart alert state with edge-trigger debounce
    @Published private(set) var activeAlert: BatteryAlert?
    private var hasTriggeredLowAlert = false
    private var hasTriggeredFullAlert = false
    private var lastChargingState: Bool?

    // Internal raw estimates to avoid staying on "Calculating..."
    private var lastRawTimeToFull: Int = -1
    private var lastRawTimeToEmpty: Int = -1
    private var lastVoltageV: Double?
    private var lastFullCapacityMah: Double?
    private var lastAmperageMA: Double?

    private let settings: AppSettings
    private var runLoopSource: CFRunLoopSource?
    private var bluetoothTimer: Timer?
    private var isRefreshingBluetooth = false
    private var settingsCancellable: AnyCancellable?

    var hasBattery: Bool {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else {
            return false
        }
        return !list.isEmpty
    }

    init(settings: AppSettings = .shared) {
        self.settings = settings
        refresh()
        startMonitoring()

        settingsCancellable = settings.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                DispatchQueue.main.async {
                    self?.refresh()
                }
            }
    }

    deinit {
        stopMonitoring()
    }

    func dismissAlert() {
        activeAlert = nil
    }

    func startMonitoring() {
        guard runLoopSource == nil else { return }
        let context = Unmanaged.passUnretained(self).toOpaque()
        if let source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            let manager = Unmanaged<BatteryManager>.fromOpaque(context).takeUnretainedValue()
            DispatchQueue.main.async {
                manager.refresh()
            }
        }, context)?.takeRetainedValue() {
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
            self.runLoopSource = source
        }
    }

    func stopMonitoring() {
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            runLoopSource = nil
        }
        bluetoothTimer?.invalidate()
        bluetoothTimer = nil
    }

    func refresh() {
        readPowerSourceInfo()
        readSmartBatteryMetrics()
        updateTimeRemainingText()
        evaluateAlerts()
        updateBluetoothMonitoringState()
    }

    func refreshBluetoothDevices() {
        guard settings.enableBattery, settings.batteryShowBluetoothDevices else {
            bluetoothDevices = []
            return
        }
        guard !isRefreshingBluetooth else { return }
        isRefreshingBluetooth = true
        BluetoothBatteryProvider.fetchDevices { [weak self] devices in
            guard let self else { return }
            self.isRefreshingBluetooth = false
            self.bluetoothDevices = devices
        }
    }

    private func updateBluetoothMonitoringState() {
        if settings.enableBattery && settings.batteryShowBluetoothDevices {
            if bluetoothTimer == nil {
                let timer = Timer.scheduledTimer(withTimeInterval: 60.0, repeats: true) { [weak self] _ in
                    self?.refreshBluetoothDevices()
                }
                timer.tolerance = 10.0
                bluetoothTimer = timer
            }
        } else {
            bluetoothTimer?.invalidate()
            bluetoothTimer = nil
            bluetoothDevices = []
        }
    }

    // MARK: - IOKit.ps Read-Only Power Source Info

    private func readPowerSourceInfo() {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef],
              let source = list.first,
              let description = IOPSGetPowerSourceDescription(blob, source)?.takeUnretainedValue() as? [String: Any] else {
            percentage = 100
            isCharging = false
            isPluggedIn = true
            powerSourceLabel = "Power Adapter"
            timeRemainingText = "No Battery"
            return
        }

        let current = description[kIOPSCurrentCapacityKey] as? Int ?? 0
        let maxCap = description[kIOPSMaxCapacityKey] as? Int ?? 100
        let computedPct = maxCap > 0 ? Int((Double(current) / Double(maxCap) * 100.0).rounded()) : 0
        percentage = max(0, min(100, computedPct))

        let stateString = description[kIOPSPowerSourceStateKey] as? String
        let onAC = stateString == kIOPSACPowerValue
        isPluggedIn = onAC
        powerSourceLabel = onAC ? "Power Adapter" : "Battery"

        let charging = (description[kIOPSIsChargingKey] as? Bool) ?? false
        isCharging = charging

        if let condition = description[kIOPSBatteryHealthConditionKey] as? String, !condition.isEmpty {
            batteryCondition = condition
        }

        lastRawTimeToFull = description[kIOPSTimeToFullChargeKey] as? Int ?? -1
        lastRawTimeToEmpty = description[kIOPSTimeToEmptyKey] as? Int ?? -1
        let isCharged = (description[kIOPSIsChargedKey] as? Bool) ?? (percentage >= 100 && onAC)
        if isCharged {
            timeRemainingText = "Fully Charged"
        } else if onAC && !charging {
            timeRemainingText = "Plugged In (Not Charging)"
        }
    }

    private func updateTimeRemainingText() {
        if percentage >= 100 && isPluggedIn {
            timeRemainingText = "Fully Charged"
            return
        }
        if isPluggedIn && !isCharging {
            timeRemainingText = "Plugged In (Not Charging)"
            return
        }

        if isCharging {
            let estimatedTo100 = lastRawTimeToFull >= 0 ? lastRawTimeToFull : fallbackMinutesToFull()
            if settings.batteryFullAlertEnabled && settings.batteryFullAlertThreshold < 100 {
                let target = settings.batteryFullAlertThreshold
                if percentage >= target {
                    timeRemainingText = "Reached \(target)% target"
                } else if let minutes = estimatedTo100, minutes >= 0 {
                    let remainingTo100 = max(1, 100 - percentage)
                    let scaled = max(1, Int((Double(minutes) * Double(target - percentage) / Double(remainingTo100)).rounded()))
                    timeRemainingText = "\(Self.formatMinutes(scaled)) to \(target)%"
                } else {
                    timeRemainingText = "Calculating..."
                }
            } else if let minutes = estimatedTo100, minutes >= 0 {
                timeRemainingText = "\(Self.formatMinutes(minutes)) to full"
            } else {
                timeRemainingText = "Calculating..."
            }
        } else {
            let estimatedTo0 = lastRawTimeToEmpty >= 0 ? lastRawTimeToEmpty : fallbackMinutesToEmpty()
            if settings.batteryLowAlertEnabled && settings.batteryLowAlertThreshold > 0 {
                let low = settings.batteryLowAlertThreshold
                if percentage <= low {
                    timeRemainingText = "Low battery (\(low)%)"
                } else if let minutes = estimatedTo0, minutes >= 0 {
                    let scaled = max(1, Int((Double(minutes) * Double(percentage - low) / Double(max(1, percentage))).rounded()))
                    timeRemainingText = "\(Self.formatMinutes(scaled)) to \(low)%"
                } else {
                    timeRemainingText = "Calculating..."
                }
            } else if let minutes = estimatedTo0, minutes >= 0 {
                timeRemainingText = "\(Self.formatMinutes(minutes)) remaining"
            } else {
                timeRemainingText = "Calculating..."
            }
        }
    }

    private func fallbackMinutesToFull() -> Int? {
        guard let fullMah = lastFullCapacityMah, fullMah > 100,
              let amps = lastAmperageMA, amps > 50 else {
            return nil
        }
        let neededMah = fullMah * Double(max(0, 100 - percentage)) / 100.0
        let hours = neededMah / amps
        return max(1, Int((hours * 60.0).rounded()))
    }

    private func fallbackMinutesToEmpty() -> Int? {
        guard let fullMah = lastFullCapacityMah, fullMah > 100,
              let amps = lastAmperageMA, amps < -50 else {
            return nil
        }
        let remainingMah = fullMah * Double(max(0, percentage)) / 100.0
        let hours = remainingMah / abs(amps)
        return max(1, Int((hours * 60.0).rounded()))
    }

    // MARK: - AppleSmartBattery Secondary Metrics (Read-Only)

    private func readSmartBatteryMetrics() {
        let matching = IOServiceMatching("AppleSmartBattery")
        let service = IOServiceGetMatchingService(kIOMainPortDefault, matching)
        guard service != 0 else { return }
        defer { IOObjectRelease(service) }

        var propertiesRef: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(service, &propertiesRef, kCFAllocatorDefault, 0) == KERN_SUCCESS,
              let props = propertiesRef?.takeRetainedValue() as? [String: Any] else {
            return
        }

        if let cycles = props["CycleCount"] as? Int {
            cycleCount = cycles
        }

        if let tempRaw = props["Temperature"] as? Int, tempRaw > 0 {
            temperatureC = Double(tempRaw) / 100.0
        }

        // Health % (supports Intel & Apple Silicon keys)
        let designCap = (props["DesignCapacity"] as? Int)
            ?? ((props["BatteryData"] as? [String: Any])?["DesignCapacity"] as? Int)
        let rawMax = (props["AppleRawMaxCapacity"] as? Int)
            ?? (props["NominalChargeCapacity"] as? Int)
            ?? ((props["BatteryData"] as? [String: Any])?["AppleRawMaxCapacity"] as? Int)
            ?? (props["MaxCapacity"] as? Int)

        if let designCap, designCap > 0, let rawMax, rawMax > 0 {
            // Guard against percentage-only MaxCapacity (0..100) on Apple Silicon
            if rawMax > 100 && designCap > 100 {
                lastFullCapacityMah = Double(rawMax)
                batteryHealthPercent = min(100, max(0, Int((Double(rawMax) / Double(designCap) * 100.0).rounded())))
            }
        }

        if let voltageMV = props["Voltage"] as? Int,
           let amperageMA = props["Amperage"] as? Int {
            lastVoltageV = Double(voltageMV) / 1000.0
            lastAmperageMA = Double(amperageMA)
            let watts = (Double(voltageMV) / 1000.0) * (Double(amperageMA) / 1000.0)
            wattageW = watts
            wattageHistory.append(watts)
            if wattageHistory.count > 16 {
                wattageHistory.removeFirst(wattageHistory.count - 16)
            }
        } else {
            wattageW = nil
        }

        if batteryCondition == nil {
            if let health = batteryHealthPercent {
                batteryCondition = health >= 80 ? "Normal" : "Service Recommended"
            }
        }
    }

    // MARK: - Edge-Triggered Alert Debounce

    private func evaluateAlerts() {
        if let lastChargingState, lastChargingState != isPluggedIn {
            hasTriggeredLowAlert = false
            hasTriggeredFullAlert = false
            activeAlert = nil
        }
        lastChargingState = isPluggedIn

        // Low Battery Alert (when unplugged)
        if !isPluggedIn && settings.batteryLowAlertEnabled {
            let threshold = settings.batteryLowAlertThreshold
            if percentage <= threshold && !hasTriggeredLowAlert {
                hasTriggeredLowAlert = true
                activeAlert = .lowBattery(percentage: percentage)
                sendNotification(
                    title: "Low Battery",
                    body: "\(percentage)% remaining. Connect your charger.",
                    soundName: "Basso"
                )
            } else if percentage >= threshold + 3 {
                hasTriggeredLowAlert = false
                if case .lowBattery = activeAlert {
                    activeAlert = nil
                }
            }
        } else if case .lowBattery = activeAlert {
            activeAlert = nil
        }

        // Full Charge / Charge Limit Alert (when plugged in or charging)
        if isPluggedIn && settings.batteryFullAlertEnabled {
            let threshold = settings.batteryFullAlertThreshold
            if percentage >= threshold && !hasTriggeredFullAlert {
                hasTriggeredFullAlert = true
                let isFull = percentage >= 100
                activeAlert = .chargeLimitReached(percentage: percentage, isFull: isFull)
                sendNotification(
                    title: isFull ? "Battery Fully Charged" : "Charge Limit Reached",
                    body: "\(percentage)% reached. You can unplug your charger.",
                    soundName: "Glass"
                )
            } else if percentage <= threshold - 3 {
                hasTriggeredFullAlert = false
                if case .chargeLimitReached = activeAlert {
                    activeAlert = nil
                }
            }
        } else if case .chargeLimitReached = activeAlert {
            activeAlert = nil
        }
    }

    private func sendNotification(title: String, body: String, soundName: String) {
        if settings.batteryNotificationSound {
            NSSound(named: soundName)?.play()
        }

        guard settings.batteryNotificationAlert,
              Bundle.main.bundleURL.pathExtension == "app" else { return }

        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            if self.settings.batteryNotificationSound {
                content.sound = .default
            }

            let request = UNNotificationRequest(
                identifier: "id.hello.notch.battery.\(UUID().uuidString)",
                content: content,
                trigger: nil
            )
            center.add(request) { _ in }
        }
    }

    private static func formatMinutes(_ totalMinutes: Int) -> String {
        let clamped = max(0, totalMinutes)
        if clamped < 60 {
            return "\(clamped)m"
        }
        let h = clamped / 60
        let m = clamped % 60
        return m == 0 ? "\(h)h" : "\(h)h \(m)m"
    }
}
