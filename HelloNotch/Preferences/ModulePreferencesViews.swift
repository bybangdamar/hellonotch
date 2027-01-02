import Foundation
import SwiftUI
import UniformTypeIdentifiers

private let preferencesDisclosureAnimation: Animation = .spring(response: 0.28, dampingFraction: 0.90)

struct DropzoneModulePreferencesView: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        Form {
            Section("Module") {
                HStack {
                    Text("Core Module")
                    Spacer()
                    Image(systemName: "lock.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                Text("Dropzone hosts your Shelf staging tray and AirDrop drop zone side by side. Shelf is always enabled, while AirDrop can be toggled below.")
                    .font(.system(size: 11, weight: .regular))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Section("Shelf") {
                HStack {
                    Text("Default Transfer Mode")
                    Spacer()
                    PreferencesSegmentedControl(
                        options: Array(ShelfTransferMode.allCases),
                        selection: settings.shelfDefaultMode,
                        title: \.displayName
                    ) { settings.shelfDefaultMode = $0 }
                }

                Toggle("Auto-reset mode when empty", isOn: $settings.shelfAutoResetModeWhenEmpty)
                    .pointerOnHover()
                Toggle("Show on Collapse", isOn: $settings.shelfShowFileCountBadge)
                    .pointerOnHover()

                Picker("Auto-Clean", selection: Binding(
                    get: { settings.shelfAutoCleanPolicy },
                    set: { newValue in
                        guard newValue != settings.shelfAutoCleanPolicy else { return }
                        DispatchQueue.main.async {
                            settings.shelfAutoCleanPolicy = newValue
                        }
                    }
                )) {
                    ForEach(AutoCleanPolicy.allCases) { policy in
                        Text(policy.displayName).tag(policy)
                    }
                }
                .pickerStyle(.menu)
                .pointerOnHover()

                Text("Shortcuts: Cmd+Click to toggle, Shift+Click for range select, Cmd+A to select all, Space to Quick Look, Delete to remove selected items.")
                    .font(.system(size: 11, weight: .regular))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Section("AirDrop") {
                Toggle("Enable AirDrop", isOn: $settings.enableAirDrop)
                    .pointerOnHover()

                if settings.enableAirDrop {
                    Toggle("Allow selecting folders in picker", isOn: $settings.airDropAllowFolders)
                        .pointerOnHover()
                    Text("Dragging single or multiple files onto the AirDrop drop zone immediately invokes macOS AirDrop without duplicating files.")
                        .font(.system(size: 11, weight: .regular))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text("When AirDrop is turned off, Shelf expands to use the full Dropzone width.")
                        .font(.system(size: 11, weight: .regular))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Section("Scan to Send (Local Receive)") {
                HStack {
                    Text("Auto-Stop Timeout")
                    Spacer()
                    PreferencesSegmentedControl(
                        options: AppSettings.receiveAutoStopPresets,
                        selection: settings.receiveAutoStopMinutes,
                        title: { "\($0) min" }
                    ) { settings.receiveAutoStopMinutes = $0 }
                }

                HStack(spacing: 8) {
                    Text("Save Location")
                    Spacer()
                    Text("~/Documents/Hello Notch")
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(.secondary)
                    Button("Open in Finder") {
                        LocalReceiveStore.openSaveRootInFinder()
                    }
                    .controlSize(.small)
                    .pointerOnHover()
                }

                Text("Files received over local Wi-Fi are automatically sorted into image, document, music, video, and other subfolders.")
                    .font(.system(size: 11, weight: .regular))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                Toggle("Notification Alert when file arrives", isOn: $settings.receiveNotificationAlert)
                    .pointerOnHover()
                Toggle("Play Sound when file arrives", isOn: $settings.receiveNotificationSound)
                    .pointerOnHover()
            }
        }
        .formStyle(.grouped)
        .padding(.horizontal, 6)
        .animation(preferencesDisclosureAnimation, value: settings.enableAirDrop)
    }
}

struct ClipboardModulePreferencesView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var clipboardStore: ClipboardStore

    var body: some View {
        Form {
            Section("Module") {
                Toggle("Enable Clipboard", isOn: $settings.enableClipboard)
                    .pointerOnHover()

                if settings.enableClipboard {
                    showInNotchBarToggle(for: .clipboard, settings: settings)
                }
            }

            if settings.enableClipboard {
                Section("Layout & Privacy") {
                    HStack {
                        Text("Default View Mode")
                        Spacer()
                        PreferencesSegmentedControl(
                            options: Array(ClipboardViewMode.allCases),
                            selection: settings.clipboardViewMode,
                            title: \.displayName
                        ) { settings.clipboardViewMode = $0 }
                    }

                    Text("Password manager and concealed pasteboard types (ConcealedType, AutoGeneratedType) are always ignored automatically.")
                        .font(.system(size: 11, weight: .regular))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Section("Image OCR") {
                    Toggle("Enable Image OCR (Copy Text)", isOn: $settings.clipboardOCREnabled)
                        .pointerOnHover()
                    Toggle("Save Extracted Text to History", isOn: $settings.clipboardOCRSaveToHistory)
                        .disabled(!settings.clipboardOCREnabled)
                        .pointerOnHover()
                    Text("Extracts text from copied images and screenshots on-device using Apple Vision.")
                        .font(.system(size: 11, weight: .regular))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Section("History & Retention") {
                    HStack {
                        Text("Max History Items")
                        Spacer()
                        PreferencesSegmentedControl(
                            options: AppSettings.clipboardLimitPresets,
                            selection: settings.clipboardMaxLimit,
                            title: { "\($0)" }
                        ) { handleClipboardLimitChange($0) }
                    }

                    Text("Currently storing \(clipboardStore.items.count) items locally. Oldest items (and their thumbnails) are pruned automatically when the limit is reached.")
                        .font(.system(size: 11, weight: .regular))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    Picker("Auto-Clean", selection: Binding(
                        get: { settings.clipboardAutoCleanPolicy },
                        set: { newValue in
                            guard newValue != settings.clipboardAutoCleanPolicy else { return }
                            DispatchQueue.main.async {
                                settings.clipboardAutoCleanPolicy = newValue
                            }
                        }
                    )) {
                        ForEach(AutoCleanPolicy.allCases) { policy in
                            Text(policy.displayName).tag(policy)
                        }
                    }
                    .pickerStyle(.menu)
                    .pointerOnHover()

                    Text("Auto-Clean only removes unpinned items. Pinned clipboard items are always preserved.")
                        .font(.system(size: 11, weight: .regular))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack {
                        Text("Clear saved clipboard items")
                        Spacer()
                        Button {
                            let count = clipboardStore.items.count
                            DispatchQueue.main.async {
                                NotchNativeAlert.confirm(
                                    title: "Clear Clipboard History?",
                                    message: "Permanently removes all \(count) saved clipboard item\(count == 1 ? "" : "s"), including stored images. This action cannot be undone.",
                                    confirmTitle: "Clear History"
                                ) {
                                    clipboardStore.clearHistory()
                                }
                            }
                        } label: {
                            Text("Clear History")
                                .font(.system(size: 11.5, weight: .semibold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 5)
                        }
                        .buttonStyle(HoverCapsuleButtonStyle(
                            normalBackground: clipboardStore.items.isEmpty ? Color.secondary.opacity(0.08) : Color.red.opacity(0.14),
                            hoverBackground: Color.red.opacity(0.85),
                            normalForeground: clipboardStore.items.isEmpty ? .secondary : .red,
                            hoverForeground: .white
                        ))
                        .disabled(clipboardStore.items.isEmpty)
                        .help("Permanently remove all saved clipboard items")
                    }
                }
            }
        }
        .formStyle(.grouped)
        .padding(.horizontal, 6)
        .animation(preferencesDisclosureAnimation, value: settings.enableClipboard)
    }

    private func handleClipboardLimitChange(_ newLimit: Int) {
        let currentLimit = settings.clipboardMaxLimit
        guard newLimit != currentLimit else { return }

        if newLimit < clipboardStore.items.count {
            let removeCount = clipboardStore.items.count - newLimit
            DispatchQueue.main.async {
                NotchNativeAlert.confirm(
                    title: "Reduce History Limit?",
                    message: "Lowering the limit from \(currentLimit) to \(newLimit) items will permanently delete the \(removeCount) oldest clipboard item\(removeCount == 1 ? "" : "s"). This action cannot be undone.",
                    confirmTitle: "Reduce & Delete",
                    onCancel: {
                        settings.clipboardMaxLimit = currentLimit
                    },
                    onConfirm: {
                        settings.clipboardMaxLimit = newLimit
                        clipboardStore.prune(to: newLimit)
                    }
                )
            }
        } else {
            settings.clipboardMaxLimit = newLimit
        }
    }
}

struct TimersModulePreferencesView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject private var permissions = PermissionsManager.shared

    private let focusOptions = [20, 25, 30, 45, 60]
    private let breakOptions = [3, 5, 10, 15, 20]
    private let workStartHourOptions = [6, 7, 8, 9, 10]
    private let workEndHourOptions = [16, 17, 18, 20, 22]
    private let lunchStartMinuteOptions = [660, 690, 720, 750, 780] // 11:00 – 13:00 (30m step)
    private let lunchEndMinuteOptions = [720, 750, 780, 810, 840]   // 12:00 – 14:00 (30m step)
    private let eyeRestIntervalOptions = [15, 20, 30, 45, 60]
    private let eyeRestDurationOptions = [10, 20, 30]
    private let weekdayChips: [(id: Int, label: String)] = [
        (2, "Mon"), (3, "Tue"), (4, "Wed"), (5, "Thu"), (6, "Fri"), (7, "Sat"), (1, "Sun")
    ]

    var body: some View {
        Form {
            Section("Module") {
                Toggle("Enable Timers", isOn: $settings.enableTimers)
                    .pointerOnHover()
            }

            if !permissions.isNotificationsGranted {
                Section {
                    PermissionCardView(kind: .notifications, embeddedInForm: true)
                }
            }

            if settings.enableTimers {
                Section("Durations & Modes") {
                    HStack {
                        Text("Default Work")
                        Spacer()
                        PreferencesSegmentedControl(
                            options: focusOptions,
                            selection: settings.timersDefaultMinutes,
                            title: { "\($0)m" }
                        ) { settings.timersDefaultMinutes = $0 }
                    }

                    HStack {
                        Text("Default Break")
                        Spacer()
                        PreferencesSegmentedControl(
                            options: breakOptions,
                            selection: settings.timersBreakMinutes,
                            title: { "\($0)m" }
                        ) { settings.timersBreakMinutes = $0 }
                    }

                    moduleHintText("Switch seamlessly between Focus, one-shot Timer, and Stopwatch modes inside the Timers tab.")
                }

                Section("Work Mode") {
                    Toggle("Work Mode", isOn: $settings.workModeEnabled)
                        .pointerOnHover()

                    if settings.workModeEnabled {
                        HStack {
                            Text("Start Hour")
                            Spacer()
                            PreferencesSegmentedControl(
                                options: workStartHourOptions,
                                selection: settings.workModeStartHour,
                                title: { String(format: "%02d:00", $0) }
                            ) { settings.workModeStartHour = $0 }
                        }

                        HStack {
                            Text("End Hour")
                            Spacer()
                            PreferencesSegmentedControl(
                                options: workEndHourOptions,
                                selection: settings.workModeEndHour,
                                title: { String(format: "%02d:00", $0) }
                            ) { settings.workModeEndHour = $0 }
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            Text("Active Days")
                            HStack(spacing: 5) {
                                ForEach(weekdayChips, id: \.id) { day in
                                    let isSelected = settings.workModeActiveDays.contains(day.id)
                                    Button {
                                        var updated = settings.workModeActiveDays
                                        if isSelected {
                                            updated.remove(day.id)
                                        } else {
                                            updated.insert(day.id)
                                        }
                                        settings.workModeActiveDays = updated
                                    } label: {
                                        Text(day.label)
                                            .font(.system(size: 10.5, weight: .semibold))
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 4)
                                    }
                                    .buttonStyle(HoverCapsuleButtonStyle(
                                        normalBackground: isSelected ? Color.accentColor : Color.secondary.opacity(0.14),
                                        hoverBackground: isSelected ? Color.accentColor.opacity(0.86) : Color.secondary.opacity(0.24),
                                        normalForeground: isSelected ? .white : .primary.opacity(0.8),
                                        hoverForeground: isSelected ? .white : .primary
                                    ))
                                    .pointerOnHover()
                                }
                            }
                        }

                        moduleHintText("Defines your scheduled active window for background reminders like Eye Rest.")
                    }
                }

                if settings.workModeEnabled {
                    Section("Lunch Break") {
                        Toggle("Lunch Break", isOn: $settings.workModeLunchBreakEnabled)
                            .pointerOnHover()

                        if settings.workModeLunchBreakEnabled {
                            HStack {
                                Text("Start")
                                Spacer()
                                PreferencesSegmentedControl(
                                    options: lunchStartMinuteOptions,
                                    selection: settings.workModeLunchBreakStartMinutes,
                                    title: formatMinutesHHMM
                                ) { settings.workModeLunchBreakStartMinutes = $0 }
                            }

                            HStack {
                                Text("End")
                                Spacer()
                                PreferencesSegmentedControl(
                                    options: lunchEndMinuteOptions,
                                    selection: settings.workModeLunchBreakEndMinutes,
                                    title: formatMinutesHHMM
                                ) { settings.workModeLunchBreakEndMinutes = $0 }
                            }

                            let diffMinutes = settings.workModeLunchBreakEndMinutes - settings.workModeLunchBreakStartMinutes
                            if diffMinutes > 0 {
                                moduleHintText("Duration: \(formatDurationMinutes(diffMinutes)) — pauses Eye Rest reminders during your lunch break and resumes afterward.")
                            } else {
                                Text("End time must be later than Start time for Lunch Break to pause Eye Rest.")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(.orange)
                            }
                        }
                    }
                }

                Section("Eye Rest") {
                    Toggle("Eye Rest", isOn: $settings.eyeRestEnabled)
                        .pointerOnHover()

                    if settings.eyeRestEnabled && !settings.workModeEnabled {
                        Text("Turn on Work Mode to start scheduled reminders.")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.orange)
                    }

                    if settings.eyeRestEnabled {
                        HStack {
                            Text("Interval")
                            Spacer()
                            PreferencesSegmentedControl(
                                options: eyeRestIntervalOptions,
                                selection: settings.eyeRestIntervalMinutes,
                                title: { "\($0)m" }
                            ) { settings.eyeRestIntervalMinutes = $0 }
                        }

                        HStack {
                            Text("Rest Duration")
                            Spacer()
                            PreferencesSegmentedControl(
                                options: eyeRestDurationOptions,
                                selection: settings.eyeRestDurationSeconds,
                                title: { "\($0)s" }
                            ) { settings.eyeRestDurationSeconds = $0 }
                        }
                    }
                }

                Section("Alerts & Display") {
                    Toggle("Notification Alert", isOn: $settings.timersNotificationAlert)
                        .pointerOnHover()
                    Toggle("Notification Sound", isOn: $settings.timersNotificationSound)
                        .disabled(!settings.timersNotificationAlert)
                        .pointerOnHover()
                    Toggle("Show on Collapse", isOn: $settings.timersShowCollapsedCountdown)
                        .pointerOnHover()
                }

                Section("Glow Effects") {
                    Toggle("Show Glow on Reminder", isOn: $settings.timersShowNotchGlow)
                        .pointerOnHover()
                    if settings.timersShowNotchGlow {
                        glowColorPicker("Focus Glow", selection: $settings.timersPomodoroGlowColor)
                        glowColorPicker("Timer Glow", selection: $settings.timersCountdownGlowColor)
                        glowColorPicker("Stopwatch Glow", selection: $settings.timersStopwatchGlowColor)
                        if settings.eyeRestEnabled {
                            glowColorPicker("Eye Rest Glow", selection: $settings.eyeRestGlowColor)
                        }
                    }
                }
            }

            if permissions.isNotificationsGranted {
                Section {
                    PermissionCardView(kind: .notifications, embeddedInForm: true)
                }
            }
        }
        .formStyle(.grouped)
        .padding(.horizontal, 6)
        .animation(preferencesDisclosureAnimation, value: settings.enableTimers)
        .animation(preferencesDisclosureAnimation, value: settings.workModeEnabled)
        .animation(preferencesDisclosureAnimation, value: settings.workModeLunchBreakEnabled)
        .animation(preferencesDisclosureAnimation, value: settings.eyeRestEnabled)
        .animation(preferencesDisclosureAnimation, value: settings.timersShowNotchGlow)
    }

    private func formatMinutesHHMM(_ totalMinutes: Int) -> String {
        let clamped = max(0, totalMinutes)
        return String(format: "%02d:%02d", clamped / 60, clamped % 60)
    }

    private func formatDurationMinutes(_ totalMinutes: Int) -> String {
        let hours = totalMinutes / 60
        let mins = totalMinutes % 60
        if hours > 0 && mins > 0 {
            return "\(hours)h \(mins)m"
        } else if hours > 0 {
            return "\(hours)h"
        }
        return "\(mins)m"
    }
}

struct MirrorModulePreferencesView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject private var permissions = PermissionsManager.shared

    var body: some View {
        Form {
            Section("Module") {
                Toggle("Enable Mirror", isOn: Binding(
                    get: { settings.enableMirror },
                    set: { newValue in
                        settings.enableMirror = newValue
                        if newValue && permissions.isCameraNotDetermined {
                            permissions.requestCamera()
                        }
                    }
                ))
                .pointerOnHover()
            }

            if !permissions.isCameraGranted {
                Section {
                    PermissionCardView(kind: .camera, embeddedInForm: true)
                }
            }

            if settings.enableMirror {
                Section("Preview") {
                    Toggle("Horizontal Mirroring", isOn: $settings.mirrorHorizontalFlip)
                        .pointerOnHover()
                    Toggle("Keep Pop Out window always on top", isOn: $settings.mirrorPopOutAlwaysOnTop)
                        .pointerOnHover()
                }

                Section("Privacy & Lifecycle") {
                    moduleHintText("The camera only activates while the Mirror tab or Pop Out window is open. Switching tabs, collapsing the notch, or closing the Pop Out window stops the camera immediately.")
                }
            }

            if permissions.isCameraGranted {
                Section {
                    PermissionCardView(kind: .camera, embeddedInForm: true)
                }
            }
        }
        .formStyle(.grouped)
        .padding(.horizontal, 6)
        .animation(preferencesDisclosureAnimation, value: settings.enableMirror)
    }
}

struct HydrationModulePreferencesView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject private var permissions = PermissionsManager.shared

    private let goalOptions = [4, 6, 8, 10, 12]
    private let intervalOptions = [15, 30, 45, 60, 90]
    private let startHourOptions = [6, 7, 8, 9, 10]
    private let endHourOptions = [16, 17, 18, 20, 22]

    var body: some View {
        Form {
            Section("Module") {
                Toggle("Enable Hydration", isOn: $settings.enableHydration)
                    .pointerOnHover()

                if settings.enableHydration {
                    showInNotchBarToggle(for: .hydration, settings: settings)
                }
            }

            if !permissions.isNotificationsGranted {
                Section {
                    PermissionCardView(kind: .notifications, embeddedInForm: true)
                }
            }

            if settings.enableHydration {
                Section("Daily Goal & Reminder") {
                    HStack {
                        Text("Daily Goal (glasses)")
                        Spacer()
                        PreferencesSegmentedControl(
                            options: goalOptions,
                            selection: settings.hydrationDailyGoal,
                            title: { "\($0)" }
                        ) { settings.hydrationDailyGoal = $0 }
                    }

                    HStack {
                        Text("Reminder")
                        Spacer()
                        PreferencesSegmentedControl(
                            options: intervalOptions,
                            selection: settings.hydrationIntervalMinutes,
                            title: { "\($0)m" }
                        ) { settings.hydrationIntervalMinutes = $0 }
                    }
                }

                Section("Active Hours") {
                    HStack {
                        Text("Start Hour")
                        Spacer()
                        PreferencesSegmentedControl(
                            options: startHourOptions,
                            selection: settings.hydrationStartHour,
                            title: { String(format: "%02d:00", $0) }
                        ) { settings.hydrationStartHour = $0 }
                    }

                    HStack {
                        Text("End Hour")
                        Spacer()
                        PreferencesSegmentedControl(
                            options: endHourOptions,
                            selection: settings.hydrationEndHour,
                            title: { String(format: "%02d:00", $0) }
                        ) { settings.hydrationEndHour = $0 }
                    }

                    moduleHintText("Reminders only trigger during your active working hours and reset automatically at midnight.")
                    if settings.hydrationStartHour >= settings.hydrationEndHour {
                        Text("Start Hour must be earlier than End Hour for reminders to trigger.")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.orange)
                    }
                }

                Section("Alerts & Display") {
                    Toggle("Notification Alert", isOn: $settings.hydrationNotificationAlert)
                        .pointerOnHover()
                    Toggle("Notification Sound", isOn: $settings.hydrationNotificationSound)
                        .disabled(!settings.hydrationNotificationAlert)
                        .pointerOnHover()
                }

                Section("Glow Effects") {
                    Toggle("Show Glow on Reminder", isOn: $settings.hydrationShowNotchGlow)
                        .pointerOnHover()
                    if settings.hydrationShowNotchGlow {
                        glowColorPicker("Glow Color", selection: $settings.hydrationGlowColor)
                    }
                }
            }

            if permissions.isNotificationsGranted {
                Section {
                    PermissionCardView(kind: .notifications, embeddedInForm: true)
                }
            }
        }
        .formStyle(.grouped)
        .padding(.horizontal, 6)
        .animation(preferencesDisclosureAnimation, value: settings.enableHydration)
        .animation(preferencesDisclosureAnimation, value: settings.hydrationShowNotchGlow)
    }
}

struct TeleprompterModulePreferencesView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var store: TeleprompterStore
    @State private var surfaceToken = NSObject()

    var body: some View {
        Form {
            Section("Module") {
                Toggle("Enable Teleprompter", isOn: $settings.enableTeleprompter)
                    .pointerOnHover()
            }

            if settings.enableTeleprompter {
                Section("Reading Defaults") {
                    HStack {
                        Text("Default Scroll Speed")
                            .frame(width: 140, alignment: .leading)
                        Slider(
                            value: Binding(
                                get: { Double(store.nearestWPMPresetIndex) },
                                set: { newValue in
                                    let idx = max(0, min(TeleprompterStore.wpmPresets.count - 1, Int(newValue.rounded())))
                                    store.setWPM(TeleprompterStore.wpmPresets[idx])
                                }
                            ),
                            in: 0...Double(TeleprompterStore.wpmPresets.count - 1),
                            step: 1
                        )
                        Text("\(store.estimatedWPM) WPM")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: 64, alignment: .trailing)
                    }

                    HStack {
                        Text("Default Font Size")
                            .frame(width: 140, alignment: .leading)
                        Slider(
                            value: Binding(
                                get: { Double(store.nearestFontSizePresetIndex) },
                                set: { newValue in
                                    let idx = max(0, min(TeleprompterStore.fontSizePresets.count - 1, Int(newValue.rounded())))
                                    store.setFontSize(TeleprompterStore.fontSizePresets[idx])
                                }
                            ),
                            in: 0...Double(TeleprompterStore.fontSizePresets.count - 1),
                            step: 1
                        )
                        Text("\(Int(store.fontSize)) pt")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: 64, alignment: .trailing)
                    }

                    Toggle("Keep Pop Out window always on top", isOn: $settings.teleprompterPopOutAlwaysOnTop)
                        .pointerOnHover()

                    moduleHintText("Shortcuts: Spacebar to Play/Pause, Up/Down Arrow keys to manually scroll line-by-line (automatically pauses auto-scroll).")
                }

                Section("Script Library") {
                    HStack {
                        Text("Saved Scripts")
                        Spacer()
                        Button {
                            let unpinned = store.manager.unpinnedCount
                            guard unpinned > 0 else { return }
                            DispatchQueue.main.async {
                                NotchNativeAlert.confirm(
                                    title: "Clear Unpinned Scripts?",
                                    message: "Permanently removes \(unpinned) unpinned script\(unpinned == 1 ? "" : "s"). Pinned scripts will be kept.",
                                    confirmTitle: "Clear Unpinned"
                                ) {
                                    store.clearUnpinnedScripts()
                                }
                            }
                        } label: {
                            Text("Clear Unpinned")
                                .font(.system(size: 11.5, weight: .semibold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 5)
                        }
                        .buttonStyle(HoverCapsuleButtonStyle(
                            normalBackground: store.manager.unpinnedCount > 0 ? Color.red.opacity(0.14) : Color.secondary.opacity(0.08),
                            hoverBackground: Color.red.opacity(0.85),
                            normalForeground: store.manager.unpinnedCount > 0 ? .red : .secondary,
                            hoverForeground: .white
                        ))
                        .disabled(store.manager.unpinnedCount == 0)
                    }

                    moduleHintText("Currently storing \(store.scripts.count) script\(store.scripts.count == 1 ? "" : "s") (\(store.manager.pinnedCount) pinned) locally in Application Support. Clear Unpinned never deletes pinned scripts.")
                }
            }
        }
        .formStyle(.grouped)
        .padding(.horizontal, 6)
        .animation(preferencesDisclosureAnimation, value: settings.enableTeleprompter)
        .onAppear {
            store.setSurfaceActive(true, id: ObjectIdentifier(surfaceToken))
        }
        .onDisappear {
            store.setSurfaceActive(false, id: ObjectIdentifier(surfaceToken))
        }
    }
}

struct PrayerTimesModulePreferencesView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject private var permissions = PermissionsManager.shared
    @ObservedObject var store: PrayerTimesStore

    @State private var showCityPicker = false
    @State private var citySearchQuery = ""
    @State private var loadedCities: [PrayerCity] = []
    @State private var latitudeText = ""
    @State private var longitudeText = ""

    private let reminderOptions = [0, 5, 10]

    private var filteredCities: [PrayerCity] {
        let query = citySearchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return loadedCities }
        return loadedCities.filter {
            $0.name.localizedCaseInsensitiveContains(query) ||
            $0.country.localizedCaseInsensitiveContains(query)
        }
    }

    private var groupedFilteredCities: [(province: String, cities: [PrayerCity])] {
        var result: [(province: String, cities: [PrayerCity])] = []
        var indexByProvince: [String: Int] = [:]

        for city in filteredCities {
            if let idx = indexByProvince[city.country] {
                result[idx].cities.append(city)
            } else {
                indexByProvince[city.country] = result.count
                result.append((province: city.country, cities: [city]))
            }
        }
        return result
    }

    var body: some View {
        Form {
            Section("Module") {
                Toggle("Enable Prayer Times", isOn: $settings.enablePrayerTimes)
                    .pointerOnHover()

                if settings.enablePrayerTimes {
                    showInNotchBarToggle(for: .prayerTimes, settings: settings)
                }
            }

            if !permissions.isNotificationsGranted {
                Section {
                    PermissionCardView(kind: .notifications, embeddedInForm: true)
                }
            }

            if settings.enablePrayerTimes {
                Section("Location") {
                    HStack {
                        Text("Selected City")
                        Spacer()
                        Button {
                            showCityPicker = true
                        } label: {
                            HStack(spacing: 6) {
                                Text(store.selectedCity.displayLabel)
                                    .lineLimit(1)
                                Image(systemName: "chevron.up.chevron.down")
                                    .font(.system(size: 10))
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                        }
                        .buttonStyle(.bordered)
                        .disabled(settings.prayerUseCustomCoordinates)
                        .pointerOnHover()
                        .popover(isPresented: $showCityPicker, arrowEdge: .bottom) {
                            cityPickerPopover
                        }
                    }

                    Toggle("Custom Coordinates", isOn: $settings.prayerUseCustomCoordinates)
                        .pointerOnHover()

                    if settings.prayerUseCustomCoordinates {
                        HStack(spacing: 10) {
                            TextField("Latitude", text: $latitudeText)
                                .textFieldStyle(.roundedBorder)
                            TextField("Longitude", text: $longitudeText)
                                .textFieldStyle(.roundedBorder)
                            Button("Apply") {
                                applyCustomCoordinates()
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                            .pointerOnHover()
                        }
                        moduleHintText("Uses your Mac's current system time zone. Latitude must be between -66 and 66.")
                    } else {
                        moduleHintText("Calculated strictly offline using solar geometry. No GPS, Location Services, or internet access is used.")
                    }
                }

                Section("Calculation Method") {
                    Picker("Method", selection: Binding(
                        get: { settings.prayerCalculationMethod },
                        set: { newValue in
                            guard newValue != settings.prayerCalculationMethod else { return }
                            DispatchQueue.main.async {
                                settings.prayerCalculationMethod = newValue
                            }
                        }
                    )) {
                        ForEach(PrayerCalculationMethod.allCases) { method in
                            Text(method.fullName).tag(method)
                        }
                    }
                    .pickerStyle(.menu)

                    moduleHintText(settings.prayerCalculationMethod.methodDescription)
                }

                Section("Alerts & Display") {
                    HStack {
                        Text("Remind Before")
                        Spacer()
                        PreferencesSegmentedControl(
                            options: reminderOptions,
                            selection: settings.prayerReminderOffsetMinutes,
                            title: { $0 == 0 ? "At Time" : "\($0)m" }
                        ) { settings.prayerReminderOffsetMinutes = $0 }
                    }

                    Toggle("Notification Alert", isOn: $settings.prayerNotificationAlert)
                        .pointerOnHover()
                    Toggle("Notification Sound", isOn: $settings.prayerNotificationSound)
                        .disabled(!settings.prayerNotificationAlert)
                        .pointerOnHover()
                    Toggle("Show on Collapse", isOn: $settings.prayerShowCollapsedIndicator)
                        .pointerOnHover()

                    if settings.prayerShowCollapsedIndicator {
                        HStack {
                            Text("Show Before")
                            Spacer()
                            PreferencesSegmentedControl(
                                options: [10, 30, 60],
                                selection: settings.prayerCollapsedLeadMinutes,
                                title: { "\($0)m" }
                            ) { settings.prayerCollapsedLeadMinutes = $0 }
                        }

                        HStack {
                            Text("Time Display")
                            Spacer()
                            PreferencesSegmentedControl(
                                options: Array(PrayerCollapsedDisplayMode.allCases),
                                selection: settings.prayerCollapsedDisplayMode,
                                title: \.displayName
                            ) { settings.prayerCollapsedDisplayMode = $0 }
                        }
                    }
                }

                Section("Glow Effects") {
                    Toggle("Show Glow on Reminder", isOn: $settings.prayerShowNotchGlow)
                        .pointerOnHover()
                    if settings.prayerShowNotchGlow {
                        glowColorPicker("Glow Color", selection: $settings.prayerGlowColor)
                    }
                }
            }

            if permissions.isNotificationsGranted {
                Section {
                    PermissionCardView(kind: .notifications, embeddedInForm: true)
                }
            }
        }
        .formStyle(.grouped)
        .padding(.horizontal, 6)
        .animation(preferencesDisclosureAnimation, value: settings.enablePrayerTimes)
        .animation(preferencesDisclosureAnimation, value: settings.prayerUseCustomCoordinates)
        .animation(preferencesDisclosureAnimation, value: settings.prayerShowCollapsedIndicator)
        .animation(preferencesDisclosureAnimation, value: settings.prayerShowNotchGlow)
        .onAppear {
            latitudeText = String(format: "%.4f", settings.prayerCustomLatitude)
            longitudeText = String(format: "%.4f", settings.prayerCustomLongitude)
        }
        .onChange(of: showCityPicker) { _, isOpen in
            if isOpen {
                if loadedCities.isEmpty {
                    loadedCities = PrayerCity.loadAllCities()
                }
            } else {
                loadedCities = []
            }
        }
    }

    private var cityPickerPopover: some View {
        VStack(spacing: 8) {
            TextField("Search city...", text: $citySearchQuery)
                .textFieldStyle(.roundedBorder)
                .padding(.horizontal, 10)
                .padding(.top, 10)

            Divider()

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2, pinnedViews: [.sectionHeaders]) {
                    ForEach(groupedFilteredCities, id: \.province) { group in
                        Section {
                            ForEach(group.cities) { city in
                                let isSelected = city.id == settings.prayerCityID && !settings.prayerUseCustomCoordinates
                                Button {
                                    store.selectCity(city)
                                    showCityPicker = false
                                    citySearchQuery = ""
                                } label: {
                                    HStack {
                                        Text(city.name)
                                            .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
                                        Spacer()
                                        if isSelected {
                                            Image(systemName: "checkmark")
                                                .font(.system(size: 11, weight: .semibold))
                                                .foregroundStyle(Color.accentColor)
                                        }
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(
                                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            .fill(isSelected ? Color.accentColor.opacity(0.14) : Color.clear)
                                    )
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .pointerOnHover()
                            }
                        } header: {
                            Text(group.province.uppercased())
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.secondary)
                                .tracking(0.5)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(.bar)
                        }
                    }

                    if filteredCities.isEmpty {
                        Text("No matching cities.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(14)
                    }
                }
                .padding(.horizontal, 6)
                .padding(.bottom, 8)
            }
        }
        .frame(width: 280, height: 300)
    }

    private func applyCustomCoordinates() {
        let lat = Double(latitudeText.trimmingCharacters(in: .whitespaces))
        let lon = Double(longitudeText.trimmingCharacters(in: .whitespaces))
        if let lat, lat.isFinite {
            settings.prayerCustomLatitude = max(-66.0, min(66.0, lat))
            latitudeText = String(format: "%.4f", settings.prayerCustomLatitude)
        }
        if let lon, lon.isFinite {
            settings.prayerCustomLongitude = max(-180.0, min(180.0, lon))
            longitudeText = String(format: "%.4f", settings.prayerCustomLongitude)
        }
        store.recalculateIfNeeded(force: true)
    }
}

struct ModulesOrderPreferencesView: View {
    @ObservedObject var settings: AppSettings
    @State private var leftModules: [NotchModule] = []
    @State private var rightModules: [NotchModule] = []
    @State private var draggedModule: NotchModule?
    @State private var hoveredTargetModule: NotchModule?
    @State private var hoveredContainerIsLeft: Bool?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Drag modules freely within or across Left and Right sides. Settings stays pinned on the right.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 16)
                .padding(.top, 12)

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    sideGroupCard(
                        title: "Left Side",
                        modules: leftModules,
                        isLeft: true
                    )

                    sideGroupCard(
                        title: "Right Side",
                        modules: rightModules,
                        isLeft: false
                    )
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
            }

            HStack {
                Spacer()
                Button("Reset Default Order") {
                    let defaults = NotchModule.defaultOrder
                    leftModules = Array(defaults.prefix(5))
                    rightModules = Array(defaults.dropFirst(5))
                    persistOrder()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .pointerOnHover()
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
            }
        }
        .onAppear {
            loadGroups()
            NotificationCenter.default.post(
                name: .notchMenuOrderPreviewChanged,
                object: nil,
                userInfo: ["active": true]
            )
        }
        .onDisappear {
            NotificationCenter.default.post(
                name: .notchMenuOrderPreviewChanged,
                object: nil,
                userInfo: ["active": false]
            )
        }
    }

    private func sideGroupCard(title: String, modules: [NotchModule], isLeft: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)

            VStack(spacing: 4) {
                ForEach(modules) { module in
                    VStack(spacing: 2) {
                        if hoveredTargetModule == module, draggedModule != module {
                            dropIndicatorLine
                        }

                        moduleOrderRow(module: module, isLeft: isLeft)
                            .opacity(draggedModule == module ? 0.45 : 1.0)
                    }
                    .onDrag {
                        draggedModule = module
                        return NSItemProvider(object: module.rawValue as NSString)
                    }
                    .onDrop(
                        of: [.text],
                        delegate: ModuleOrderDropDelegate(
                            targetModule: module,
                            targetIsLeft: isLeft,
                            draggedModule: $draggedModule,
                            hoveredTargetModule: $hoveredTargetModule,
                            hoveredContainerIsLeft: $hoveredContainerIsLeft,
                            leftModules: $leftModules,
                            rightModules: $rightModules,
                            onPersist: persistOrder
                        )
                    )
                }

                if hoveredContainerIsLeft == isLeft, hoveredTargetModule == nil, draggedModule != nil {
                    dropIndicatorLine
                }

                if !isLeft {
                    pinnedSettingsRow
                } else if modules.isEmpty {
                    Text("Drop a module here")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                }
            }
            .padding(8)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor).opacity(0.75))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(
                        hoveredContainerIsLeft == isLeft && hoveredTargetModule == nil ? Color.accentColor.opacity(0.65) : Color.secondary.opacity(0.18),
                        lineWidth: hoveredContainerIsLeft == isLeft && hoveredTargetModule == nil ? 1.25 : 0.75
                    )
            )
            .onDrop(
                of: [.text],
                delegate: ModuleOrderDropDelegate(
                    targetModule: nil,
                    targetIsLeft: isLeft,
                    draggedModule: $draggedModule,
                    hoveredTargetModule: $hoveredTargetModule,
                    hoveredContainerIsLeft: $hoveredContainerIsLeft,
                    leftModules: $leftModules,
                    rightModules: $rightModules,
                    onPersist: persistOrder
                )
            )
        }
    }

    private var pinnedSettingsRow: some View {
        HStack(spacing: 10) {
            Image(systemName: "lock.fill")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(.secondary.opacity(0.6))

            Image(systemName: "gearshape.fill")
                .font(.system(size: 13, weight: .semibold))
                .frame(width: 20)

            Text("Settings")
                .font(.system(size: 12.5, weight: .medium))

            Spacer()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Color.primary.opacity(0.03))
        )
    }

    private var dropIndicatorLine: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(Color.accentColor)
                .frame(width: 6, height: 6)
            Capsule()
                .fill(Color.accentColor)
                .frame(height: 2)
        }
        .padding(.horizontal, 4)
        .transition(.opacity)
    }

    private func moduleOrderRow(module: NotchModule, isLeft: Bool) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "line.3.horizontal")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)

            Image(systemName: module.systemImage)
                .font(.system(size: 13, weight: .semibold))
                .frame(width: 20)

            Text(module.title)
                .font(.system(size: 12.5, weight: .medium))

            Spacer()

            if settings.isEnabled(module) && !settings.isShownInNotchBar(module) {
                Text("Hidden")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.secondary.opacity(0.16)))
            }

            if module == .shelf {
                Image(systemName: "lock.fill")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.secondary.opacity(0.6))
            } else {
                Toggle("", isOn: Binding(
                    get: { settings.isEnabled(module) },
                    set: { settings.setEnabled($0, for: module) }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Color.primary.opacity(0.04))
        )
        .contentShape(Rectangle())
    }

    private func loadGroups() {
        let all = settings.orderedModules
        leftModules = settings.leftSideModules(from: all)
        rightModules = settings.rightSideModules(from: all)
    }

    private func persistOrder() {
        settings.leftMenuCount = leftModules.count
        settings.updateModuleOrder(leftModules + rightModules)
    }
}

private struct ModuleOrderDropDelegate: DropDelegate {
    let targetModule: NotchModule?
    let targetIsLeft: Bool
    @Binding var draggedModule: NotchModule?
    @Binding var hoveredTargetModule: NotchModule?
    @Binding var hoveredContainerIsLeft: Bool?
    @Binding var leftModules: [NotchModule]
    @Binding var rightModules: [NotchModule]
    let onPersist: () -> Void

    func dropEntered(info: DropInfo) {
        guard let dragged = draggedModule, dragged != targetModule else { return }

        let sourceIsLeft = leftModules.contains(dragged)
        let sourceIsRight = rightModules.contains(dragged)
        guard sourceIsLeft || sourceIsRight else { return }

        withAnimation(.easeInOut(duration: 0.12)) {
            hoveredContainerIsLeft = targetIsLeft
            hoveredTargetModule = targetModule
        }
    }

    func dropExited(info: DropInfo) {
        withAnimation(.easeInOut(duration: 0.1)) {
            if let targetModule, hoveredTargetModule == targetModule {
                hoveredTargetModule = nil
            } else if targetModule == nil, hoveredContainerIsLeft == targetIsLeft {
                hoveredContainerIsLeft = nil
            }
        }
    }

    func performDrop(info: DropInfo) -> Bool {
        defer {
            draggedModule = nil
            hoveredTargetModule = nil
            hoveredContainerIsLeft = nil
        }

        guard let dragged = draggedModule, dragged != targetModule else { return false }

        let sourceIsLeft = leftModules.contains(dragged)
        let sourceIsRight = rightModules.contains(dragged)
        guard sourceIsLeft || sourceIsRight else { return false }

        withAnimation(.easeInOut(duration: 0.14)) {
            if sourceIsLeft, let idx = leftModules.firstIndex(of: dragged) {
                leftModules.remove(at: idx)
            } else if sourceIsRight, let idx = rightModules.firstIndex(of: dragged) {
                rightModules.remove(at: idx)
            }

            if targetIsLeft {
                if let targetModule, let targetIndex = leftModules.firstIndex(of: targetModule) {
                    leftModules.insert(dragged, at: targetIndex)
                } else {
                    leftModules.append(dragged)
                }
            } else {
                if let targetModule, let targetIndex = rightModules.firstIndex(of: targetModule) {
                    rightModules.insert(dragged, at: targetIndex)
                } else {
                    rightModules.append(dragged)
                }
            }
            onPersist()
        }
        return true
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }
}

struct BatteryModulePreferencesView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject private var permissions = PermissionsManager.shared

    private let lowThresholds = [10, 15, 20, 25, 30]
    private let fullThresholds = [80, 85, 90, 95, 100]

    var body: some View {
        Form {
            Section("Module") {
                Toggle("Enable Battery", isOn: $settings.enableBattery)
                    .pointerOnHover()

                if settings.enableBattery {
                    showInNotchBarToggle(for: .battery, settings: settings)
                }
            }

            if !permissions.isNotificationsGranted {
                Section {
                    PermissionCardView(kind: .notifications, embeddedInForm: true)
                }
            }

            if settings.enableBattery {
                Section("Smart Alerts") {
                    Toggle("Low Battery Alert", isOn: $settings.batteryLowAlertEnabled)
                        .pointerOnHover()
                    if settings.batteryLowAlertEnabled {
                        HStack {
                            Text("Low Battery Threshold")
                            Spacer()
                            PreferencesSegmentedControl(
                                options: lowThresholds,
                                selection: settings.batteryLowAlertThreshold,
                                title: { "\($0)%" }
                            ) { settings.batteryLowAlertThreshold = $0 }
                        }
                    }

                    Toggle("Full Charge Alert", isOn: $settings.batteryFullAlertEnabled)
                        .pointerOnHover()
                    if settings.batteryFullAlertEnabled {
                        HStack {
                            Text("Full Charge Threshold")
                            Spacer()
                            PreferencesSegmentedControl(
                                options: fullThresholds,
                                selection: settings.batteryFullAlertThreshold,
                                title: { "\($0)%" }
                            ) { settings.batteryFullAlertThreshold = $0 }
                        }
                    }
                }

                Section("Metrics") {
                    Toggle("Show Detailed Metrics", isOn: $settings.batteryShowDetailedMetrics)
                        .pointerOnHover()
                    moduleHintText("Detailed metrics include Power Draw, Cycle Count, and Power Source when supported by your Mac.")
                }

                Section("Alerts & Display") {
                    Toggle("Notification Alert", isOn: $settings.batteryNotificationAlert)
                        .pointerOnHover()
                    Toggle("Notification Sound", isOn: $settings.batteryNotificationSound)
                        .disabled(!settings.batteryNotificationAlert)
                        .pointerOnHover()
                    Toggle("Show on Collapse", isOn: $settings.batteryShowCollapsedIndicator)
                        .pointerOnHover()
                }

                Section("Glow Effects") {
                    Toggle("Show Glow on Reminder", isOn: $settings.batteryShowNotchGlow)
                        .pointerOnHover()
                    if settings.batteryShowNotchGlow {
                        glowColorPicker("Low Battery Glow", selection: $settings.batteryLowGlowColor)
                        glowColorPicker("Full Charge Glow", selection: $settings.batteryFullGlowColor)
                    }
                }
            }

            if permissions.isNotificationsGranted {
                Section {
                    PermissionCardView(kind: .notifications, embeddedInForm: true)
                }
            }
        }
        .formStyle(.grouped)
        .padding(.horizontal, 6)
        .animation(preferencesDisclosureAnimation, value: settings.enableBattery)
        .animation(preferencesDisclosureAnimation, value: settings.batteryLowAlertEnabled)
        .animation(preferencesDisclosureAnimation, value: settings.batteryFullAlertEnabled)
        .animation(preferencesDisclosureAnimation, value: settings.batteryShowNotchGlow)
    }
}

private func showInNotchBarToggle(for module: NotchModule, settings: AppSettings) -> some View {
    VStack(alignment: .leading, spacing: 2) {
        Toggle("Show in Notch Bar", isOn: Binding(
            get: { settings.isShownInNotchBar(module) },
            set: { settings.setShownInNotchBar(module, $0) }
        ))
        .pointerOnHover()

        Text("When off, \(module.title) keeps running in the background (alerts, reminders, or history still work) without taking up an icon in the notch bar.")
            .font(.system(size: 11, weight: .regular))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

private func moduleHintText(_ text: String) -> some View {
    Text(text)
        .font(.system(size: 11, weight: .regular))
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
}

private func glowColorPicker(_ title: String, selection: Binding<GlowColorPreset>) -> some View {
    Picker(title, selection: Binding(
        get: { selection.wrappedValue },
        set: { newValue in
            guard newValue != selection.wrappedValue else { return }
            DispatchQueue.main.async {
                selection.wrappedValue = newValue
            }
        }
    )) {
        ForEach(GlowColorPreset.allCases) { preset in
            Text(preset.displayName).tag(preset)
        }
    }
    .pickerStyle(.menu)
    .pointerOnHover()
}


struct CaffeineModulePreferencesView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject private var permissions = PermissionsManager.shared

    var body: some View {
        Form {
            Section("Module") {
                Toggle("Enable Caffeine", isOn: $settings.enableCaffeine)
                    .pointerOnHover()
            }

            if !permissions.isNotificationsGranted {
                Section {
                    PermissionCardView(kind: .notifications, embeddedInForm: true)
                }
            }

            if settings.enableCaffeine {
                Section("Defaults") {
                    HStack {
                        Text("Default Duration")
                        Spacer()
                        PreferencesSegmentedControl(
                            options: Array(CaffeineDuration.allCases),
                            selection: settings.caffeineDefaultDuration,
                            title: \.label
                        ) { settings.caffeineDefaultDuration = $0 }
                    }
                }

                Section("Battery Protection") {
                    Toggle("Auto-disable on low battery", isOn: $settings.caffeineAutoDisableOnLowBattery)
                        .pointerOnHover()

                    HStack {
                        Text("Battery threshold")
                        Spacer()
                        Text("\(settings.batteryLowAlertThreshold)%")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }

                    moduleHintText("Uses the Low Battery threshold configured in the Battery module (\(settings.batteryLowAlertThreshold)%). Automatically turns off Keep Awake when running on battery below this level.")
                    if !settings.batteryLowAlertEnabled {
                        Text("Note: Low Battery Alert is currently off in Battery, but Caffeine still uses the \(settings.batteryLowAlertThreshold)% threshold.")
                            .font(.system(size: 11, weight: .regular))
                            .foregroundStyle(.secondary.opacity(0.85))
                    }
                }

                Section("Alerts & Display") {
                    Toggle("Notification Alert", isOn: $settings.caffeineNotificationAlert)
                        .pointerOnHover()
                    Toggle("Notification Sound", isOn: $settings.caffeineNotificationSound)
                        .disabled(!settings.caffeineNotificationAlert)
                        .pointerOnHover()
                    Toggle("Show on Collapse", isOn: $settings.caffeineShowCollapsedIndicator)
                        .pointerOnHover()
                }

                Section("Glow Effects") {
                    Toggle("Show Glow on Reminder", isOn: $settings.caffeineShowNotchGlow)
                        .pointerOnHover()
                    if settings.caffeineShowNotchGlow {
                        glowColorPicker("Glow Color", selection: $settings.caffeineGlowColor)
                    }
                }
            }

            if permissions.isNotificationsGranted {
                Section {
                    PermissionCardView(kind: .notifications, embeddedInForm: true)
                }
            }
        }
        .formStyle(.grouped)
        .padding(.horizontal, 6)
        .animation(preferencesDisclosureAnimation, value: settings.enableCaffeine)
        .animation(preferencesDisclosureAnimation, value: settings.caffeineShowNotchGlow)
    }
}

struct MusicModulePreferencesView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var store: MusicStore

    private var statusColor: Color {
        switch store.adapterStatus {
        case .ready:
            return .green
        case .unavailable:
            return .orange
        case .idle, .checking:
            return .secondary
        }
    }

    private var statusLabel: String {
        switch store.adapterStatus {
        case .ready:
            return "Ready"
        case .unavailable:
            return "Unavailable on this macOS version"
        case .idle, .checking:
            return "Checking…"
        }
    }

    var body: some View {
        Form {
            Section("Module") {
                Toggle("Enable Music", isOn: $settings.musicModuleEnabled)
                    .pointerOnHover()

                if settings.musicModuleEnabled {
                    showInNotchBarToggle(for: .music, settings: settings)
                }
            }

            if settings.musicModuleEnabled {
                Section("Display") {
                    Toggle("Show in Collapsed Notch", isOn: $settings.musicShowInCollapsedNotch)
                        .pointerOnHover()
                    Toggle("Auto-hide Collapsed Indicator When Paused", isOn: $settings.musicAutoHideWhenPaused)
                        .disabled(!settings.musicShowInCollapsedNotch)
                        .pointerOnHover()

                    moduleHintText("Shows album artwork and an equalizer visualizer in the collapsed notch, automatically hiding 15 seconds after playback pauses.")
                }

                Section("Appearance & Glow") {
                    Toggle("Match Album Artwork Color", isOn: $settings.musicUseAlbumAccent)
                        .pointerOnHover()
                    glowColorPicker("Glow Color", selection: $settings.musicGlowColor)

                    moduleHintText("Used when Match Album Artwork Color is off or when the active media provides no artwork.")

                    Toggle("Fetch HD Artwork Fallback (iTunes)", isOn: $settings.musicHDArtworkEnabled)
                        .pointerOnHover()
                    moduleHintText("When enabled, fetches 600×600 cover art from iTunes Search only if the player sends low-res (< 400px) or missing artwork while Music or Fullscreen is open.")
                }

                Section("Synced Lyrics") {
                    Toggle("Enable Online Synced Lyrics", isOn: $settings.musicLyricsEnabled)
                        .pointerOnHover()
                    moduleHintText("Opt-in only. Queries lrclib.net by track title, artist, and duration only while Inline Lyrics or Fullscreen Lyrics is open, and caches results locally for offline reuse.")

                    if settings.musicLyricsEnabled {
                        Toggle("Show Inline Lyrics in Notch", isOn: $settings.musicShowInlineLyrics)
                            .pointerOnHover()

                        HStack {
                            Text("Max Cached Tracks")
                            Spacer()
                            PreferencesSegmentedControl(
                                options: AppSettings.musicLyricsCacheLimitPresets,
                                selection: settings.musicLyricsCacheLimit,
                                title: { "\($0)" }
                            ) { newLimit in
                                settings.musicLyricsCacheLimit = newLimit
                                store.pruneLyricsCache(to: newLimit)
                            }
                        }
                    }

                    if settings.musicLyricsEnabled || !store.savedLyricsItems.isEmpty || store.cachedLyricsCount > 0 {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("Saved Lyrics (\(store.savedLyricsItems.count))")
                                    .font(.system(size: 12, weight: .semibold))
                                    .monospacedDigit()
                                Spacer()
                                Button {
                                    let count = store.savedLyricsItems.count
                                    DispatchQueue.main.async {
                                        NotchNativeAlert.confirm(
                                            title: "Clear All Saved Lyrics?",
                                            message: "Permanently removes all \(count) cached lyrics and manual override\(count == 1 ? "" : "s"). This action cannot be undone.",
                                            confirmTitle: "Clear All"
                                        ) {
                                            store.clearLyricsCache()
                                        }
                                    }
                                } label: {
                                    Text("Clear All")
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 5)
                                }
                                .buttonStyle(HoverCapsuleButtonStyle(
                                    normalBackground: store.savedLyricsItems.isEmpty ? Color.secondary.opacity(0.08) : Color.red.opacity(0.14),
                                    hoverBackground: Color.red.opacity(0.85),
                                    normalForeground: store.savedLyricsItems.isEmpty ? .secondary : .red,
                                    hoverForeground: .white
                                ))
                                .disabled(store.savedLyricsItems.isEmpty)
                                .help("Permanently remove all locally saved lyrics and manual overrides")
                            }

                            if store.savedLyricsItems.isEmpty {
                                moduleHintText("No saved lyrics yet. Lyrics you view or pick manually are stored persistently in Application Support.")
                            } else {
                                ScrollView(.vertical, showsIndicators: true) {
                                    LazyVStack(spacing: 0) {
                                        ForEach(store.savedLyricsItems) { item in
                                            HStack(spacing: 10) {
                                                VStack(alignment: .leading, spacing: 2) {
                                                    HStack(spacing: 6) {
                                                        Text(item.title)
                                                            .font(.system(size: 12, weight: .medium))
                                                            .foregroundStyle(.primary)
                                                            .lineLimit(1)

                                                        Text(item.statusLabel)
                                                            .font(.system(size: 9.5, weight: .semibold))
                                                            .foregroundStyle(item.kind == .synced ? Color.accentColor : .secondary)
                                                            .padding(.horizontal, 5)
                                                            .padding(.vertical, 1)
                                                            .background(
                                                                Capsule()
                                                                    .fill((item.kind == .synced ? Color.accentColor : Color.secondary).opacity(0.12))
                                                            )

                                                        if item.isOverride {
                                                            Text("Override")
                                                                .font(.system(size: 9.5, weight: .semibold))
                                                                .foregroundStyle(.orange)
                                                                .padding(.horizontal, 5)
                                                                .padding(.vertical, 1)
                                                                .background(
                                                                    Capsule()
                                                                        .fill(Color.orange.opacity(0.14))
                                                                )
                                                        }
                                                    }

                                                    HStack(spacing: 5) {
                                                        Text(item.artist.isEmpty ? "Unknown Artist" : item.artist)
                                                            .lineLimit(1)
                                                        Text("·")
                                                        Text(item.formattedDuration)
                                                            .monospacedDigit()
                                                    }
                                                    .font(.system(size: 10.5))
                                                    .foregroundStyle(.secondary)
                                                }

                                                Spacer(minLength: 6)

                                                Button {
                                                    store.deleteSavedLyrics(key: item.cacheKey)
                                                } label: {
                                                    Image(systemName: "trash")
                                                        .font(.system(size: 11, weight: .medium))
                                                        .foregroundStyle(.secondary)
                                                        .frame(width: 24, height: 24)
                                                }
                                                .buttonStyle(HoverCircleIconButtonStyle(
                                                    normalBackground: Color.primary.opacity(0.05),
                                                    hoverBackground: Color.red.opacity(0.16)
                                                ))
                                                .help("Remove saved lyrics for \(item.title)")
                                            }
                                            .padding(.vertical, 6)

                                            if item.id != store.savedLyricsItems.last?.id {
                                                Divider()
                                                    .opacity(0.45)
                                            }
                                        }
                                    }
                                    .padding(.horizontal, 8)
                                }
                                .frame(maxHeight: 220)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(Color.primary.opacity(0.035))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
                                        )
                                )
                            }
                        }
                    }
                }

                Section("Status") {
                    HStack {
                        Text("Media Engine")
                        Spacer()
                        HStack(spacing: 6) {
                            Circle()
                                .fill(statusColor)
                                .frame(width: 7, height: 7)
                            Text(statusLabel)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(.secondary)
                        }
                    }

                    moduleHintText("Works offline with Apple Music, Spotify, Chrome, Safari, Arc, VLC, and other Now Playing apps without Automation or Accessibility permissions.")
                }
            }
        }
        .formStyle(.grouped)
        .padding(.horizontal, 6)
        .animation(preferencesDisclosureAnimation, value: settings.musicModuleEnabled)
        .animation(preferencesDisclosureAnimation, value: settings.musicShowInCollapsedNotch)
        .animation(preferencesDisclosureAnimation, value: settings.musicUseAlbumAccent)
        .animation(preferencesDisclosureAnimation, value: settings.musicLyricsEnabled)
        .onAppear {
            store.refreshSavedLyricsList()
        }
    }
}
