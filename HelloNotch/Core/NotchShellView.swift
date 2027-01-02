import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct NotchShellView: View {
    @ObservedObject var state: NotchState
    @ObservedObject var settings: AppSettings
    @ObservedObject var shelfStore: ShelfStore
    @ObservedObject var localReceiveStore: LocalReceiveStore
    let clipboardStore: ClipboardStore
    @ObservedObject var timersStore: TimersStore
    let mirrorCameraProvider: () -> MirrorCameraManager
    let mirrorCameraIfLoaded: () -> MirrorCameraManager?
    @ObservedObject var hydrationStore: HydrationStore
    @ObservedObject var teleprompterStore: TeleprompterStore
    @ObservedObject var prayerTimesStore: PrayerTimesStore
    @ObservedObject var batteryManager: BatteryManager
    @ObservedObject var caffeineManager: CaffeineManager
    @ObservedObject var musicStore: MusicStore
    @ObservedObject var updaterController: UpdaterController
    let onOpenMirrorPopOut: () -> Void
    let onCloseMirrorPopOut: () -> Void
    let onOpenTeleprompterPopOut: () -> Void
    let isTeleprompterPopOutOpen: () -> Bool
    let onOpenFullscreenLyrics: () -> Void
    let onOpenPreferences: () -> Void

    @State private var isShellDropTargeted = false
    @State private var isGlowPulsing = false
    @State private var previewGlowColorOverride: Color?
    @State private var glowPreviewTask: Task<Void, Never>?
    @State private var highlightedBarModule: NotchModule?
    @State private var tempVisibleBarModule: NotchModule?
    @State private var isHidingTempModule = false
    @State private var showingBarModule: NotchModule?
    @State private var isEnteringShowingModule = false
    @State private var barTransitionTask: Task<Void, Never>?
    @State private var glowAutoDismissTask: Task<Void, Never>?
    @State private var appearancePreviewTask: Task<Void, Never>?
    @State private var heightPeekPreviewTask: Task<Void, Never>?
    @State private var lastTimerRunningAt: Date = .distantPast
    @State private var lastMusicActivatedAt: Date = .distantPast

    private var effectiveLeftCount: Int {
        settings.leftSideModules(from: settings.orderedModules)
            .filter { enabledModules.contains($0) }
            .count
    }

    /// Unified single-row bar height shared by both minimized notch and module preview (`isPeeking`),
    /// driven by `Notch Height` (`notchHeightOffset`) with 0pt height discrepancy between the two.
    private var compactBarHeight: CGFloat {
        if state.metrics.hasPhysicalNotch {
            let baseHeight = max(state.metrics.topSafeHeight, state.metrics.collapsedSize.height)
            return max(26, baseHeight + 3 + settings.notchHeightOffset)
        }
        return max(30, 36 + settings.notchHeightOffset)
    }

    /// Fixed header bar height when fully expanded (`Notch Height` only affects minimized & preview module).
    private var expandedHeaderHeight: CGFloat {
        if state.metrics.hasPhysicalNotch {
            let baseHeight = max(state.metrics.topSafeHeight, state.metrics.collapsedSize.height)
            return max(26, baseHeight + 3)
        }
        return 36
    }

    private var expandedSize: CGSize {
        let base = AppSettings.defaultExpandedSize
        let extraTop: CGFloat = state.metrics.hasPhysicalNotch ? expandedHeaderHeight : 8
        if state.metrics.hasPhysicalNotch {
            let layout = NotchLayout.computeWingLayout(
                enabledModules: enabledModules,
                preferredLeftCount: effectiveLeftCount,
                physicalNotchWidth: state.metrics.collapsedSize.width,
                minimumExpandedWidth: base.width,
                screenWidth: state.metrics.screenFrame.width
            )
            return CGSize(width: max(base.width, layout.totalBarWidth), height: base.height + extraTop)
        }
        return CGSize(width: base.width, height: base.height + extraTop)
    }

    private struct CollapsedStatusInfo {
        enum LiveCountdownKind: Equatable {
            case none
            case pomodoro
            case countdown
            case stopwatch
            case eyeRest
        }

        let icon: String
        let iconColor: Color
        let label: String
        let value: String
        let valueColor: Color
        var liveKind: LiveCountdownKind = .none

        private static let measurementFont: NSFont = {
            let base = NSFont.systemFont(ofSize: 10.5, weight: .semibold)
            let rounded = base.fontDescriptor.withDesign(.rounded) ?? base.fontDescriptor
            let monospaced = rounded.addingAttributes([
                .featureSettings: [[
                    NSFontDescriptor.FeatureKey.typeIdentifier: kNumberSpacingType,
                    NSFontDescriptor.FeatureKey.selectorIdentifier: kMonospacedNumbersSelector
                ]]
            ])
            return NSFont(descriptor: monospaced, size: 10.5) ?? base
        }()

        @MainActor private static var widthCache: [String: CGFloat] = [:]

        @MainActor static func measureWidth(_ text: String) -> CGFloat {
            let key = String(text.map { ($0.isASCII && $0.isNumber) ? "0" : $0 })
            if let cached = widthCache[key] {
                return cached
            }
            let attrs: [NSAttributedString.Key: Any] = [.font: measurementFont]
            let measured = ceil((text as NSString).size(withAttributes: attrs).width)
            if widthCache.count > 64 {
                widthCache.removeAll(keepingCapacity: true)
            }
            widthCache[key] = measured
            return measured
        }

        @MainActor func dynamicWingWidth(showShelf: Bool) -> CGFloat {
            let shelfExtra: CGFloat = showShelf ? 18 : 0
            let leftNeeded = shelfExtra + 16 + 14
            let rightNeeded = Self.measureWidth(value) + 20
            return max(leftNeeded, rightNeeded, 32)
        }

        @MainActor func dynamicPillWidth(showShelf: Bool) -> CGFloat {
            let shelfExtra: CGFloat = showShelf ? 16 : 0
            let leftNeeded = shelfExtra + 14
            let rightNeeded = Self.measureWidth(value)
            return max(68, leftNeeded + 8 + rightNeeded + 22)
        }
    }

    private var urgentCollapsedStatus: CollapsedStatusInfo? {
        let isDark = settings.isDarkSurface
        let primaryText = isDark ? Color.white.opacity(0.95) : Color.black.opacity(0.88)
        func collapsedIconColor(_ preset: GlowColorPreset) -> Color {
            preset.palette(darkSurface: isDark).accent
        }

        if isHydrationGlowActive {
            return CollapsedStatusInfo(
                icon: "drop.fill",
                iconColor: collapsedIconColor(settings.hydrationGlowColor),
                label: "Drink",
                value: "Drink Up",
                valueColor: primaryText
            )
        }
        if isPrayerGlowActive {
            return CollapsedStatusInfo(
                icon: "moon.stars.fill",
                iconColor: collapsedIconColor(settings.prayerGlowColor),
                label: "Shalat",
                value: "Prayer Time",
                valueColor: primaryText
            )
        }
        if settings.enableTimers && timersStore.isEyeRestDue {
            return CollapsedStatusInfo(
                icon: "eye.fill",
                iconColor: collapsedIconColor(settings.eyeRestGlowColor),
                label: "Eye Rest",
                value: timersStore.formattedEyeRestCountdown(),
                valueColor: primaryText,
                liveKind: .eyeRest
            )
        }
        if settings.enableTimers && settings.timersShowCollapsedCountdown {
            if timersStore.isBreakPromptDue {
                return CollapsedStatusInfo(
                    icon: "chair.lounge.fill",
                    iconColor: readableAccent(for: .orange, darkSurface: isDark),
                    label: "Break",
                    value: "Break Time",
                    valueColor: primaryText
                )
            }
            if timersStore.isCountdownComplete {
                return CollapsedStatusInfo(
                    icon: "timer",
                    iconColor: collapsedIconColor(settings.timersCountdownGlowColor),
                    label: "Timer",
                    value: "Time's Up",
                    valueColor: primaryText
                )
            }
        }
        if settings.enableBattery,
           settings.batteryShowCollapsedIndicator,
           batteryManager.activeAlert != nil {
            let isBatteryLow = batteryManager.percentage <= settings.batteryLowAlertThreshold
            let color: Color
            if batteryManager.percentage < 5 {
                color = readableAccent(for: .red, darkSurface: isDark)
            } else if isBatteryLow {
                color = collapsedIconColor(settings.batteryLowGlowColor)
            } else {
                color = collapsedIconColor(settings.batteryFullGlowColor)
            }
            let icon = batteryManager.isCharging ? "battery.100percent.bolt" : (isBatteryLow ? "battery.25" : "battery.100percent")
            let valueText: String
            if case .lowBattery = batteryManager.activeAlert {
                valueText = "Low Battery"
            } else if case .chargeLimitReached = batteryManager.activeAlert {
                valueText = "Fully Charged"
            } else {
                valueText = "\(batteryManager.percentage)%"
            }
            return CollapsedStatusInfo(
                icon: icon,
                iconColor: color,
                label: batteryManager.isCharging ? "Charging" : "Battery",
                value: valueText,
                valueColor: primaryText
            )
        }
        if settings.enableCaffeine,
           settings.caffeineShowCollapsedIndicator,
           caffeineManager.isComplete {
            return CollapsedStatusInfo(
                icon: "cup.and.saucer.fill",
                iconColor: collapsedIconColor(settings.caffeineGlowColor),
                label: "Awake",
                value: "Awake Ended",
                valueColor: primaryText
            )
        }
        return nil
    }

    private var idleCollapsedStatus: CollapsedStatusInfo? {
        let isDark = settings.isDarkSurface
        let primaryText = isDark ? Color.white.opacity(0.95) : Color.black.opacity(0.88)
        func collapsedIconColor(_ preset: GlowColorPreset) -> Color {
            preset.palette(darkSurface: isDark).accent
        }

        let prayerLeadSeconds = Double(settings.prayerCollapsedLeadMinutes * 60)
        let isBatteryLow = batteryManager.percentage <= settings.batteryLowAlertThreshold
        let isBatteryFullOrLimit = batteryManager.isPluggedIn
            && (batteryManager.percentage >= settings.batteryFullAlertThreshold || batteryManager.percentage >= 100)
        let shouldShowBatteryCollapsed = batteryManager.isCharging || isBatteryLow || isBatteryFullOrLimit

        if localReceiveStore.isSessionActive {
            let valueText: String
            if localReceiveStore.activeUploadCount > 0 {
                valueText = "Receiving"
            } else if localReceiveStore.inactivityDeadline != nil {
                valueText = formattedReceiveTimeLeft(at: .now)
            } else {
                valueText = "Live"
            }
            return CollapsedStatusInfo(
                icon: "qrcode",
                iconColor: readableAccent(for: .green, darkSurface: isDark),
                label: "Receive",
                value: valueText,
                valueColor: primaryText
            )
        }

        if settings.enableBattery,
           settings.batteryShowCollapsedIndicator,
           shouldShowBatteryCollapsed {
            let color: Color
            if batteryManager.percentage < 5 {
                color = readableAccent(for: .red, darkSurface: isDark)
            } else if isBatteryLow {
                color = collapsedIconColor(settings.batteryLowGlowColor)
            } else {
                color = collapsedIconColor(settings.batteryFullGlowColor)
            }
            let icon = batteryManager.isCharging ? "battery.100percent.bolt" : (isBatteryLow ? "battery.25" : "battery.100percent")
            return CollapsedStatusInfo(
                icon: icon,
                iconColor: color,
                label: batteryManager.isCharging ? "Charging" : "Battery",
                value: "\(batteryManager.percentage)%",
                valueColor: primaryText
            )
        }
        if settings.enableCaffeine,
           settings.caffeineShowCollapsedIndicator,
           caffeineManager.isActive {
            return CollapsedStatusInfo(
                icon: "cup.and.saucer.fill",
                iconColor: collapsedIconColor(settings.caffeineGlowColor),
                label: "Awake",
                value: caffeineManager.formattedCountdown(),
                valueColor: primaryText
            )
        }
        if settings.enablePrayerTimes,
           settings.prayerShowCollapsedIndicator,
           let next = prayerTimesStore.nextPrayer,
           next.date.timeIntervalSinceNow <= prayerLeadSeconds {
            let value = settings.prayerCollapsedDisplayMode == .countdown
                ? prayerTimesStore.countdownText
                : next.formattedTime
            return CollapsedStatusInfo(
                icon: "moon.stars.fill",
                iconColor: collapsedIconColor(settings.prayerGlowColor),
                label: next.prayer.title,
                value: value,
                valueColor: primaryText
            )
        }
        return nil
    }

    private var runningTimerCollapsedStatus: CollapsedStatusInfo? {
        guard settings.enableTimers && settings.timersShowCollapsedCountdown else { return nil }
        let isDark = settings.isDarkSurface
        let primaryText = isDark ? Color.white.opacity(0.95) : Color.black.opacity(0.88)
        func collapsedIconColor(_ preset: GlowColorPreset) -> Color {
            preset.palette(darkSurface: isDark).accent
        }

        if timersStore.isRunning {
            return CollapsedStatusInfo(
                icon: timersStore.isBreakMode ? "chair.lounge.fill" : "timer",
                iconColor: timersStore.isBreakMode ? readableAccent(for: .orange, darkSurface: isDark) : collapsedIconColor(settings.timersPomodoroGlowColor),
                label: timersStore.isBreakMode ? "Break" : "Pomodoro",
                value: timersStore.formattedRemaining,
                valueColor: primaryText,
                liveKind: .pomodoro
            )
        }
        if timersStore.isCountdownRunning {
            return CollapsedStatusInfo(
                icon: "timer",
                iconColor: collapsedIconColor(settings.timersCountdownGlowColor),
                label: "Timer",
                value: timersStore.formattedCountdownRemaining,
                valueColor: primaryText,
                liveKind: .countdown
            )
        }
        if timersStore.isStopwatchRunning {
            return CollapsedStatusInfo(
                icon: "stopwatch.fill",
                iconColor: collapsedIconColor(settings.timersStopwatchGlowColor),
                label: "Stopwatch",
                value: timersStore.formattedStopwatchMMSS(),
                valueColor: primaryText,
                liveKind: .stopwatch
            )
        }
        return nil
    }

    private var isMusicCollapsedActive: Bool {
        guard urgentCollapsedStatus == nil,
              !localReceiveStore.isSessionActive,
              musicStore.shouldShowCollapsedIndicator else {
            return false
        }
        if runningTimerCollapsedStatus != nil {
            return lastMusicActivatedAt > lastTimerRunningAt
        }
        return true
    }

    private var activeCollapsedStatus: CollapsedStatusInfo? {
        if let urgent = urgentCollapsedStatus {
            return urgent
        }
        if localReceiveStore.isSessionActive {
            return idleCollapsedStatus
        }
        if isMusicCollapsedActive {
            return nil
        }
        if let runningTimer = runningTimerCollapsedStatus {
            return runningTimer
        }
        if let idle = idleCollapsedStatus {
            return idle
        }
        if isUpdateCollapsedActive, let version = updaterController.availableUpdateVersion {
            let isDark = settings.isDarkSurface
            let primaryText = isDark ? Color.white.opacity(0.95) : Color.black.opacity(0.88)
            return CollapsedStatusInfo(
                icon: Self.updateBannerIconToken,
                iconColor: settings.updateGlowColor.palette(darkSurface: isDark).accent,
                label: "Update",
                value: "Update · v\(version)",
                valueColor: primaryText
            )
        }
        return nil
    }

    private static let updateBannerIconToken = "app.hellonotch.update"

    private var isUpdateCollapsedActive: Bool {
        let showShelf = !shelfStore.items.isEmpty && settings.shelfShowFileCountBadge
        return urgentCollapsedStatus == nil
            && !localReceiveStore.isSessionActive
            && !isMusicCollapsedActive
            && runningTimerCollapsedStatus == nil
            && idleCollapsedStatus == nil
            && !showShelf
            && updaterController.shouldShowMiniNotchUpdate
    }

    private var isMusicCollapsedLyricsActive: Bool {
        guard isMusicCollapsedActive,
              settings.musicLyricsEnabled,
              settings.musicShowInlineLyrics,
              case .synced(let lines) = musicStore.lyricsState,
              !lines.isEmpty else {
            return false
        }
        return true
    }

    private func formattedMusicTimeLeft(at date: Date) -> String? {
        guard let track = musicStore.currentTrack, track.duration > 0 else { return nil }
        let remaining = max(0, track.duration - track.interpolatedElapsedTime(at: date))
        let total = Int(remaining.rounded(.down))
        return String(format: "-%d:%02d", total / 60, total % 60)
    }

    /// Deterministic widest-possible time-left string for `track.duration` so `collapsedDisplaySize`
    /// never uses `Date.now` during layout and never clips mid-countdown.
    private var musicTimeLeftWidthTemplate: String? {
        guard let track = musicStore.currentTrack, track.duration > 0 else { return nil }
        let maxMinutes = max(0, Int(track.duration.rounded(.up)) / 60)
        return String(format: "-%d:00", maxMinutes)
    }

    private var collapsedDisplaySize: CGSize {
        var width = state.metrics.collapsedSize.width
        var height = compactBarHeight
        let showShelf = !shelfStore.items.isEmpty && settings.shelfShowFileCountBadge
        let musicActive = isMusicCollapsedActive
        let musicLyricsActive = isMusicCollapsedLyricsActive
        let status = activeCollapsedStatus

        if musicActive || status != nil || showShelf {
            if state.metrics.hasPhysicalNotch {
                let wingWidth: CGFloat
                if musicActive {
                    let shelfExtra: CGFloat = showShelf ? 18 : 0
                    let leftNeeded = shelfExtra + 18 + 14
                    let rightNeeded: CGFloat
                    if let template = musicTimeLeftWidthTemplate {
                        rightNeeded = CollapsedStatusInfo.measureWidth(template) + 20
                    } else {
                        rightNeeded = 16 + 18
                    }
                    wingWidth = max(leftNeeded, rightNeeded, 36)
                } else if let status {
                    wingWidth = status.dynamicWingWidth(showShelf: showShelf)
                } else {
                    let countWidth = CollapsedStatusInfo.measureWidth("\(shelfStore.items.count)")
                    wingWidth = max(16 + 14, countWidth + 18, 30)
                }
                width = state.metrics.collapsedSize.width + wingWidth * 2
            } else {
                if musicActive {
                    let shelfExtra: CGFloat = showShelf ? 16 : 0
                    let rightWidth: CGFloat
                    if let template = musicTimeLeftWidthTemplate {
                        rightWidth = CollapsedStatusInfo.measureWidth(template)
                    } else {
                        rightWidth = 16
                    }
                    width = max(68, shelfExtra + 18 + 8 + rightWidth + 22)
                } else if let status {
                    width = status.dynamicPillWidth(showShelf: showShelf)
                } else {
                    width = max(state.metrics.collapsedSize.width, 52)
                }
            }
        }
        if musicLyricsActive {
            width = max(width, state.metrics.hasPhysicalNotch ? 280 : 250)
            height = compactBarHeight + 30
        }
        return CGSize(width: width, height: height)
    }

    private var peekSize: CGSize {
        let base = AppSettings.defaultExpandedSize
        if state.metrics.hasPhysicalNotch {
            let layout = NotchLayout.computeWingLayout(
                enabledModules: enabledModules,
                preferredLeftCount: effectiveLeftCount,
                physicalNotchWidth: state.metrics.collapsedSize.width,
                minimumExpandedWidth: base.width,
                screenWidth: state.metrics.screenFrame.width
            )
            return CGSize(width: max(base.width, layout.totalBarWidth), height: compactBarHeight)
        }
        return CGSize(width: base.width, height: compactBarHeight)
    }

    private var helloIntroSize: CGSize {
        if state.metrics.hasPhysicalNotch {
            let width = max(state.metrics.collapsedSize.width, 216)
            let height = state.metrics.topSafeHeight + 64
            return CGSize(width: width, height: height)
        }
        return CGSize(width: 198, height: 66)
    }

    private var currentSize: CGSize {
        if state.isExpanded {
            return expandedSize
        }
        if state.isPeeking {
            return peekSize
        }
        if state.isPlayingHelloIntro {
            return helloIntroSize
        }
        return collapsedDisplaySize
    }

    private var topPadding: CGFloat {
        if !state.metrics.hasPhysicalNotch {
            return NotchMetrics.fallbackTopMargin
        }
        return settings.notchShapeTheme == .obsidianCapsule ? NotchMetrics.fallbackTopMargin : 0
    }

    private var topCornerRadius: CGFloat {
        if settings.notchShapeTheme == .obsidianCapsule {
            if state.isExpanded {
                return 20
            }
            if state.isPlayingHelloIntro {
                return 20
            }
            // Keep both minimized and single-row preview (`isPeeking`) as a true symmetrical capsule pill.
            return compactBarHeight / 2
        }
        if state.metrics.hasPhysicalNotch {
            return 0
        }
        return (state.isExpanded || state.isPlayingHelloIntro) ? 18 : compactBarHeight / 2
    }

    private var bottomCornerRadius: CGFloat {
        if settings.notchShapeTheme == .obsidianCapsule {
            if state.isExpanded {
                return 22
            }
            if state.isPlayingHelloIntro {
                return 20
            }
            return compactBarHeight / 2
        }
        if state.isExpanded {
            return 22
        }
        if state.isPlayingHelloIntro {
            return state.metrics.hasPhysicalNotch ? 18 : 20
        }
        return state.metrics.hasPhysicalNotch ? 14 : compactBarHeight / 2
    }

    private var concaveTopEarRadius: CGFloat {
        guard state.metrics.hasPhysicalNotch else { return 0 }
        switch settings.notchShapeTheme {
        case .obsidianCapsule:
            return 0
        case .stealthMicro:
            return 6
        case .cupertinoClassic:
            return state.isExpanded ? 16 : 12
        }
    }

    private var shouldMaskTopGlowEdge: Bool {
        state.metrics.hasPhysicalNotch && settings.notchShapeTheme != .obsidianCapsule
    }

    private enum ShellPhase: Equatable {
        case collapsed
        case helloIntro
        case peeking
        case expanded
    }

    private var shellPhase: ShellPhase {
        if state.isExpanded { return .expanded }
        if state.isPeeking { return .peeking }
        if state.isPlayingHelloIntro { return .helloIntro }
        return .collapsed
    }

    private var enabledModules: [NotchModule] {
        guard let temp = tempVisibleBarModule,
              settings.isEnabled(temp),
              !settings.visibleBarModules.contains(temp) else {
            return settings.visibleBarModules
        }
        return settings.orderedModules.filter { settings.isEnabled($0) && (settings.isShownInNotchBar($0) || $0 == temp) }
    }

    var body: some View {
        let earR = concaveTopEarRadius
        let earMargin: CGFloat = state.metrics.hasPhysicalNotch ? 16 : 0
        let shape = NotchShape(
            topCornerRadius: topCornerRadius,
            bottomCornerRadius: bottomCornerRadius,
            concaveTopEarRadius: earR,
            horizontalMargin: earMargin
        )

        VStack(spacing: 0) {
            attachCollapsedPriorityObservers(
                to: attachLifecycleObservers(
                to: ZStack(alignment: .top) {
                notchBackground(shape: shape)
                if state.isExpanded || state.isPeeking {
                    if state.isPeeking && !state.isExpanded {
                        Color.clear
                            .contentShape(Rectangle())
                            .onTapGesture {
                                if isUpdateCollapsedActive {
                                    state.isShowingUpdateView = true
                                    state.expand()
                                } else {
                                    state.isShowingUpdateView = false
                                    state.expand(module: preferredCollapsedOpenModule())
                                }
                            }
                    }

                    VStack(spacing: state.metrics.hasPhysicalNotch ? 8 : 6) {
                        navigationBar
                            // Keep header locked to `compactBarHeight` so module icons stay at the exact same
                            // vertical position (0pt shift) when expanding from preview to full notch.
                            .frame(height: compactBarHeight)

                        if state.isExpanded {
                            let headerGap: CGFloat = state.metrics.hasPhysicalNotch ? 8 : 6
                            let bodyTargetHeight = max(120, expandedSize.height - compactBarHeight - headerGap - 12)
                            expandedModuleBody
                                .frame(maxWidth: .infinity)
                                .frame(height: bodyTargetHeight, alignment: .top)
                                .transition(.opacity)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.bottom, 12)
                    .frame(width: state.isExpanded ? expandedSize.width : peekSize.width, alignment: .top)
                    .transition(
                        .asymmetric(
                            insertion: .opacity.animation(.easeOut(duration: 0.22).delay(0.06)),
                            removal: .opacity.animation(.easeOut(duration: 0.14))
                        )
                    )
                } else if state.isPlayingHelloIntro {
                    VStack(spacing: 0) {
                        if state.metrics.hasPhysicalNotch {
                            // Place "hello" immediately below the physical camera bezel (zero wasted top gap)
                            // while leaving a generous ~19pt balanced margin at the bottom.
                            Color.clear
                                .frame(height: state.metrics.topSafeHeight + 2)
                            HelloIntroView(isDark: settings.isDarkSurface) {
                                state.finishHelloIntro()
                            }
                            .padding(.bottom, 10)
                            Spacer(minLength: 0)
                        } else {
                            Spacer(minLength: 0)
                            HelloIntroView(isDark: settings.isDarkSurface) {
                                state.finishHelloIntro()
                            }
                            .padding(.bottom, 10)
                            Spacer(minLength: 0)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.horizontal, earMargin)
                    .transition(.opacity)
                } else {
                    collapsedContent
                        .frame(width: collapsedDisplaySize.width, height: collapsedDisplaySize.height)
                        .transition(
                            .asymmetric(
                                insertion: .opacity.animation(.easeOut(duration: 0.22).delay(0.08)),
                                removal: .opacity.animation(.easeOut(duration: 0.12))
                            )
                        )
                }
            }
            .frame(width: currentSize.width + earMargin * 2, height: currentSize.height, alignment: .top)
            .clipShape(shape)
            .overlay(
                shape
                    .strokeBorder(borderColor, lineWidth: settings.showNotchBorder ? (settings.liquidGlassEnabled ? 0.75 : (settings.isDarkSurface ? 0.5 : 0.75)) : 0)
            )
            .overlay {
                if isAnyGlowActive && settings.showNotchShadowGlow && settings.glowAnimationStyle == .orbit {
                    OrbitGlowBorderStrokeView(
                        shape: shape,
                        color: activeGlowBaseColor,
                        maskTopEdge: shouldMaskTopGlowEdge
                    )
                }
            }
            .background {
                glowBorderOverlay(shape: shape)
            }
            .shadow(
                color: glowShadowColor,
                radius: (isAnyGlowActive && settings.showNotchShadowGlow) ? (isGlowPulsing ? 18 : 8) : (settings.showNotchShadow ? (state.isExpanded ? 14 : 8) : 0),
                x: 0,
                y: (isAnyGlowActive && settings.showNotchShadowGlow) ? (isGlowPulsing ? 4 : 1) : (settings.showNotchShadow ? (state.isExpanded ? 6 : 3) : 0)
            )
            .padding(.top, topPadding)
            .animation(
                settings.notchAnimationStyle.animation(duration: settings.notchAnimationDuration),
                value: shellPhase
            )
            .animation(.spring(response: 0.3, dampingFraction: 0.85), value: settings.notchHeightLevel)
            .animation(.easeInOut(duration: 0.30), value: settings.notchShapeTheme)
            .animation(.easeInOut(duration: 0.20), value: settings.liquidGlassEnabled)
            .animation(.easeInOut(duration: 0.22), value: settings.glassEffectMode)
            .animation(.easeInOut(duration: 0.18), value: settings.liquidGlassTintLevel)
            .animation(.easeInOut(duration: 0.22), value: settings.isDarkSurface)
            .animation(.spring(response: 0.32, dampingFraction: 0.82), value: enabledModules.count)
            .animation(.spring(response: 0.32, dampingFraction: 0.82), value: settings.leftMenuCount)
            .animation(.easeInOut(duration: 0.25), value: timersStore.isAnyTimerRunning)
            .animation(.easeInOut(duration: 0.25), value: timersStore.isEyeRestDue)
            .animation(.easeInOut(duration: 0.25), value: timersStore.isBreakPromptDue)
            .animation(.easeInOut(duration: 0.25), value: timersStore.isCountdownComplete)
            .animation(.easeInOut(duration: 0.25), value: hydrationStore.isReminderDue)
            .animation(.easeInOut(duration: 0.25), value: prayerTimesStore.isReminderGlowActive)
            .animation(.easeInOut(duration: 0.25), value: caffeineManager.isComplete)
            .animation(.easeInOut(duration: 0.25), value: localReceiveStore.isSessionActive)
            .animation(.easeInOut(duration: 0.25), value: musicStore.shouldShowCollapsedIndicator)
            .animation(.spring(response: 0.34, dampingFraction: 0.86), value: isMusicCollapsedLyricsActive)
            .animation(.spring(response: 0.34, dampingFraction: 0.86), value: collapsedDisplaySize)
            .animation(.easeInOut(duration: 0.25), value: updaterController.shouldShowMiniNotchUpdate)
            .onDrop(of: [.fileURL], isTargeted: $isShellDropTargeted) { providers in
                handleShellDrop(providers: providers)
            }
            .onChange(of: isShellDropTargeted) { _, newValue in
                DispatchQueue.main.async {
                    state.isDragHovering = newValue
                    if newValue && state.activeModule != .shelf {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            state.activeModule = .shelf
                        }
                    }
                }
            }
            .onAppear {
                state.collapsedHitSize = collapsedDisplaySize
                if timersStore.isAnyTimerRunning {
                    lastTimerRunningAt = .now
                }
                if musicStore.shouldShowCollapsedIndicator {
                    lastMusicActivatedAt = .now
                }
                updateGlowPulseState()
                syncMusicLifecycle()
            }
            )
            )

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .ignoresSafeArea()
        .environment(\.colorScheme, settings.isDarkSurface ? .dark : .light)
    }

    private func attachLifecycleObservers<Content: View>(to content: Content) -> some View {
        content
            .onChange(of: collapsedDisplaySize) { _, newSize in
                state.collapsedHitSize = newSize
            }
            .onChange(of: isAnyGlowActive) { _, _ in
                updateGlowPulseState()
                updateGlowAutoDismiss(isActive: isModuleAlertGlowActive)
            }
            .onChange(of: isModuleAlertGlowActive) { _, active in
                updateGlowAutoDismiss(isActive: active)
            }
            .onChange(of: settings.showNotchShadowGlow) { _, _ in
                updateGlowPulseState()
                updateGlowAutoDismiss(isActive: isModuleAlertGlowActive)
            }
            .onChange(of: settings.globalMaxGlowMinutes) { _, _ in updateGlowAutoDismiss(isActive: isModuleAlertGlowActive) }
            .onChange(of: settings.glowAnimationStyle) { _, _ in triggerGlowPreview() }
            .onChange(of: settings.notchShapeTheme) { _, _ in triggerAppearancePreview() }
            .onChange(of: settings.skinMode) { _, _ in triggerAppearancePreview() }
            .onChange(of: settings.liquidGlassEnabled) { _, _ in triggerAppearancePreview() }
            .onChange(of: settings.glassEffectMode) { _, _ in triggerAppearancePreview() }
            .onChange(of: settings.liquidGlassTintLevel) { _, _ in triggerAppearancePreview() }
            .onChange(of: settings.notchHeightLevel) { _, _ in triggerHeightPeekPreview() }
            .onChange(of: settings.showNotchBorder) { _, _ in triggerAppearancePreview() }
            .onChange(of: settings.showNotchShadow) { _, _ in triggerAppearancePreview() }
            .onChange(of: settings.timersPomodoroGlowColor) { _, newValue in
                triggerModuleGlowPreview(module: .timers, color: newValue.color, timerMode: .pomodoro)
            }
            .onChange(of: settings.timersCountdownGlowColor) { _, newValue in
                triggerModuleGlowPreview(module: .timers, color: newValue.color, timerMode: .timer)
            }
            .onChange(of: settings.timersStopwatchGlowColor) { _, newValue in
                triggerModuleGlowPreview(module: .timers, color: newValue.color, timerMode: .stopwatch)
            }
            .onChange(of: settings.eyeRestGlowColor) { _, newValue in
                triggerModuleGlowPreview(module: .timers, color: newValue.color, timerMode: .pomodoro)
            }
            .onChange(of: settings.hydrationGlowColor) { _, newValue in
                triggerModuleGlowPreview(module: .hydration, color: newValue.color)
            }
            .onChange(of: settings.prayerGlowColor) { _, newValue in
                triggerModuleGlowPreview(module: .prayerTimes, color: newValue.color)
            }
            .onChange(of: settings.batteryLowGlowColor) { _, newValue in
                triggerModuleGlowPreview(module: .battery, color: newValue.color)
            }
            .onChange(of: settings.batteryFullGlowColor) { _, newValue in
                triggerModuleGlowPreview(module: .battery, color: newValue.color)
            }
            .onChange(of: settings.caffeineGlowColor) { _, newValue in
                triggerModuleGlowPreview(module: .caffeine, color: newValue.color)
            }
            .onChange(of: settings.musicGlowColor) { _, newValue in
                triggerModuleGlowPreview(module: .music, color: newValue.color)
            }
            .onChange(of: state.isExpanded) { _, expanded in
                syncMirrorLifecycle()
                syncTeleprompterLifecycle()
                syncMusicLifecycle()
                if !expanded {
                    clipboardStore.clearMemoryCache()
                }
            }
            .onChange(of: state.activeModule) { _, active in
                syncMirrorLifecycle()
                syncTeleprompterLifecycle()
                syncMusicLifecycle()
                if active != .clipboard {
                    clipboardStore.clearMemoryCache()
                }
            }
            .onChange(of: teleprompterStore.viewMode) { _, _ in
                syncTeleprompterLifecycle()
            }
            .onChange(of: settings.enableMirror) { _, _ in
                syncMirrorLifecycle()
                ensureActiveModuleEnabled()
            }
            .onChange(of: settings.enableShelf) { _, _ in ensureActiveModuleEnabled() }
            .onChange(of: settings.enableAirDrop) { _, _ in ensureActiveModuleEnabled() }
            .onChange(of: settings.enableClipboard) { _, _ in ensureActiveModuleEnabled() }
            .onChange(of: settings.enableTimers) { _, _ in ensureActiveModuleEnabled() }
            .onChange(of: settings.enableHydration) { _, _ in ensureActiveModuleEnabled() }
            .onChange(of: settings.enableTeleprompter) { _, _ in
                syncTeleprompterLifecycle()
                ensureActiveModuleEnabled()
            }
            .onChange(of: settings.enablePrayerTimes) { _, _ in ensureActiveModuleEnabled() }
            .onChange(of: settings.hiddenBarModulesRaw) { oldRaw, newRaw in
                ensureActiveModuleEnabled()
                handleBarVisibilityChange(oldRaw: oldRaw, newRaw: newRaw)
            }
            .onChange(of: settings.enableBattery) { _, _ in ensureActiveModuleEnabled() }
            .onChange(of: settings.enableCaffeine) { _, _ in ensureActiveModuleEnabled() }
            .onChange(of: settings.musicModuleEnabled) { _, _ in
                syncMusicLifecycle()
                ensureActiveModuleEnabled()
            }
            .onReceive(NotificationCenter.default.publisher(for: .notchMenuOrderPreviewChanged)) { notification in
                guard let active = notification.userInfo?["active"] as? Bool else { return }
                handleMenuOrderPreview(active: active)
            }
            .onDisappear {
                musicStore.setMusicTabVisible(false, sourceID: ObjectIdentifier(state))
                cancelGlowTasks()
            }
    }

    private func attachCollapsedPriorityObservers<Content: View>(to content: Content) -> some View {
        content
            .onChange(of: timersStore.isRunning) { _, running in
                if running { lastTimerRunningAt = .now }
            }
            .onChange(of: timersStore.isCountdownRunning) { _, running in
                if running { lastTimerRunningAt = .now }
            }
            .onChange(of: timersStore.isStopwatchRunning) { _, running in
                if running { lastTimerRunningAt = .now }
            }
            .onChange(of: musicStore.shouldShowCollapsedIndicator) { _, active in
                if active { lastMusicActivatedAt = .now }
            }
            .onChange(of: musicStore.currentTrack?.isPlaying ?? false) { _, playing in
                if playing && musicStore.shouldShowCollapsedIndicator {
                    lastMusicActivatedAt = .now
                }
            }
            .onChange(of: prayerTimesStore.isReminderGlowActive) { wasActive, isActive in
                if !wasActive && isActive && settings.enablePrayerTimes {
                    musicStore.pauseIfPlaying()
                }
            }
    }

    private func handleMenuOrderPreview(active: Bool) {
        guard !state.isExpanded, !state.isHiddenForFullscreen, !state.isPlayingHelloIntro else { return }
        barTransitionTask?.cancel()
        state.cancelScheduledPeek()
        if active {
            state.onWillRequireFullPanel?()
        }
        state.isPeeking = active
        state.isPassiveMenuPreview = active
    }

    private func cancelGlowTasks() {
        glowAutoDismissTask?.cancel()
        glowAutoDismissTask = nil
        glowPreviewTask?.cancel()
        glowPreviewTask = nil
        appearancePreviewTask?.cancel()
        appearancePreviewTask = nil
        heightPeekPreviewTask?.cancel()
        heightPeekPreviewTask = nil
        barTransitionTask?.cancel()
        barTransitionTask = nil
    }

    private func glowColor(for module: NotchModule) -> Color {
        switch module {
        case .prayerTimes:
            return settings.prayerGlowColor.color
        case .hydration:
            return settings.hydrationGlowColor.color
        case .battery:
            return settings.batteryFullGlowColor.color
        case .timers:
            return settings.timersPomodoroGlowColor.color
        case .caffeine:
            return settings.caffeineGlowColor.color
        case .music:
            return settings.musicGlowColor.color
        default:
            return settings.accentColor.color
        }
    }

    private func handleBarVisibilityChange(oldRaw: String, newRaw: String) {
        let oldSet = Set(oldRaw.split(separator: ",").compactMap { NotchModule(rawValue: String($0)) })
        let newSet = Set(newRaw.split(separator: ",").compactMap { NotchModule(rawValue: String($0)) })

        let newlyHidden = newSet.subtracting(oldSet).first
        let newlyShown = oldSet.subtracting(newSet).first

        guard newlyHidden != nil || newlyShown != nil else { return }

        barTransitionTask?.cancel()
        isHidingTempModule = false

        let canPeek = !state.isExpanded && !state.isHiddenForFullscreen && !state.isPlayingHelloIntro
        let wasAlreadyPeeking = state.isPeeking
        if canPeek && !wasAlreadyPeeking {
            state.cancelScheduledPeek()
            state.onWillRequireFullPanel?()
            state.isPeeking = true
            state.isPassiveMenuPreview = true
        } else if canPeek {
            state.cancelScheduledPeek()
            state.isPassiveMenuPreview = true
        }

        if let hiddenModule = newlyHidden {
            // 1. Keep icon visible & highlighted with its glow color
            tempVisibleBarModule = hiddenModule
            showingBarModule = nil
            isEnteringShowingModule = false
            highlightedBarModule = hiddenModule

            barTransitionTask = Task { @MainActor in
                try? await Task.sleep(for: .seconds(0.55))
                guard !Task.isCancelled else { return }

                // 2. Animate icon disappearing (scale + fade out)
                withAnimation(.easeIn(duration: 0.30)) {
                    isHidingTempModule = true
                }
                try? await Task.sleep(for: .seconds(0.32))
                guard !Task.isCancelled else { return }

                withAnimation(.spring(response: 0.32, dampingFraction: 0.85)) {
                    tempVisibleBarModule = nil
                    highlightedBarModule = nil
                    isHidingTempModule = false
                }

                // 3. Wait 5 seconds then hide the preview menu
                try? await Task.sleep(for: .seconds(5.0))
                guard !Task.isCancelled else { return }
                if canPeek && state.isPeeking && !state.isExpanded {
                    state.isPeeking = false
                    state.isPassiveMenuPreview = false
                }
            }
        } else if let shownModule = newlyShown {
            // Show: open preview first, then smoothly pop the icon in highlighted with its glow color
            tempVisibleBarModule = nil
            showingBarModule = shownModule
            isEnteringShowingModule = true
            highlightedBarModule = shownModule

            barTransitionTask = Task { @MainActor in
                // If preview was just opening, let it settle first; otherwise transition quickly without blinking
                let waitMs = wasAlreadyPeeking ? 120 : 420
                try? await Task.sleep(for: .milliseconds(waitMs))
                guard !Task.isCancelled else { return }

                // Animate the module icon smoothly appearing with its glow highlight
                withAnimation(.spring(response: 0.40, dampingFraction: 0.76)) {
                    isEnteringShowingModule = false
                }

                // Wait 5 seconds then clear highlight & hide preview menu
                try? await Task.sleep(for: .seconds(5.0))
                guard !Task.isCancelled else { return }
                withAnimation(.easeOut(duration: 0.25)) {
                    highlightedBarModule = nil
                    showingBarModule = nil
                }
                if canPeek && state.isPeeking && !state.isExpanded {
                    state.isPeeking = false
                    state.isPassiveMenuPreview = false
                }
            }
        }
    }

    private func triggerGlowPreview(color: Color? = nil) {
        guard settings.showNotchShadowGlow else { return }
        glowPreviewTask?.cancel()
        previewGlowColorOverride = color
        state.isPreviewingGlow = true
        updateGlowPulseState()
        glowPreviewTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(5.0))
            guard !Task.isCancelled else { return }
            state.isPreviewingGlow = false
            previewGlowColorOverride = nil
            updateGlowPulseState()
        }
    }

    private func triggerAppearancePreview() {
        guard !state.isHiddenForFullscreen, !state.isPlayingHelloIntro else { return }

        heightPeekPreviewTask?.cancel()
        heightPeekPreviewTask = nil

        // Turn off any temporary glow preview so Appearance / Liquid Glass / Notch Style
        // previews look 100% identical to the real notch in everyday use.
        glowPreviewTask?.cancel()
        glowPreviewTask = nil
        if state.isPreviewingGlow {
            state.isPreviewingGlow = false
            previewGlowColorOverride = nil
            updateGlowPulseState()
        }

        let wasExpanded = state.isExpanded
        state.isPreviewingAppearance = true
        if !wasExpanded {
            state.expand()
        }

        let holdDuration: TimeInterval = wasExpanded
            ? 5.0
            : (5.0 + max(0.24, settings.notchAnimationDuration))

        state.scheduleHoverCollapse(delay: holdDuration, forceReset: true)
        appearancePreviewTask?.cancel()
        appearancePreviewTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(holdDuration))
            guard !Task.isCancelled else { return }
            state.isPreviewingAppearance = false
        }
    }

    private func triggerHeightPeekPreview() {
        guard !state.isHiddenForFullscreen, !state.isPlayingHelloIntro else { return }

        appearancePreviewTask?.cancel()
        appearancePreviewTask = nil
        heightPeekPreviewTask?.cancel()
        heightPeekPreviewTask = nil
        glowPreviewTask?.cancel()
        glowPreviewTask = nil
        barTransitionTask?.cancel()
        barTransitionTask = nil

        if state.isPreviewingGlow {
            state.isPreviewingGlow = false
            previewGlowColorOverride = nil
            updateGlowPulseState()
        }
        state.isPreviewingAppearance = false
        state.cancelScheduledCollapse()
        state.cancelScheduledHoverExpand()
        state.cancelScheduledPeek()

        let wasAlreadyPeeking = state.isPeeking && !state.isExpanded
        state.onWillRequireFullPanel?()
        if state.isExpanded {
            state.isExpanded = false
        }
        state.isPassiveMenuPreview = true
        state.isPeeking = true

        let holdDuration: TimeInterval = wasAlreadyPeeking
            ? 5.0
            : (5.0 + max(0.24, settings.notchAnimationDuration))

        heightPeekPreviewTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(holdDuration))
            guard !Task.isCancelled else { return }
            if state.isPeeking && !state.isExpanded {
                state.isPeeking = false
                state.isPassiveMenuPreview = false
            }
        }
    }

    private func triggerModuleGlowPreview(module: NotchModule, color: Color, timerMode: TimerMode? = nil) {
        guard !state.isHiddenForFullscreen, !state.isPlayingHelloIntro else { return }
        heightPeekPreviewTask?.cancel()
        heightPeekPreviewTask = nil
        let wasExpanded = state.isExpanded
        if let timerMode {
            timersStore.mode = timerMode
        }
        // Call `state.expand` without an explicit `withAnimation` wrapper so it uses the exact same
        // declarative top-down `shellPhase` animation path as hovering (no double-transaction lift glitch).
        state.expand(module: module)

        if wasExpanded {
            state.scheduleHoverCollapse(delay: 5.0, forceReset: true)
            triggerGlowPreview(color: color)
        } else {
            // Wait for the notch expand animation to finish first, then turn on the glow preview cleanly.
            let expandDelay = max(0.22, settings.notchAnimationDuration)
            state.scheduleHoverCollapse(delay: 5.0 + expandDelay, forceReset: true)
            glowPreviewTask?.cancel()
            glowPreviewTask = Task { @MainActor in
                try? await Task.sleep(for: .seconds(expandDelay))
                guard !Task.isCancelled, state.isExpanded else { return }
                triggerGlowPreview(color: color)
            }
        }
    }

    private func updateGlowPulseState() {
        let shouldGlow = isAnyGlowActive && settings.showNotchShadowGlow
        guard shouldGlow else {
            withAnimation(.easeOut(duration: 0.2)) {
                isGlowPulsing = false
            }
            return
        }

        switch settings.glowAnimationStyle {
        case .staticGlow:
            withAnimation(.easeOut(duration: 0.2)) {
                isGlowPulsing = true
            }
        case .orbit, .shimmer:
            withAnimation(.easeOut(duration: 0.2)) {
                isGlowPulsing = false
            }
        case .doublePulse:
            isGlowPulsing = false
            withAnimation(.easeInOut(duration: 0.55).repeatForever(autoreverses: true)) {
                isGlowPulsing = true
            }
        case .pulse:
            isGlowPulsing = false
            withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) {
                isGlowPulsing = true
            }
        }
    }

    private func updateGlowAutoDismiss(isActive: Bool) {
        glowAutoDismissTask?.cancel()
        glowAutoDismissTask = nil
        guard isActive, settings.showNotchShadowGlow else { return }

        let seconds = max(60, settings.globalMaxGlowMinutes * 60)
        glowAutoDismissTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            if hydrationStore.isReminderDue {
                hydrationStore.dismissReminder()
            }
            if prayerTimesStore.isReminderGlowActive {
                prayerTimesStore.dismissReminder()
            }
            if timersStore.isBreakPromptDue {
                timersStore.dismissBreakPrompt()
            }
            if timersStore.isCountdownComplete {
                timersStore.dismissCountdownComplete()
            }
            if batteryManager.activeAlert != nil {
                batteryManager.dismissAlert()
            }
            if caffeineManager.isComplete {
                caffeineManager.dismissCompletion()
            }
        }
    }

    private func syncMirrorLifecycle() {
        // Strict privacy: never auto-start camera on tab open; only auto-stop when leaving Mirror or collapsing.
        let canStayOpen = state.isExpanded && state.activeModule == .mirror && settings.enableMirror
        if !canStayOpen {
            mirrorCameraIfLoaded()?.setNotchMirrorActive(false)
        }
    }

    private func syncTeleprompterLifecycle() {
        let activeInNotch = state.isExpanded && state.activeModule == .teleprompter && settings.enableTeleprompter
        state.isTeleprompterReading = activeInNotch && teleprompterStore.viewMode == .player
        if state.isTeleprompterReading {
            state.cancelScheduledCollapse()
        }
        if !activeInNotch {
            teleprompterStore.stopForCollapse(popOutOpen: isTeleprompterPopOutOpen())
        }
    }

    private func syncMusicLifecycle() {
        let isMusicVisible = state.isExpanded && state.activeModule == .music && settings.musicModuleEnabled
        musicStore.setMusicTabVisible(isMusicVisible, sourceID: ObjectIdentifier(state))
    }

    private var isHydrationGlowActive: Bool {
        hydrationStore.isDue() && settings.enableHydration && settings.hydrationShowNotchGlow
    }

    private var isPrayerGlowActive: Bool {
        prayerTimesStore.isReminderGlowActive && settings.enablePrayerTimes && settings.prayerShowNotchGlow
    }

    private var isTimersGlowActive: Bool {
        settings.enableTimers && settings.timersShowNotchGlow && (
            timersStore.isEyeRestDue || timersStore.isBreakPromptDue || timersStore.isCountdownComplete
        )
    }

    private var isBatteryGlowActive: Bool {
        settings.enableBattery && settings.batteryShowNotchGlow && batteryManager.activeAlert != nil
    }

    private var isCaffeineGlowActive: Bool {
        settings.enableCaffeine && settings.caffeineShowNotchGlow && caffeineManager.isComplete
    }

    private var isHelloGlowActive: Bool {
        state.isPlayingHelloIntro
    }

    private var isUpdateGlowActive: Bool {
        isUpdateCollapsedActive && settings.showNotchShadowGlow && !state.isExpanded && !state.isPeeking
    }

    private var isModuleAlertGlowActive: Bool {
        isHydrationGlowActive || isPrayerGlowActive || isTimersGlowActive || isBatteryGlowActive || isCaffeineGlowActive
    }

    private var isAnyGlowActive: Bool {
        isHelloGlowActive || state.isPreviewingGlow || isModuleAlertGlowActive || isUpdateGlowActive
    }

    private func activeGlowModule() -> NotchModule? {
        if isHydrationGlowActive { return .hydration }
        if isPrayerGlowActive { return .prayerTimes }
        if isTimersGlowActive { return .timers }
        if isBatteryGlowActive { return .battery }
        if isCaffeineGlowActive { return .caffeine }
        return nil
    }

    private func preferredCollapsedOpenModule() -> NotchModule? {
        if let glow = activeGlowModule() {
            return glow
        }
        if urgentCollapsedStatus == nil && localReceiveStore.isSessionActive {
            localReceiveStore.isReceivePanelPresented = true
            return .shelf
        }
        return isMusicCollapsedActive ? .music : nil
    }

    private func ensureActiveModuleEnabled() {
        // Allow a background-only module to remain open while its glow alert is active.
        if activeGlowModule() == state.activeModule {
            return
        }
        // Allow Music to stay open when launched from the Mini Notch in background-only mode.
        if state.activeModule == .music && settings.musicModuleEnabled {
            return
        }
        guard !enabledModules.contains(state.activeModule),
              let first = enabledModules.first else { return }
        state.activeModule = first
    }

    @ViewBuilder
    private func notchBackground(shape: NotchShape) -> some View {
        let isDark = settings.isDarkSurface
        let tintFactor = Double(min(5, max(1, settings.liquidGlassTintLevel))) * 0.2
        if settings.liquidGlassEnabled {
            // Keep the deterministic behind-window Liquid Glass surface active across
            // minimized, preview (`isPeeking`), and expanded states (never forced to dark solid).
            NotchLiquidGlassSurface(
                shape: shape,
                isDark: isDark,
                intensity: tintFactor,
                maskTopEdge: shouldMaskTopGlowEdge,
                mode: settings.glassEffectMode,
                showSpecularRim: !(isAnyGlowActive && settings.showNotchShadowGlow)
            )
        } else {
            isDark ? Color.black : Color(white: 0.96)
        }
    }

    private var borderColor: Color {
        guard settings.showNotchBorder else { return .clear }
        if isAnyGlowActive {
            return .clear
        }
        if settings.liquidGlassEnabled {
            // Specular rim highlight & inner thickness ring are drawn by NotchLiquidGlassSurface.
            return .clear
        }
        return settings.isDarkSurface ? .white.opacity(0.10) : .black.opacity(0.12)
    }

    @ViewBuilder
    private func glowBorderOverlay(shape: NotchShape) -> some View {
        if isAnyGlowActive && settings.showNotchShadowGlow {
            switch settings.glowAnimationStyle {
            case .orbit:
                OrbitGlowBorderView(
                    shape: shape,
                    color: activeGlowBaseColor,
                    maskTopEdge: shouldMaskTopGlowEdge
                )
            case .shimmer:
                ShimmerGlowBorderView(
                    shape: shape,
                    color: activeGlowBaseColor,
                    maskTopEdge: shouldMaskTopGlowEdge
                )
            case .pulse, .doublePulse, .staticGlow:
                EmptyView()
            }
        }
    }

    private var activeGlowBaseColor: Color {
        if isHelloGlowActive {
            return .white
        }
        if state.isPreviewingGlow {
            return previewGlowColorOverride ?? settings.accentColor.color
        }
        if isHydrationGlowActive {
            return settings.hydrationGlowColor.color
        }
        if isPrayerGlowActive {
            return settings.prayerGlowColor.color
        }
        if isTimersGlowActive {
            if timersStore.isEyeRestDue {
                return settings.eyeRestGlowColor.color
            }
            if timersStore.isBreakPromptDue {
                return .orange
            }
            if timersStore.isCountdownComplete {
                return settings.timersCountdownGlowColor.color
            }
            return settings.timersPomodoroGlowColor.color
        }
        if isBatteryGlowActive {
            switch batteryManager.activeAlert {
            case .lowBattery(let pct):
                return pct < 5 ? .red : settings.batteryLowGlowColor.color
            case .chargeLimitReached:
                return settings.batteryFullGlowColor.color
            case .none:
                break
            }
        }
        if isCaffeineGlowActive {
            return settings.caffeineGlowColor.color
        }
        if isUpdateGlowActive {
            return settings.updateGlowColor.color
        }
        return settings.accentColor.color
    }

    private var glowShadowColor: Color {
        if isAnyGlowActive && settings.showNotchShadowGlow {
            let intensity = isGlowPulsing ? 0.78 : 0.35
            return activeGlowBaseColor.opacity(intensity)
        }
        guard settings.showNotchShadow else { return .clear }
        return .black.opacity(settings.isDarkSurface ? 0.35 : 0.18)
    }

    private var collapsedContent: some View {
        let showShelf = !shelfStore.items.isEmpty && settings.shelfShowFileCountBadge
        let musicActive = isMusicCollapsedActive
        let musicLyricsActive = isMusicCollapsedLyricsActive
        let status = activeCollapsedStatus
        let isSingleLeftIcon = (showShelf && status == nil && !musicActive) || (!showShelf && (status != nil || musicActive))
        let isDark = settings.isDarkSurface
        let primaryText = isDark ? Color.white.opacity(0.95) : Color.black.opacity(0.88)
        let accentIconColor = readableAccent(for: settings.accentColor.color, darkSurface: isDark)
        let musicPalette = settings.musicGlowColor.palette(darkSurface: isDark)

        return VStack(spacing: 0) {
            Group {
                if state.metrics.hasPhysicalNotch && (musicActive || status != nil || showShelf) {
                    HStack(spacing: 0) {
                        // Left wing: icon(s) or mini album artwork
                        HStack(spacing: 5) {
                            if showShelf {
                                Image(systemName: "tray.and.arrow.down.fill")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(accentIconColor)
                            }
                            if musicActive {
                                collapsedMusicArtwork(palette: musicPalette)
                            } else if let status {
                                collapsedStatusLeadingIcon(status: status)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: isSingleLeftIcon ? .center : .trailing)
                        .padding(.horizontal, isSingleLeftIcon ? 6 : 8)

                        // Center physical notch clearance
                        Spacer()
                            .frame(width: state.metrics.collapsedSize.width)

                        // Right wing: time left (music), timer / time / status detail
                        HStack(spacing: 4) {
                            if musicActive {
                                collapsedMusicTrailingView(primaryText: primaryText, tint: musicPalette.accent)
                            } else if let status {
                                collapsedStatusTrailingText(status: status, primaryText: primaryText)
                            } else if showShelf {
                                Text("\(shelfStore.items.count)")
                                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(primaryText)
                                    .lineLimit(1)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: musicActive ? .leading : .leading)
                        .padding(.leading, 8)
                        .padding(.trailing, 6)
                    }
                } else {
                    HStack(spacing: 6) {
                        if showShelf {
                            Image(systemName: "tray.and.arrow.down.fill")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(accentIconColor)
                        }
                        if musicActive {
                            collapsedMusicArtwork(palette: musicPalette)
                            Spacer(minLength: 4)
                            collapsedMusicTrailingView(primaryText: primaryText, tint: musicPalette.accent)
                        } else if let status {
                            collapsedStatusLeadingIcon(status: status)
                            Spacer(minLength: 4)
                            collapsedStatusTrailingText(status: status, primaryText: primaryText)
                        } else if !showShelf && !state.metrics.hasPhysicalNotch {
                            Image(systemName: "sparkle")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(accentIconColor)
                            Text("Hello Notch")
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .foregroundStyle(primaryText)
                        }
                    }
                    .padding(.horizontal, 10)
                }
            }
            .frame(height: compactBarHeight)

            if musicLyricsActive {
                collapsedMusicLyricsStrip(isDark: isDark, primaryText: primaryText)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    @ViewBuilder
    private func collapsedMusicTrailingView(primaryText: Color, tint: Color) -> some View {
        let activelyTicking = (musicStore.currentTrack?.isPlaying == true) && !musicStore.isDisplayInactive && !state.isHiddenForFullscreen
        if musicStore.currentTrack?.duration ?? 0 > 0 {
            if activelyTicking {
                TimelineView(.periodic(from: .now, by: 1.0)) { context in
                    Text(formattedMusicTimeLeft(at: context.date) ?? "-0:00")
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(primaryText)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
            } else {
                Text(formattedMusicTimeLeft(at: .now) ?? "-0:00")
                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(primaryText)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
        } else {
            MusicEqualizerBarsView(
                isPlaying: activelyTicking,
                tint: tint
            )
        }
    }

    private struct MiniNotchLyricTimelineSchedule: TimelineSchedule {
        let lines: [LyricLine]
        let track: NowPlayingTrack
        let speedMultiplier: Double
        let timeOffset: TimeInterval

        func entries(from startDate: Date, mode: TimelineScheduleMode) -> Entries {
            Entries(
                current: startDate,
                lines: lines,
                track: track,
                speedMultiplier: speedMultiplier,
                timeOffset: timeOffset
            )
        }

        struct Entries: Sequence, IteratorProtocol {
            var current: Date
            let lines: [LyricLine]
            let track: NowPlayingTrack
            let speedMultiplier: Double
            let timeOffset: TimeInterval
            private var emittedFirst = false

            mutating func next() -> Date? {
                if !emittedFirst {
                    emittedFirst = true
                    return current
                }
                let elapsed = track.interpolatedElapsedTime(at: current)
                let effectiveTime = Swift.max(0, (elapsed * speedMultiplier) + timeOffset)
                let activeIdx = LRCParser.activeLineIndex(in: lines, at: effectiveTime)
                let nextIdx = (activeIdx ?? -1) + 1
                guard nextIdx < lines.count else {
                    current = current.addingTimeInterval(3600)
                    return current
                }
                let effectiveRate = Swift.max(0.05, (track.playbackRate > 0 ? track.playbackRate : 1.0) * speedMultiplier)
                let delta = Swift.max(0.08, ((lines[nextIdx].time - effectiveTime) / effectiveRate) + 0.02)
                current = current.addingTimeInterval(delta)
                return current
            }
        }
    }

    @ViewBuilder
    private func collapsedMusicLyricsStrip(isDark: Bool, primaryText: Color) -> some View {
        if case .synced(let lines) = musicStore.lyricsState, !lines.isEmpty {
            let activelyTicking = (musicStore.currentTrack?.isPlaying == true) && !musicStore.isDisplayInactive && !state.isHiddenForFullscreen
            if activelyTicking, let track = musicStore.currentTrack {
                TimelineView(
                    MiniNotchLyricTimelineSchedule(
                        lines: lines,
                        track: track,
                        speedMultiplier: musicStore.lyricSpeedMultiplier,
                        timeOffset: musicStore.lyricTimeOffset
                    )
                ) { context in
                    collapsedMusicLyricsPairView(lines: lines, at: context.date, isDark: isDark, primaryText: primaryText)
                }
            } else {
                collapsedMusicLyricsPairView(lines: lines, at: .now, isDark: isDark, primaryText: primaryText)
            }
        }
    }

    private func collapsedMusicLyricsPairView(lines: [LyricLine], at date: Date, isDark: Bool, primaryText: Color) -> some View {
        let elapsed = musicStore.currentTrack?.interpolatedElapsedTime(at: date) ?? 0
        let effectiveTime = max(0, (elapsed * musicStore.lyricSpeedMultiplier) + musicStore.lyricTimeOffset)
        let activeIdx = LRCParser.activeLineIndex(in: lines, at: effectiveTime)
        let pair = MusicStore.syncedLyricPair(in: lines, activeIndex: activeIdx)

        return VStack(spacing: 1) {
            Text(pair.active)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(primaryText)
                .lineLimit(1)
                .truncationMode(.tail)
                .id("mini-active-\(activeIdx ?? -1)")
                .transition(
                    .asymmetric(
                        insertion: .move(edge: .bottom).combined(with: .opacity),
                        removal: .move(edge: .top).combined(with: .opacity)
                    )
                )
            if let nextText = pair.next {
                Text(nextText)
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(isDark ? Color.white.opacity(0.55) : Color.black.opacity(0.50))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .id("mini-next-\(activeIdx ?? -1)")
                    .transition(
                        .asymmetric(
                            insertion: .move(edge: .bottom).combined(with: .opacity),
                            removal: .move(edge: .top).combined(with: .opacity)
                        )
                    )
            }
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .clipped()
        .animation(.spring(response: 0.42, dampingFraction: 0.86), value: activeIdx)
        .padding(.horizontal, 14)
        .padding(.bottom, 5)
    }

    private func formattedReceiveTimeLeft(at date: Date) -> String {
        guard let deadline = localReceiveStore.inactivityDeadline else { return "Live" }
        let remaining = max(0, deadline.timeIntervalSince(date))
        let totalSeconds = Int(remaining.rounded(.down))
        return String(format: "%02d:%02d", totalSeconds / 60, totalSeconds % 60)
    }

    @ViewBuilder
    private func collapsedStatusTrailingText(status: CollapsedStatusInfo, primaryText: Color) -> some View {
        let displayActive = !musicStore.isDisplayInactive && !state.isHiddenForFullscreen
        if status.liveKind != .none {
            if displayActive {
                TimelineView(.periodic(from: .now, by: 1.0)) { context in
                    let liveText: String = {
                        switch status.liveKind {
                        case .pomodoro:
                            return timersStore.formattedPomodoroRemaining(at: context.date)
                        case .countdown:
                            return timersStore.formattedCountdownMMSS(at: context.date)
                        case .stopwatch:
                            return timersStore.formattedStopwatchMMSS(at: context.date)
                        case .eyeRest:
                            return timersStore.formattedEyeRestCountdown(at: context.date)
                        case .none:
                            return status.value
                        }
                    }()
                    Text(liveText)
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(status.valueColor)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
            } else {
                Text(status.value)
                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(status.valueColor)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
        } else if status.icon == "cup.and.saucer.fill" && caffeineManager.isActive && displayActive {
            TimelineView(.periodic(from: .now, by: 1.0)) { context in
                Text(caffeineManager.formattedCountdown(at: context.date))
                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(primaryText)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
        } else if status.icon == "qrcode"
                    && localReceiveStore.isSessionActive
                    && localReceiveStore.activeUploadCount == 0
                    && localReceiveStore.inactivityDeadline != nil
                    && displayActive {
            TimelineView(.periodic(from: .now, by: 1.0)) { context in
                Text(formattedReceiveTimeLeft(at: context.date))
                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(status.valueColor)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
        } else {
            Text(status.value)
                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(status.valueColor)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
    }

    @ViewBuilder
    private func collapsedStatusLeadingIcon(status: CollapsedStatusInfo) -> some View {
        if status.icon == Self.updateBannerIconToken {
            Image("MenuBarIcon")
                .renderingMode(.template)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 14, height: 10)
                .foregroundStyle(status.iconColor)
        } else {
            Image(systemName: status.icon)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(status.iconColor)
        }
    }

    @ViewBuilder
    private func collapsedMusicArtwork(palette: NotchAccentPalette) -> some View {
        let ambientColor = (settings.musicUseAlbumAccent ? musicStore.albumAccentColor : nil) ?? palette.ambient
        if let artwork = musicStore.miniArtwork ?? musicStore.fullArtwork {
            Image(nsImage: artwork)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: 18, height: 18)
                .clipShape(RoundedRectangle(cornerRadius: 4.5, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                        .strokeBorder(Color.white.opacity(settings.isDarkSurface ? 0.16 : 0.24), lineWidth: 0.5)
                )
        } else {
            RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                .fill(ambientColor.opacity(0.24))
                .frame(width: 18, height: 18)
                .overlay(
                    Image(systemName: "music.note")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(palette.accent)
                )
        }
    }

    private func statusDotColor(for module: NotchModule) -> Color? {
        if module == .shelf && (localReceiveStore.isSessionActive || (settings.shelfShowFileCountBadge && !shelfStore.items.isEmpty)) {
            return settings.accentColor.color
        }
        if module == .timers && (timersStore.isAnyTimerRunning || timersStore.isBreakPromptDue || timersStore.isEyeRestDue || timersStore.isCountdownComplete) {
            if timersStore.isEyeRestDue { return settings.eyeRestGlowColor.color }
            if timersStore.isBreakPromptDue || timersStore.isRunning { return settings.timersPomodoroGlowColor.color }
            if timersStore.isCountdownComplete || timersStore.isCountdownRunning { return settings.timersCountdownGlowColor.color }
            if timersStore.isStopwatchRunning { return settings.timersStopwatchGlowColor.color }
            return settings.timersPomodoroGlowColor.color
        }
        if module == .hydration && hydrationStore.isDue() {
            return settings.hydrationGlowColor.color
        }
        if module == .teleprompter && teleprompterStore.isPlaying {
            return settings.accentColor.color
        }
        if module == .prayerTimes && prayerTimesStore.isReminderGlowActive {
            return settings.prayerGlowColor.color
        }
        if module == .battery && batteryManager.activeAlert != nil {
            if batteryManager.percentage < 5 {
                return .red
            }
            if case .lowBattery = batteryManager.activeAlert {
                return settings.batteryLowGlowColor.color
            }
            return settings.batteryFullGlowColor.color
        }
        if module == .caffeine && (caffeineManager.isActive || caffeineManager.isComplete) {
            return settings.caffeineGlowColor.color
        }
        if module == .music && musicStore.currentTrack?.isPlaying == true {
            return settings.musicGlowColor.color
        }
        return nil
    }

    @ViewBuilder
    private var expandedModuleBody: some View {
        if state.isShowingUpdateView,
           updaterController.hasAvailableUpdate,
           let version = updaterController.availableUpdateVersion {
            NotchUpdateExpandedView(
                version: version,
                notes: updaterController.availableUpdateNotes,
                accentColor: readableAccent(for: settings.updateGlowColor.color, darkSurface: settings.isDarkSurface),
                onUpdateNow: {
                    updaterController.installAvailableUpdate()
                },
                onLater: {
                    updaterController.dismissMiniNotchUpdate()
                    state.isShowingUpdateView = false
                    state.collapse()
                },
                onSkip: {
                    updaterController.skipCurrentUpdate()
                    state.isShowingUpdateView = false
                    state.collapse()
                }
            )
        } else {
            ExpandedModuleContentView(
                activeModule: state.activeModule,
                hasEnabledModules: !enabledModules.isEmpty,
                state: state,
                settings: settings,
                shelfStore: shelfStore,
                localReceiveStore: localReceiveStore,
                clipboardStore: clipboardStore,
                timersStore: timersStore,
                mirrorCameraProvider: mirrorCameraProvider,
                hydrationStore: hydrationStore,
                teleprompterStore: teleprompterStore,
                prayerTimesStore: prayerTimesStore,
                batteryManager: batteryManager,
                caffeineManager: caffeineManager,
                musicStore: musicStore,
                onOpenMirrorPopOut: onOpenMirrorPopOut,
                onCloseMirrorPopOut: onCloseMirrorPopOut,
                onOpenTeleprompterPopOut: onOpenTeleprompterPopOut,
                onOpenFullscreenLyrics: onOpenFullscreenLyrics
            )
        }
    }

    private var navigationBar: some View {
        Group {
            if state.metrics.hasPhysicalNotch {
                let layout = NotchLayout.computeWingLayout(
                    enabledModules: enabledModules,
                    preferredLeftCount: effectiveLeftCount,
                    physicalNotchWidth: state.metrics.collapsedSize.width,
                    minimumExpandedWidth: AppSettings.defaultExpandedSize.width,
                    screenWidth: state.metrics.screenFrame.width
                )

                HStack(spacing: 0) {
                    // Left wing: dynamic auto-width with scroll fallback
                    Group {
                        if layout.needsScrolling {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: layout.itemSpacing) {
                                    ForEach(layout.leftItems) { module in
                                        moduleNavButton(for: module, compact: true)
                                    }
                                }
                            }
                            .scrollIndicators(.hidden)
                        } else {
                            HStack(spacing: layout.itemSpacing) {
                                ForEach(layout.leftItems) { module in
                                    moduleNavButton(for: module, compact: true)
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    // Center physical notch clearance
                    Spacer()
                        .frame(width: state.metrics.collapsedSize.width)

                    // Right wing: dynamic auto-width + pinned Settings button
                    HStack(spacing: layout.itemSpacing) {
                        if layout.needsScrolling {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: layout.itemSpacing) {
                                    ForEach(layout.rightItems) { module in
                                        moduleNavButton(for: module, compact: true)
                                    }
                                }
                            }
                            .scrollIndicators(.hidden)
                        } else {
                            ForEach(layout.rightItems) { module in
                                moduleNavButton(for: module, compact: true)
                            }
                        }

                        Button(action: onOpenPreferences) {
                            Image(systemName: "gearshape")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(.primary.opacity(0.82))
                                .frame(width: 24, height: 24)
                                .overlay(alignment: .topTrailing) {
                                    if updaterController.hasAvailableUpdate {
                                        Circle()
                                            .fill(readableAccent(for: settings.accentColor.color, darkSurface: settings.isDarkSurface))
                                            .frame(width: 5, height: 5)
                                            .offset(x: -2, y: 2)
                                    }
                                }
                        }
                        .buttonStyle(HoverCircleIconButtonStyle())
                        .help(updaterController.hasAvailableUpdate ? "Open Preferences (Update Available)" : "Open Preferences")
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .animation(.spring(response: 0.32, dampingFraction: 0.82), value: layout.wingWidth)
            } else {
                HStack(spacing: 6) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 3) {
                            ForEach(enabledModules) { module in
                                moduleNavButton(for: module, compact: false)
                            }
                        }
                    }

                    Spacer(minLength: 4)

                    Button(action: onOpenPreferences) {
                        Image(systemName: "gearshape")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.primary.opacity(0.82))
                            .frame(width: 24, height: 24)
                            .overlay(alignment: .topTrailing) {
                                if updaterController.hasAvailableUpdate {
                                    Circle()
                                        .fill(readableAccent(for: settings.accentColor.color, darkSurface: settings.isDarkSurface))
                                        .frame(width: 5, height: 5)
                                        .offset(x: -2, y: 2)
                                }
                            }
                    }
                    .buttonStyle(HoverCircleIconButtonStyle())
                    .help(updaterController.hasAvailableUpdate ? "Open Preferences (Update Available)" : "Open Preferences")
                }
            }
        }
    }

    private func moduleNavButton(for module: NotchModule, compact: Bool) -> some View {
        let isActive = state.isExpanded && !state.isShowingUpdateView && state.activeModule == module
        let isHighlighted = highlightedBarModule == module
        let isAnimatingOut = isHidingTempModule && tempVisibleBarModule == module
        let isAnimatingIn = isEnteringShowingModule && showingBarModule == module
        let isDarkSurface = settings.isDarkSurface
        let rawHighlightColor = glowColor(for: module)
        let highlightColor = readableAccent(for: rawHighlightColor, darkSurface: isDarkSurface)

        return Button {
            if state.isExpanded {
                withAnimation(.easeInOut(duration: 0.16)) {
                    state.isShowingUpdateView = false
                    state.activeModule = module
                }
            } else {
                state.expand(module: module)
            }
        } label: {
            let iconName = (module == .battery && batteryManager.isCharging)
                ? "battery.100percent.bolt"
                : module.systemImage
            Image(systemName: iconName)
                .font(.system(size: compact ? 11.5 : 12.5, weight: .semibold))
                .padding(.horizontal, compact ? 7 : 10)
                .padding(.vertical, compact ? 4 : 5)
                .overlay(alignment: .topTrailing) {
                    if let dotColor = statusDotColor(for: module) {
                        Circle()
                            .fill(readableAccent(for: dotColor, darkSurface: isDarkSurface))
                            .frame(width: 5, height: 5)
                            .offset(x: -2, y: 2)
                    }
                }
        }
        .buttonStyle(HoverCapsuleButtonStyle(
            normalBackground: isHighlighted ? highlightColor.opacity(0.28) : (isActive ? Color.primary.opacity(0.14) : Color.clear),
            hoverBackground: isHighlighted ? highlightColor.opacity(0.36) : (isActive ? Color.primary.opacity(0.20) : Color.primary.opacity(0.09)),
            normalForeground: isHighlighted ? highlightColor : (isActive ? .primary : .primary.opacity(0.68)),
            hoverForeground: isHighlighted ? highlightColor : .primary
        ))
        .shadow(color: isHighlighted ? highlightColor.opacity(0.75) : .clear, radius: isHighlighted ? 8 : 0)
        .scaleEffect((isAnimatingOut || isAnimatingIn) ? 0.2 : 1.0)
        .opacity((isAnimatingOut || isAnimatingIn) ? 0.0 : 1.0)
        .help(module.title)
    }

    private func handleShellDrop(providers: [NSItemProvider]) -> Bool {
        if !state.isExpanded {
            state.expand()
        }

        let fileProviders = providers.filter { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }
        guard !fileProviders.isEmpty else { return false }

        Task {
            var urls: [URL] = []
            for provider in fileProviders {
                if let url = await ShelfView.loadFileURL(from: provider) {
                    urls.append(url)
                }
            }
            if !urls.isEmpty {
                state.activeModule = .shelf
                shelfStore.add(urls: urls)
            }
        }
        return true
    }
}

private struct ExpandedModuleContentView: View {
    let activeModule: NotchModule
    let hasEnabledModules: Bool
    let state: NotchState
    let settings: AppSettings
    let shelfStore: ShelfStore
    let localReceiveStore: LocalReceiveStore
    let clipboardStore: ClipboardStore
    let timersStore: TimersStore
    let mirrorCameraProvider: () -> MirrorCameraManager
    let hydrationStore: HydrationStore
    let teleprompterStore: TeleprompterStore
    let prayerTimesStore: PrayerTimesStore
    let batteryManager: BatteryManager
    let caffeineManager: CaffeineManager
    let musicStore: MusicStore
    let onOpenMirrorPopOut: () -> Void
    let onCloseMirrorPopOut: () -> Void
    let onOpenTeleprompterPopOut: () -> Void
    let onOpenFullscreenLyrics: () -> Void

    var body: some View {
        Group {
            if !hasEnabledModules {
                Text("No modules enabled. Open Preferences to enable modules.")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.65))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Group {
                    switch activeModule {
                    case .shelf:
                        DropzoneView(
                            shelfStore: shelfStore,
                            localReceiveStore: localReceiveStore,
                            settings: settings,
                            notchState: state
                        )
                    case .clipboard:
                        ClipboardView(
                            store: clipboardStore,
                            settings: settings
                        )
                    case .timers:
                        TimersView(
                            store: timersStore,
                            settings: settings
                        )
                    case .mirror:
                        MirrorView(
                            cameraManager: mirrorCameraProvider(),
                            settings: settings,
                            onPopOut: onOpenMirrorPopOut,
                            onClosePopOut: onCloseMirrorPopOut
                        )
                    case .hydration:
                        HydrationView(
                            store: hydrationStore,
                            settings: settings
                        )
                    case .teleprompter:
                        TeleprompterView(
                            store: teleprompterStore,
                            settings: settings,
                            onPopOut: onOpenTeleprompterPopOut
                        )
                    case .prayerTimes:
                        PrayerTimesView(
                            store: prayerTimesStore,
                            settings: settings
                        )
                    case .battery:
                        BatteryView(
                            manager: batteryManager,
                            settings: settings
                        )
                    case .caffeine:
                        CaffeineView(
                            manager: caffeineManager,
                            settings: settings
                        )
                    case .music:
                        MusicView(
                            store: musicStore,
                            settings: settings,
                            onOpenFullscreenLyrics: onOpenFullscreenLyrics,
                            onPopoverVisibilityChanged: { isPresented in
                                state.isPopoverPresented = isPresented
                                if isPresented {
                                    state.cancelScheduledCollapse()
                                    state.cancelMenuBarHold()
                                }
                            }
                        )
                    }
                }
                .id(activeModule)
                .transition(.opacity)
            }
        }
    }
}

private struct NotchUpdateExpandedView: View {
    let version: String
    let notes: String?
    let accentColor: Color
    let onUpdateNow: () -> Void
    let onLater: () -> Void
    let onSkip: () -> Void

    var body: some View {
        ZStack(alignment: .topTrailing) {
            NotchCompletionView(
                icon: "arrow.down.circle",
                iconNSImage: AppIconHelper.image,
                tint: accentColor,
                title: "Update Available",
                subtitlePrefix: "Hello Notch ",
                subtitleHighlight: "v\(version)",
                subtitleSuffix: " is ready to install.",
                primaryTitle: "Update Now",
                dismissTitle: "Later",
                primaryAction: onUpdateNow,
                dismissAction: onLater
            )

            Button(action: onSkip) {
                Text("Skip This Version")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .pointerOnHover()
            .padding(.top, 8)
            .padding(.trailing, 14)
        }
    }
}
