import Foundation
import SwiftUI
import UniformTypeIdentifiers

struct DropzoneModulePreferencesView: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        Form {
            Section("Status") {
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
        }
        .formStyle(.grouped)
        .padding(.horizontal, 6)
    }
}

struct ClipboardModulePreferencesView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var clipboardStore: ClipboardStore

    @State private var pendingClipboardLimit: Int?
    @State private var previousClipboardLimit: Int = 30
    @State private var showLimitReductionAlert = false
    @State private var showClearHistoryConfirmation = false

    private var removalCount: Int {
        guard let pending = pendingClipboardLimit else { return 0 }
        return max(0, clipboardStore.items.count - pending)
    }

    var body: some View {
        Form {
            Section("Module") {
                Toggle("Enable Clipboard", isOn: $settings.enableClipboard)
                    .pointerOnHover()
            }

            if settings.enableClipboard {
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
            }
        }
        .formStyle(.grouped)
        .padding(.horizontal, 6)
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

                    moduleHintText("Switch seamlessly between Pomodoro, one-shot Timer, and Stopwatch modes inside the Timers tab.")
                }

                Section("Notifications & Display") {
                    Toggle("Notification Alert", isOn: $settings.timersNotificationAlert)
                        .pointerOnHover()
                    Toggle("Notification Sound", isOn: $settings.timersNotificationSound)
                        .pointerOnHover()
                    Toggle("Show Glow on Reminder", isOn: $settings.timersShowNotchGlow)
                        .pointerOnHover()
                    if settings.timersShowNotchGlow {
                        glowColorPicker("Pomodoro Glow", selection: $settings.timersPomodoroGlowColor)
                        glowColorPicker("Timer Glow", selection: $settings.timersCountdownGlowColor)
                        glowColorPicker("Stopwatch Glow", selection: $settings.timersStopwatchGlowColor)
                        maxGlowTimePicker(selection: $settings.timersMaxGlowMinutes)
                    }
                    Toggle("Show on Collapse", isOn: $settings.timersShowCollapsedCountdown)
                        .pointerOnHover()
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
                }

                Section("Notifications & Display") {
                    Toggle("Notification Alert", isOn: $settings.hydrationNotificationAlert)
                        .pointerOnHover()
                    Toggle("Notification Sound", isOn: $settings.hydrationNotificationSound)
                        .pointerOnHover()
                    Toggle("Show Glow on Reminder", isOn: $settings.hydrationShowNotchGlow)
                        .pointerOnHover()
                    if settings.hydrationShowNotchGlow {
                        glowColorPicker("Glow Color", selection: $settings.hydrationGlowColor)
                        maxGlowTimePicker(selection: $settings.hydrationMaxGlowMinutes)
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
    }
}

struct TeleprompterModulePreferencesView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var store: TeleprompterStore

    @State private var showClearScriptConfirmation = false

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
    }
}

struct PrayerTimesModulePreferencesView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject private var permissions = PermissionsManager.shared
    @ObservedObject var store: PrayerTimesStore

    @State private var showCityPicker = false
    @State private var citySearchQuery = ""
    @State private var latitudeText = ""
    @State private var longitudeText = ""

    private let reminderOptions = [0, 5, 10]

    private var filteredCities: [PrayerCity] {
        let query = citySearchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return PrayerCity.allCities }
        return PrayerCity.allCities.filter {
            $0.name.localizedCaseInsensitiveContains(query) ||
            $0.country.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        Form {
            Section("Module") {
                Toggle("Enable Prayer Times", isOn: $settings.enablePrayerTimes)
                    .pointerOnHover()
            }

            if !permissions.isNotificationsGranted {
                Section {
                    PermissionCardView(kind: .notifications, embeddedInForm: true)
                }
            }

            if settings.enablePrayerTimes {
                Section("Location (100% Offline)") {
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

                Section("Notifications & Display") {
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
                        .pointerOnHover()
                    Toggle("Show Glow on Reminder", isOn: $settings.prayerShowNotchGlow)
                        .pointerOnHover()
                    if settings.prayerShowNotchGlow {
                        glowColorPicker("Glow Color", selection: $settings.prayerGlowColor)
                        maxGlowTimePicker(selection: $settings.prayerMaxGlowMinutes)
                    }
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
            }

            if permissions.isNotificationsGranted {
                Section {
                    PermissionCardView(kind: .notifications, embeddedInForm: true)
                }
            }
        }
        .formStyle(.grouped)
        .padding(.horizontal, 6)
        .onAppear {
            latitudeText = String(format: "%.4f", settings.prayerCustomLatitude)
            longitudeText = String(format: "%.4f", settings.prayerCustomLongitude)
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
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(filteredCities) { city in
                        let isSelected = city.id == settings.prayerCityID && !settings.prayerUseCustomCoordinates
                        Button {
                            store.selectCity(city)
                            showCityPicker = false
                            citySearchQuery = ""
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(city.name)
                                        .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
                                    Text(city.country)
                                        .font(.system(size: 10))
                                        .foregroundStyle(.secondary)
                                }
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

        if sourceIsLeft != targetIsLeft {
            let targetCount = targetIsLeft ? leftModules.count : rightModules.count
            guard targetCount < 5 else { return false }
        }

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
                        Picker("Low Battery Threshold", selection: Binding(
                            get: { settings.batteryLowAlertThreshold },
                            set: { newValue in
                                guard newValue != settings.batteryLowAlertThreshold else { return }
                                DispatchQueue.main.async {
                                    settings.batteryLowAlertThreshold = newValue
                                }
                            }
                        )) {
                            ForEach(lowThresholds, id: \.self) { value in
                                Text("\(value)%").tag(value)
                            }
                        }
                        .pickerStyle(.menu)
                    }

                    Toggle("Full Charge Alert", isOn: $settings.batteryFullAlertEnabled)
                        .pointerOnHover()
                    if settings.batteryFullAlertEnabled {
                        Picker("Full Charge Threshold", selection: Binding(
                            get: { settings.batteryFullAlertThreshold },
                            set: { newValue in
                                guard newValue != settings.batteryFullAlertThreshold else { return }
                                DispatchQueue.main.async {
                                    settings.batteryFullAlertThreshold = newValue
                                }
                            }
                        )) {
                            ForEach(fullThresholds, id: \.self) { value in
                                Text("\(value)%").tag(value)
                            }
                        }
                        .pickerStyle(.menu)
                    }
                }

                Section("Metrics & Devices") {
                    Toggle("Show Detailed Metrics", isOn: $settings.batteryShowDetailedMetrics)
                        .pointerOnHover()
                    moduleHintText("Detailed metrics include Power Draw, Cycle Count, and Power Source when supported by your Mac.")

                    Toggle("Show Bluetooth Devices", isOn: $settings.batteryShowBluetoothDevices)
                        .pointerOnHover()
                    moduleHintText("Displays battery levels for connected AirPods, keyboards, mice, and trackpads using local IOKit data (no extra permissions required).")
                }

                Section("Notifications & Display") {
                    Toggle("Notification Alert", isOn: $settings.batteryNotificationAlert)
                        .pointerOnHover()
                    Toggle("Notification Sound", isOn: $settings.batteryNotificationSound)
                        .pointerOnHover()
                    Toggle("Show Glow on Reminder", isOn: $settings.batteryShowNotchGlow)
                        .pointerOnHover()
                    if settings.batteryShowNotchGlow {
                        glowColorPicker("Low Battery Glow", selection: $settings.batteryLowGlowColor)
                        glowColorPicker("Full Charge Glow", selection: $settings.batteryFullGlowColor)
                        maxGlowTimePicker(selection: $settings.batteryMaxGlowMinutes)
                    }
                    Toggle("Show on Collapse", isOn: $settings.batteryShowCollapsedIndicator)
                        .pointerOnHover()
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
    }
}

private func maxGlowTimePicker(selection: Binding<Int>) -> some View {
    HStack {
        Text("Maximum Glow Time")
        Spacer()
        PreferencesSegmentedControl(
            options: [5, 10, 15, 20],
            selection: selection.wrappedValue,
            title: { "\($0)m" }
        ) { selection.wrappedValue = $0 }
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
                }

                Section("Notifications & Display") {
                    Toggle("Notification Alert", isOn: $settings.caffeineNotificationAlert)
                        .pointerOnHover()
                    Toggle("Notification Sound", isOn: $settings.caffeineNotificationSound)
                        .pointerOnHover()
                    Toggle("Show Glow on Reminder", isOn: $settings.caffeineShowNotchGlow)
                        .pointerOnHover()
                    if settings.caffeineShowNotchGlow {
                        glowColorPicker("Glow Color", selection: $settings.caffeineGlowColor)
                        maxGlowTimePicker(selection: $settings.caffeineMaxGlowMinutes)
                    }
                    Toggle("Show on Collapse", isOn: $settings.caffeineShowCollapsedIndicator)
                        .pointerOnHover()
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
    }
}
