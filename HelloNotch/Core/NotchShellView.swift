import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Traces only the visible outer perimeter of `NotchShape` (right ear → right → bottom → left → left ear)
/// WITHOUT the top horizontal edge touching the MacBook screen bezel, so strokes & blurs never leak at the top.
private struct NotchOpenOutlineShape: Shape {
    let shape: NotchShape
    var inset: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let earR = max(0, min(shape.concaveTopEarRadius, rect.width / 4, rect.height / 2))
        guard earR > 0 else {
            return shape.inset(by: inset).path(in: rect)
        }

        let r = CGRect(
            x: rect.minX + inset,
            y: rect.minY,
            width: max(0, rect.width - inset * 2),
            height: max(0, rect.height - inset)
        )
        let botR = max(0, min(shape.bottomCornerRadius - inset, (r.width - earR * 2) / 2, r.height / 2))

        var path = Path()
        // Start at top-right ear tip (no top horizontal edge!)
        path.move(to: CGPoint(x: r.maxX, y: r.minY))
        path.addQuadCurve(
            to: CGPoint(x: r.maxX - earR, y: r.minY + earR),
            control: CGPoint(x: r.maxX - earR, y: r.minY)
        )
        path.addLine(to: CGPoint(x: r.maxX - earR, y: r.maxY - botR))
        path.addQuadCurve(
            to: CGPoint(x: r.maxX - earR - botR, y: r.maxY),
            control: CGPoint(x: r.maxX - earR, y: r.maxY)
        )
        path.addLine(to: CGPoint(x: r.minX + earR + botR, y: r.maxY))
        path.addQuadCurve(
            to: CGPoint(x: r.minX + earR, y: r.maxY - botR),
            control: CGPoint(x: r.minX + earR, y: r.maxY)
        )
        path.addLine(to: CGPoint(x: r.minX + earR, y: r.minY + earR))
        path.addQuadCurve(
            to: CGPoint(x: r.minX, y: r.minY),
            control: CGPoint(x: r.minX + earR, y: r.minY)
        )
        return path
    }
}

private struct OrbitGlowBorderView: View {
    let shape: NotchShape
    let color: Color
    let maskTopEdge: Bool

    var body: some View {
        let outline = NotchOpenOutlineShape(shape: shape)
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            let angle = Angle.degrees((t * 110.0).truncatingRemainder(dividingBy: 360.0))
            let gradient = AngularGradient(
                stops: [
                    .init(color: .clear, location: 0.0),
                    .init(color: color.opacity(0.45), location: 0.06),
                    .init(color: color, location: 0.22),
                    .init(color: .white, location: 0.26),
                    .init(color: .clear, location: 0.31),
                    .init(color: .clear, location: 0.56),
                    .init(color: color, location: 0.65),
                    .init(color: .clear, location: 0.73),
                    .init(color: .clear, location: 1.0)
                ],
                center: .center,
                angle: angle
            )
            ZStack {
                if maskTopEdge {
                    outline.stroke(gradient, style: StrokeStyle(lineWidth: 10, lineCap: .round, lineJoin: .round))
                        .blur(radius: 7)
                    outline.stroke(gradient, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                        .blur(radius: 2.5)
                } else {
                    shape.stroke(gradient, lineWidth: 10).blur(radius: 7)
                    shape.stroke(gradient, lineWidth: 5).blur(radius: 2.5)
                }
            }
            .allowsHitTesting(false)
        }
    }
}

private struct OrbitGlowBorderStrokeView: View {
    let shape: NotchShape
    let color: Color
    let maskTopEdge: Bool

    var body: some View {
        let outline = NotchOpenOutlineShape(shape: shape, inset: 0.9)
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            let angle = Angle.degrees((t * 110.0).truncatingRemainder(dividingBy: 360.0))
            let gradient = AngularGradient(
                stops: [
                    .init(color: .clear, location: 0.0),
                    .init(color: color.opacity(0.35), location: 0.06),
                    .init(color: color, location: 0.22),
                    .init(color: .white, location: 0.26),
                    .init(color: .clear, location: 0.31),
                    .init(color: .clear, location: 0.56),
                    .init(color: color.opacity(0.9), location: 0.65),
                    .init(color: .clear, location: 0.73),
                    .init(color: .clear, location: 1.0)
                ],
                center: .center,
                angle: angle
            )
            Group {
                if maskTopEdge {
                    outline.stroke(gradient, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                } else {
                    shape.strokeBorder(gradient, lineWidth: 1.8)
                }
            }
            .allowsHitTesting(false)
        }
    }
}

private struct ShimmerGlowBorderView: View {
    let shape: NotchShape
    let color: Color
    let maskTopEdge: Bool

    var body: some View {
        let outline = NotchOpenOutlineShape(shape: shape)
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            let phase = (t * 0.55).truncatingRemainder(dividingBy: 1.0)
            let centerX = 1.4 - phase * 1.8
            let gradient = LinearGradient(
                stops: [
                    .init(color: .clear, location: 0.0),
                    .init(color: color.opacity(0.65), location: 0.25),
                    .init(color: color, location: 0.50),
                    .init(color: color.opacity(0.65), location: 0.75),
                    .init(color: .clear, location: 1.0)
                ],
                startPoint: UnitPoint(x: centerX - 0.38, y: 0.5),
                endPoint: UnitPoint(x: centerX + 0.38, y: 0.5)
            )
            ZStack {
                if maskTopEdge {
                    outline.stroke(gradient, style: StrokeStyle(lineWidth: 10, lineCap: .round, lineJoin: .round))
                        .blur(radius: 7)
                    outline.stroke(gradient, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                        .blur(radius: 2.5)
                } else {
                    shape.stroke(gradient, lineWidth: 10).blur(radius: 7)
                    shape.stroke(gradient, lineWidth: 5).blur(radius: 2.5)
                }
            }
            .allowsHitTesting(false)
        }
    }
}

nonisolated struct NotchShape: InsettableShape {
    var topCornerRadius: CGFloat
    var bottomCornerRadius: CGFloat
    var concaveTopEarRadius: CGFloat = 0
    var insetAmount: CGFloat = 0

    var animatableData: AnimatablePair<CGFloat, AnimatablePair<CGFloat, CGFloat>> {
        get { AnimatablePair(topCornerRadius, AnimatablePair(bottomCornerRadius, concaveTopEarRadius)) }
        set {
            topCornerRadius = newValue.first
            bottomCornerRadius = newValue.second.first
            concaveTopEarRadius = newValue.second.second
        }
    }

    func inset(by amount: CGFloat) -> some InsettableShape {
        var shape = self
        shape.insetAmount += amount
        return shape
    }

    func path(in rect: CGRect) -> Path {
        let insetRect = rect.insetBy(dx: insetAmount, dy: insetAmount)
        let earR = max(0, min(concaveTopEarRadius, insetRect.width / 4, insetRect.height / 2))
        let botR = max(0, min(bottomCornerRadius - insetAmount, (insetRect.width - earR * 2) / 2, insetRect.height / 2))

        if earR > 0 {
            var path = Path()
            // Top-left concave ear flaring smoothly from top bezel downward
            path.move(to: CGPoint(x: insetRect.minX, y: insetRect.minY))
            path.addLine(to: CGPoint(x: insetRect.maxX, y: insetRect.minY))
            path.addQuadCurve(
                to: CGPoint(x: insetRect.maxX - earR, y: insetRect.minY + earR),
                control: CGPoint(x: insetRect.maxX - earR, y: insetRect.minY)
            )
            path.addLine(to: CGPoint(x: insetRect.maxX - earR, y: insetRect.maxY - botR))
            path.addQuadCurve(
                to: CGPoint(x: insetRect.maxX - earR - botR, y: insetRect.maxY),
                control: CGPoint(x: insetRect.maxX - earR, y: insetRect.maxY)
            )
            path.addLine(to: CGPoint(x: insetRect.minX + earR + botR, y: insetRect.maxY))
            path.addQuadCurve(
                to: CGPoint(x: insetRect.minX + earR, y: insetRect.maxY - botR),
                control: CGPoint(x: insetRect.minX + earR, y: insetRect.maxY)
            )
            path.addLine(to: CGPoint(x: insetRect.minX + earR, y: insetRect.minY + earR))
            path.addQuadCurve(
                to: CGPoint(x: insetRect.minX, y: insetRect.minY),
                control: CGPoint(x: insetRect.minX + earR, y: insetRect.minY)
            )
            path.closeSubpath()
            return path
        }

        let topR = max(0, min(topCornerRadius - insetAmount, min(insetRect.width, insetRect.height) / 2))

        var path = Path()
        path.move(to: CGPoint(x: insetRect.minX + topR, y: insetRect.minY))
        path.addLine(to: CGPoint(x: insetRect.maxX - topR, y: insetRect.minY))
        path.addQuadCurve(
            to: CGPoint(x: insetRect.maxX, y: insetRect.minY + topR),
            control: CGPoint(x: insetRect.maxX, y: insetRect.minY)
        )
        path.addLine(to: CGPoint(x: insetRect.maxX, y: insetRect.maxY - botR))
        path.addQuadCurve(
            to: CGPoint(x: insetRect.maxX - botR, y: insetRect.maxY),
            control: CGPoint(x: insetRect.maxX, y: insetRect.maxY)
        )
        path.addLine(to: CGPoint(x: insetRect.minX + botR, y: insetRect.maxY))
        path.addQuadCurve(
            to: CGPoint(x: insetRect.minX, y: insetRect.maxY - botR),
            control: CGPoint(x: insetRect.minX, y: insetRect.maxY)
        )
        path.addLine(to: CGPoint(x: insetRect.minX, y: insetRect.minY + topR))
        path.addQuadCurve(
            to: CGPoint(x: insetRect.minX + topR, y: insetRect.minY),
            control: CGPoint(x: insetRect.minX, y: insetRect.minY)
        )
        path.closeSubpath()
        return path
    }
}

struct NotchShellView: View {
    @ObservedObject var state: NotchState
    @ObservedObject var settings: AppSettings
    @ObservedObject var shelfStore: ShelfStore
    let clipboardStore: ClipboardStore
    @ObservedObject var timersStore: TimersStore
    let mirrorCameraManager: MirrorCameraManager
    @ObservedObject var hydrationStore: HydrationStore
    @ObservedObject var teleprompterStore: TeleprompterStore
    @ObservedObject var prayerTimesStore: PrayerTimesStore
    @ObservedObject var batteryManager: BatteryManager
    @ObservedObject var caffeineManager: CaffeineManager
    let onOpenMirrorPopOut: () -> Void
    let onCloseMirrorPopOut: () -> Void
    let onOpenTeleprompterPopOut: () -> Void
    let isTeleprompterPopOutOpen: () -> Bool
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

    private var effectiveLeftCount: Int {
        settings.leftSideModules(from: settings.orderedModules)
            .filter { enabledModules.contains($0) }
            .count
    }

    private var expandedSize: CGSize {
        let base = AppSettings.defaultExpandedSize
        let extraTop: CGFloat = state.metrics.hasPhysicalNotch ? state.metrics.topSafeHeight : 0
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
        let icon: String
        let iconColor: Color
        let label: String
        let value: String
        let valueColor: Color

        static func measureWidth(_ text: String) -> CGFloat {
            let font = NSFont.systemFont(ofSize: 10.5, weight: .semibold)
            let attrs: [NSAttributedString.Key: Any] = [.font: font]
            return ceil((text as NSString).size(withAttributes: attrs).width)
        }

        func dynamicWingWidth(showShelf: Bool) -> CGFloat {
            let shelfExtra: CGFloat = showShelf ? 18 : 0
            let leftNeeded = shelfExtra + 16 + 14
            let rightNeeded = Self.measureWidth(value) + 18
            return max(leftNeeded, rightNeeded, 32)
        }

        func dynamicPillWidth(showShelf: Bool) -> CGFloat {
            let shelfExtra: CGFloat = showShelf ? 16 : 0
            let leftNeeded = shelfExtra + 14
            let rightNeeded = Self.measureWidth(value)
            return max(68, leftNeeded + 8 + rightNeeded + 18)
        }
    }

    private var activeCollapsedStatus: CollapsedStatusInfo? {
        let whiteText = Color.white.opacity(0.95)

        if isHydrationGlowActive {
            return CollapsedStatusInfo(
                icon: "drop.fill",
                iconColor: settings.hydrationGlowColor.color,
                label: "Drink",
                value: "Drink Up",
                valueColor: whiteText
            )
        }
        if isPrayerGlowActive {
            return CollapsedStatusInfo(
                icon: "moon.stars.fill",
                iconColor: settings.prayerGlowColor.color,
                label: "Shalat",
                value: "Prayer Time",
                valueColor: whiteText
            )
        }
        if settings.enableTimers && timersStore.isEyeRestDue {
            return CollapsedStatusInfo(
                icon: "eye.fill",
                iconColor: settings.eyeRestGlowColor.color,
                label: "Eye Rest",
                value: timersStore.formattedEyeRestCountdown,
                valueColor: whiteText
            )
        }
        if settings.enableTimers && settings.timersShowCollapsedCountdown {
            if timersStore.isBreakPromptDue {
                return CollapsedStatusInfo(
                    icon: "chair.lounge.fill",
                    iconColor: .orange,
                    label: "Break",
                    value: "Break Time",
                    valueColor: whiteText
                )
            }
            if timersStore.isCountdownComplete {
                return CollapsedStatusInfo(
                    icon: "timer",
                    iconColor: settings.timersCountdownGlowColor.color,
                    label: "Timer",
                    value: "Time's Up",
                    valueColor: whiteText
                )
            }
            if timersStore.isRunning {
                return CollapsedStatusInfo(
                    icon: timersStore.isBreakMode ? "chair.lounge.fill" : "timer",
                    iconColor: timersStore.isBreakMode ? .orange : settings.timersPomodoroGlowColor.color,
                    label: timersStore.isBreakMode ? "Break" : "Focus",
                    value: timersStore.formattedRemaining,
                    valueColor: whiteText
                )
            }
            if timersStore.isCountdownRunning {
                return CollapsedStatusInfo(
                    icon: "timer",
                    iconColor: settings.timersCountdownGlowColor.color,
                    label: "Timer",
                    value: timersStore.formattedCountdownRemaining,
                    valueColor: whiteText
                )
            }
            if timersStore.isStopwatchRunning {
                return CollapsedStatusInfo(
                    icon: "stopwatch.fill",
                    iconColor: settings.timersStopwatchGlowColor.color,
                    label: "Stopwatch",
                    value: TimersStore.formatMMSS(timersStore.stopwatchElapsed),
                    valueColor: whiteText
                )
            }
        }
        let prayerLeadSeconds = Double(settings.prayerCollapsedLeadMinutes * 60)
        let isBatteryLow = batteryManager.percentage <= settings.batteryLowAlertThreshold
        let isBatteryFullOrLimit = batteryManager.isPluggedIn
            && (batteryManager.percentage >= settings.batteryFullAlertThreshold || batteryManager.percentage >= 100)
        let shouldShowBatteryCollapsed = batteryManager.isCharging || isBatteryLow || isBatteryFullOrLimit

        if settings.enableBattery,
           settings.batteryShowCollapsedIndicator,
           shouldShowBatteryCollapsed {
            let color: Color
            if batteryManager.percentage < 5 {
                color = .red
            } else if isBatteryLow {
                color = settings.batteryLowGlowColor.color
            } else {
                color = settings.batteryFullGlowColor.color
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
                valueColor: whiteText
            )
        }
        if settings.enableCaffeine,
           settings.caffeineShowCollapsedIndicator,
           caffeineManager.isComplete {
            return CollapsedStatusInfo(
                icon: "cup.and.saucer.fill",
                iconColor: settings.caffeineGlowColor.color,
                label: "Awake",
                value: "Awake Ended",
                valueColor: whiteText
            )
        }
        if settings.enableCaffeine,
           settings.caffeineShowCollapsedIndicator,
           caffeineManager.isActive {
            return CollapsedStatusInfo(
                icon: "cup.and.saucer.fill",
                iconColor: settings.caffeineGlowColor.color,
                label: "Awake",
                value: caffeineManager.formattedCountdown(),
                valueColor: whiteText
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
                iconColor: settings.prayerGlowColor.color,
                label: next.prayer.title,
                value: value,
                valueColor: .white.opacity(0.95)
            )
        }
        return nil
    }

    private var collapsedDisplaySize: CGSize {
        var width = state.metrics.collapsedSize.width
        let showShelf = !shelfStore.items.isEmpty && settings.shelfShowFileCountBadge
        let status = activeCollapsedStatus

        if status != nil || showShelf {
            if state.metrics.hasPhysicalNotch {
                let wingWidth: CGFloat
                if let status {
                    wingWidth = status.dynamicWingWidth(showShelf: showShelf)
                } else {
                    let countWidth = CollapsedStatusInfo.measureWidth("\(shelfStore.items.count)")
                    wingWidth = max(16 + 14, countWidth + 18, 30)
                }
                width = state.metrics.collapsedSize.width + wingWidth * 2
            } else {
                if let status {
                    width = status.dynamicPillWidth(showShelf: showShelf)
                } else {
                    width = max(state.metrics.collapsedSize.width, 52)
                }
            }
        }
        let collapsedHeight = max(24, state.metrics.collapsedSize.height + (state.metrics.hasPhysicalNotch ? 3 : 4) + settings.notchHeightOffset)
        return CGSize(width: width, height: collapsedHeight)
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
            let height = max(24, max(state.metrics.topSafeHeight, state.metrics.collapsedSize.height) + 3 + settings.notchHeightOffset)
            return CGSize(width: max(base.width, layout.totalBarWidth), height: height)
        }
        return CGSize(width: base.width, height: max(32, 45 + settings.notchHeightOffset))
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
        if settings.notchShapeTheme == .obsidianCapsule {
            return NotchMetrics.fallbackTopMargin
        }
        return state.metrics.hasPhysicalNotch ? 0 : NotchMetrics.fallbackTopMargin
    }

    private var topCornerRadius: CGFloat {
        if settings.notchShapeTheme == .obsidianCapsule {
            return (state.isExpanded || state.isPeeking || state.isPlayingHelloIntro) ? 18 : currentSize.height / 2
        }
        if state.metrics.hasPhysicalNotch {
            return 0
        }
        return (state.isExpanded || state.isPeeking || state.isPlayingHelloIntro) ? 16 : currentSize.height / 2
    }

    private var bottomCornerRadius: CGFloat {
        if settings.notchShapeTheme == .obsidianCapsule {
            return (state.isExpanded || state.isPeeking || state.isPlayingHelloIntro) ? 22 : currentSize.height / 2
        }
        if state.isExpanded {
            return 22
        }
        if state.isPeeking {
            return state.metrics.hasPhysicalNotch ? 14 : 16
        }
        if state.isPlayingHelloIntro {
            return state.metrics.hasPhysicalNotch ? 18 : 20
        }
        return state.metrics.hasPhysicalNotch ? 14 : currentSize.height / 2
    }

    private var concaveTopEarRadius: CGFloat {
        guard state.metrics.hasPhysicalNotch else { return 0 }
        let isOpen = state.isExpanded || state.isPeeking || state.isPlayingHelloIntro
        switch settings.notchShapeTheme {
        case .obsidianCapsule:
            return 0
        case .stealthMicro:
            return 6
        case .cupertinoClassic:
            return isOpen ? 16 : 8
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
        let shape = NotchShape(
            topCornerRadius: topCornerRadius,
            bottomCornerRadius: bottomCornerRadius,
            concaveTopEarRadius: earR
        )

        VStack(spacing: 0) {
            attachLifecycleObservers(
                to: ZStack(alignment: .top) {
                notchBackground
                if state.isExpanded || state.isPeeking {
                    if state.isPeeking && !state.isExpanded {
                        Color.clear
                            .contentShape(Rectangle())
                            .onTapGesture {
                                state.expand(module: activeGlowModule())
                            }
                    }

                    VStack(spacing: state.metrics.hasPhysicalNotch ? 8 : 10) {
                        navigationBar
                            .frame(height: state.metrics.hasPhysicalNotch ? state.metrics.topSafeHeight : nil)
                            .padding(.top, state.metrics.hasPhysicalNotch ? 0 : 10)

                        if state.isExpanded {
                            expandedModuleBody
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .transition(.opacity)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.bottom, state.isExpanded ? 12 : 0)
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
                            HelloIntroView {
                                withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
                                    state.finishHelloIntro()
                                }
                            }
                            .padding(.bottom, 10)
                            Spacer(minLength: 0)
                        } else {
                            Spacer(minLength: 0)
                            HelloIntroView {
                                withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
                                    state.finishHelloIntro()
                                }
                            }
                            .padding(.bottom, 10)
                            Spacer(minLength: 0)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.horizontal, earR)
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
            .frame(width: currentSize.width + earR * 2, height: currentSize.height, alignment: .top)
            .clipShape(shape)
            .overlay(
                shape
                    .strokeBorder(borderColor, lineWidth: settings.showNotchBorder ? (settings.skinMode == .darkSolid ? 0.5 : 0.75) : 0)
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
                radius: settings.showNotchShadowGlow ? (isAnyGlowActive ? (isGlowPulsing ? 18 : 8) : (state.isExpanded ? 14 : (state.isPeeking ? 9 : 6))) : 0,
                x: 0,
                y: settings.showNotchShadowGlow ? (isAnyGlowActive ? (isGlowPulsing ? 4 : 1) : (state.isExpanded ? 6 : (state.isPeeking ? 3 : 2))) : 0
            )
            .padding(.top, topPadding)
            .animation(
                settings.notchAnimationStyle.animation(duration: settings.notchAnimationDuration),
                value: shellPhase
            )
            .animation(.spring(response: 0.3, dampingFraction: 0.85), value: settings.notchHeightLevel)
            .animation(.spring(response: 0.35, dampingFraction: 0.85), value: settings.notchShapeTheme)
            .animation(.spring(response: 0.32, dampingFraction: 0.82), value: enabledModules.count)
            .animation(.spring(response: 0.32, dampingFraction: 0.82), value: settings.leftMenuCount)
            .animation(.easeInOut(duration: 0.25), value: timersStore.isAnyTimerRunning)
            .animation(.easeInOut(duration: 0.25), value: timersStore.isEyeRestDue)
            .animation(.easeInOut(duration: 0.25), value: timersStore.isBreakPromptDue)
            .animation(.easeInOut(duration: 0.25), value: timersStore.isCountdownComplete)
            .animation(.easeInOut(duration: 0.25), value: hydrationStore.isReminderDue)
            .animation(.easeInOut(duration: 0.25), value: prayerTimesStore.isReminderGlowActive)
            .animation(.easeInOut(duration: 0.25), value: caffeineManager.isComplete)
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
                updateGlowPulseState()
            }
            )

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .environment(\.colorScheme, (settings.skinMode == .light && (state.isExpanded || state.isPeeking)) ? .light : .dark)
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
            .onChange(of: settings.notchShapeTheme) { _, _ in triggerGlowPreview() }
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
            .onChange(of: state.isExpanded) { _, expanded in
                syncMirrorLifecycle()
                syncTeleprompterLifecycle()
                if !expanded {
                    clipboardStore.clearMemoryCache()
                }
            }
            .onChange(of: state.activeModule) { _, active in
                syncMirrorLifecycle()
                syncTeleprompterLifecycle()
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
            .onReceive(NotificationCenter.default.publisher(for: .notchMenuOrderPreviewChanged)) { notification in
                guard let active = notification.userInfo?["active"] as? Bool else { return }
                handleMenuOrderPreview(active: active)
            }
            .onDisappear(perform: cancelGlowTasks)
    }

    private func handleMenuOrderPreview(active: Bool) {
        guard !state.isExpanded, !state.isHiddenForFullscreen, !state.isPlayingHelloIntro else { return }
        barTransitionTask?.cancel()
        state.cancelScheduledPeek()
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
            state.isPeeking = active
            state.isPassiveMenuPreview = active
        }
    }

    private func cancelGlowTasks() {
        glowAutoDismissTask?.cancel()
        glowAutoDismissTask = nil
        glowPreviewTask?.cancel()
        glowPreviewTask = nil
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
            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                state.isPeeking = true
                state.isPassiveMenuPreview = true
            }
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
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                        state.isPeeking = false
                        state.isPassiveMenuPreview = false
                    }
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
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                        state.isPeeking = false
                        state.isPassiveMenuPreview = false
                    }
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

    private func triggerModuleGlowPreview(module: NotchModule, color: Color, timerMode: TimerMode? = nil) {
        guard !state.isHiddenForFullscreen, !state.isPlayingHelloIntro else { return }
        let wasExpanded = state.isExpanded
        if let timerMode {
            timersStore.mode = timerMode
        }
        withAnimation(settings.notchAnimationStyle.animation(duration: settings.notchAnimationDuration)) {
            state.expand(module: module)
        }

        if wasExpanded {
            state.scheduleHoverCollapse(delay: 5.0)
            triggerGlowPreview(color: color)
        } else {
            // Wait for the notch expand animation to finish first, then turn on the glow preview cleanly.
            let expandDelay = max(0.22, settings.notchAnimationDuration)
            state.scheduleHoverCollapse(delay: 5.0 + expandDelay)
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
            mirrorCameraManager.setNotchMirrorActive(false)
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

    private var isModuleAlertGlowActive: Bool {
        isHydrationGlowActive || isPrayerGlowActive || isTimersGlowActive || isBatteryGlowActive || isCaffeineGlowActive
    }

    private var isAnyGlowActive: Bool {
        isHelloGlowActive || state.isPreviewingGlow || isModuleAlertGlowActive
    }

    private func activeGlowModule() -> NotchModule? {
        if isHydrationGlowActive { return .hydration }
        if isPrayerGlowActive { return .prayerTimes }
        if isTimersGlowActive { return .timers }
        if isBatteryGlowActive { return .battery }
        if isCaffeineGlowActive { return .caffeine }
        return nil
    }

    private func ensureActiveModuleEnabled() {
        // Allow a background-only module to remain open while its glow alert is active.
        if activeGlowModule() == state.activeModule {
            return
        }
        guard !enabledModules.contains(state.activeModule),
              let first = enabledModules.first else { return }
        state.activeModule = first
    }

    @ViewBuilder
    private var notchBackground: some View {
        let isOpen = state.isExpanded || state.isPeeking
        ZStack {
            // Base always matches physical black bezel when minimized/collapsed.
            Color.black

            switch settings.skinMode {
            case .darkSolid:
                EmptyView()
            case .adaptiveGlass:
                if isOpen {
                    ZStack {
                        VisualEffectBackground(material: .hudWindow, blendingMode: .behindWindow, state: .active)
                        Color.black.opacity(0.38)
                    }
                }
            case .light:
                if isOpen {
                    Color(white: 0.96)
                }
            }
        }
    }

    private var borderColor: Color {
        guard settings.showNotchBorder else { return .clear }
        if isAnyGlowActive {
            return .clear
        }
        switch settings.skinMode {
        case .adaptiveGlass:
            return .white.opacity(0.18)
        case .light:
            return state.isExpanded ? .black.opacity(0.12) : .clear
        case .darkSolid:
            return state.isExpanded ? .white.opacity(0.10) : .clear
        }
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
        if isTimersGlowActive {
            if timersStore.isEyeRestDue {
                return settings.eyeRestGlowColor.color
            }
            if timersStore.isCountdownComplete {
                return settings.timersCountdownGlowColor.color
            }
            if timersStore.isBreakPromptDue {
                return .orange
            }
            return settings.timersPomodoroGlowColor.color
        }
        if isPrayerGlowActive {
            return settings.prayerGlowColor.color
        }
        if isCaffeineGlowActive {
            return settings.caffeineGlowColor.color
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
        return settings.accentColor.color
    }

    private var glowShadowColor: Color {
        guard settings.showNotchShadowGlow else { return .clear }
        let intensity = isGlowPulsing ? 0.78 : 0.35
        if isAnyGlowActive {
            return activeGlowBaseColor.opacity(intensity)
        }
        return state.isExpanded ? .black.opacity(0.35) : .black.opacity(state.metrics.hasPhysicalNotch ? 0 : 0.28)
    }

    private var collapsedContent: some View {
        let showShelf = !shelfStore.items.isEmpty && settings.shelfShowFileCountBadge
        let status = activeCollapsedStatus
        let isSingleLeftIcon = (showShelf && status == nil) || (!showShelf && status != nil)

        return Group {
            if state.metrics.hasPhysicalNotch && (status != nil || showShelf) {
                HStack(spacing: 0) {
                    // Left wing: icon(s) only (centered when single icon)
                    HStack(spacing: 5) {
                        if showShelf {
                            Image(systemName: "tray.and.arrow.down.fill")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(settings.accentColor.color)
                        }
                        if let status {
                            Image(systemName: status.icon)
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(status.iconColor)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: isSingleLeftIcon ? .center : .trailing)
                    .padding(.horizontal, isSingleLeftIcon ? 6 : 8)

                    // Center physical notch clearance
                    Spacer()
                        .frame(width: state.metrics.collapsedSize.width)

                    // Right wing: timer / time / status detail only
                    HStack(spacing: 4) {
                        if let status {
                            if status.icon == "cup.and.saucer.fill" && caffeineManager.isActive {
                                TimelineView(.periodic(from: .now, by: 1.0)) { context in
                                    Text(caffeineManager.formattedCountdown(at: context.date))
                                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                                        .monospacedDigit()
                                        .foregroundStyle(.white.opacity(0.95))
                                        .lineLimit(1)
                                }
                            } else {
                                Text(status.value)
                                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(status.valueColor)
                                    .lineLimit(1)
                            }
                        } else if showShelf {
                            Text("\(shelfStore.items.count)")
                                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(.white.opacity(0.92))
                                .lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 8)
                    .padding(.trailing, 6)
                }
            } else {
                HStack(spacing: 6) {
                    if showShelf {
                        Image(systemName: "tray.and.arrow.down.fill")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(settings.accentColor.color)
                    }
                    if let status {
                        Image(systemName: status.icon)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(status.iconColor)
                        Spacer(minLength: 4)
                        Text(status.value)
                            .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(status.valueColor)
                            .lineLimit(1)
                    } else if !showShelf && !state.metrics.hasPhysicalNotch {
                        Image(systemName: "sparkle")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(settings.accentColor.color)
                        Text("Hello Notch")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.9))
                    }
                }
                .padding(.horizontal, 10)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func statusDotColor(for module: NotchModule) -> Color? {
        if module == .shelf && settings.shelfShowFileCountBadge && !shelfStore.items.isEmpty {
            return settings.accentColor.color
        }
        if module == .timers && (timersStore.isAnyTimerRunning || timersStore.isBreakPromptDue || timersStore.isEyeRestDue) {
            if timersStore.isEyeRestDue { return settings.eyeRestGlowColor.color }
            return timersStore.isBreakPromptDue ? Color.orange : settings.accentColor.color
        }
        if module == .hydration && hydrationStore.isDue() {
            return settings.hydrationGlowColor.color
        }
        if module == .teleprompter && teleprompterStore.isPlaying {
            return Color.orange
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
        if module == .caffeine && caffeineManager.isActive {
            return Color.orange
        }
        return nil
    }

    private var expandedModuleBody: some View {
        ExpandedModuleContentView(
            activeModule: state.activeModule,
            hasEnabledModules: !enabledModules.isEmpty,
            state: state,
            settings: settings,
            shelfStore: shelfStore,
            clipboardStore: clipboardStore,
            timersStore: timersStore,
            mirrorCameraManager: mirrorCameraManager,
            hydrationStore: hydrationStore,
            teleprompterStore: teleprompterStore,
            prayerTimesStore: prayerTimesStore,
            batteryManager: batteryManager,
            caffeineManager: caffeineManager,
            onOpenMirrorPopOut: onOpenMirrorPopOut,
            onCloseMirrorPopOut: onCloseMirrorPopOut,
            onOpenTeleprompterPopOut: onOpenTeleprompterPopOut
        )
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
                        }
                        .buttonStyle(HoverCircleIconButtonStyle())
                        .help("Open Preferences")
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
                    }
                    .buttonStyle(HoverCircleIconButtonStyle())
                    .help("Open Preferences")
                }
            }
        }
    }

    private func moduleNavButton(for module: NotchModule, compact: Bool) -> some View {
        let isActive = state.isExpanded && state.activeModule == module
        let isHighlighted = highlightedBarModule == module
        let isAnimatingOut = isHidingTempModule && tempVisibleBarModule == module
        let isAnimatingIn = isEnteringShowingModule && showingBarModule == module
        let highlightColor = glowColor(for: module)

        return Button {
            if state.isExpanded {
                withAnimation(.easeInOut(duration: 0.16)) {
                    state.activeModule = module
                }
            } else {
                state.expand(module: module)
            }
        } label: {
            HStack(spacing: compact ? 3 : 4) {
                Image(systemName: module.systemImage)
                    .font(.system(size: compact ? 11.5 : 12.5, weight: .semibold))

                if let dotColor = statusDotColor(for: module) {
                    Circle()
                        .fill(dotColor)
                        .frame(width: 4.5, height: 4.5)
                }
            }
            .padding(.horizontal, compact ? 7 : 10)
            .padding(.vertical, compact ? 4 : 5)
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
    let clipboardStore: ClipboardStore
    let timersStore: TimersStore
    let mirrorCameraManager: MirrorCameraManager
    let hydrationStore: HydrationStore
    let teleprompterStore: TeleprompterStore
    let prayerTimesStore: PrayerTimesStore
    let batteryManager: BatteryManager
    let caffeineManager: CaffeineManager
    let onOpenMirrorPopOut: () -> Void
    let onCloseMirrorPopOut: () -> Void
    let onOpenTeleprompterPopOut: () -> Void

    var body: some View {
        Group {
            if !hasEnabledModules {
                Text("No modules enabled. Open Preferences to enable modules.")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.65))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                switch activeModule {
                case .shelf:
                    DropzoneView(
                        shelfStore: shelfStore,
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
                        cameraManager: mirrorCameraManager,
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
                }
            }
        }
    }
}
