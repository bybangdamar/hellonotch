import AppKit
import Combine
import Foundation
import SwiftUI

final class NotchPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

final class NotchWindowController {
    let panel: NotchPanel
    private let state: NotchState
    private let settings: AppSettings
    private let shelfStore: ShelfStore
    private let clipboardStore: ClipboardStore
    private let timersStore: TimersStore
    private let mirrorCameraManager: MirrorCameraManager
    private let hydrationStore: HydrationStore
    private let teleprompterStore: TeleprompterStore
    private let prayerTimesStore: PrayerTimesStore
    private let batteryManager: BatteryManager
    private let caffeineManager: CaffeineManager
    private let onOpenMirrorPopOut: () -> Void
    private let onCloseMirrorPopOut: () -> Void
    private let onOpenTeleprompterPopOut: () -> Void
    private let isTeleprompterPopOutOpen: () -> Bool
    private let onOpenPreferences: () -> Void

    private var globalMonitors: [Any] = []
    private var localMonitors: [Any] = []
    private var observers: [NSObjectProtocol] = []
    private var cancellables: Set<AnyCancellable> = []

    init(
        state: NotchState,
        settings: AppSettings,
        shelfStore: ShelfStore,
        clipboardStore: ClipboardStore,
        timersStore: TimersStore,
        mirrorCameraManager: MirrorCameraManager,
        hydrationStore: HydrationStore,
        teleprompterStore: TeleprompterStore,
        prayerTimesStore: PrayerTimesStore,
        batteryManager: BatteryManager,
        caffeineManager: CaffeineManager,
        onOpenMirrorPopOut: @escaping () -> Void,
        onCloseMirrorPopOut: @escaping () -> Void,
        onOpenTeleprompterPopOut: @escaping () -> Void,
        isTeleprompterPopOutOpen: @escaping () -> Bool,
        onOpenPreferences: @escaping () -> Void
    ) {
        self.state = state
        self.settings = settings
        self.shelfStore = shelfStore
        self.clipboardStore = clipboardStore
        self.timersStore = timersStore
        self.mirrorCameraManager = mirrorCameraManager
        self.hydrationStore = hydrationStore
        self.teleprompterStore = teleprompterStore
        self.prayerTimesStore = prayerTimesStore
        self.batteryManager = batteryManager
        self.caffeineManager = caffeineManager
        self.onOpenMirrorPopOut = onOpenMirrorPopOut
        self.onCloseMirrorPopOut = onCloseMirrorPopOut
        self.onOpenTeleprompterPopOut = onOpenTeleprompterPopOut
        self.isTeleprompterPopOutOpen = isTeleprompterPopOutOpen
        self.onOpenPreferences = onOpenPreferences

        let initialFrame = NotchGeometry.panelFrame(
            for: state.metrics,
            expandedSize: Self.effectiveExpandedSize(for: state.metrics, baseSize: settings.notchSize.expandedSize)
        )

        self.panel = NotchPanel(
            contentRect: initialFrame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        configurePanel()
        installRootView()
        bindState()
        installEventMonitors()
        installScreenObservers()
        updateMouseInteractivity()
        updateFullscreenVisibility()
    }

    deinit {
        tearDown()
    }

    func show() {
        updateMetricsAndFrame()
        panel.orderFrontRegardless()
    }

    func expandAndFocus(module: NotchModule? = nil) {
        updateMetricsAndFrame()
        state.isHiddenForFullscreen = false
        panel.orderFrontRegardless()
        state.expand(module: module)
        panel.ignoresMouseEvents = false
        if panel.canBecomeKey && !panel.isKeyWindow {
            panel.makeKey()
        }
    }

    func tearDown() {
        for monitor in globalMonitors {
            NSEvent.removeMonitor(monitor)
        }
        globalMonitors.removeAll()

        for monitor in localMonitors {
            NSEvent.removeMonitor(monitor)
        }
        localMonitors.removeAll()

        for observer in observers {
            NotificationCenter.default.removeObserver(observer)
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
        observers.removeAll()
        cancellables.removeAll()
    }

    private func configurePanel() {
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isMovable = false
        panel.isMovableByWindowBackground = false
        panel.acceptsMouseMovedEvents = true
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.ignoresMouseEvents = true
    }

    private func installRootView() {
        let rootView = NotchShellView(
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
            onOpenTeleprompterPopOut: onOpenTeleprompterPopOut,
            isTeleprompterPopOutOpen: isTeleprompterPopOutOpen,
            onOpenPreferences: onOpenPreferences
        )

        let hostingView = NSHostingView(rootView: rootView)
        hostingView.sizingOptions = []
        hostingView.frame = NSRect(origin: .zero, size: panel.frame.size)
        hostingView.autoresizingMask = [.width, .height]
        panel.contentView = hostingView
    }

    private func bindState() {
        state.$isExpanded
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.updateMouseInteractivity()
            }
            .store(in: &cancellables)

        state.$isDragHovering
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.updateMouseInteractivity()
            }
            .store(in: &cancellables)

        state.$isPeeking
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.updateMouseInteractivity()
            }
            .store(in: &cancellables)

        state.$isHiddenForFullscreen
            .receive(on: DispatchQueue.main)
            .sink { [weak self] hidden in
                guard let self else { return }
                if hidden {
                    self.state.collapse()
                    self.panel.orderOut(nil)
                } else {
                    self.panel.orderFrontRegardless()
                }
            }
            .store(in: &cancellables)

        settings.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.updateMetricsAndFrame()
                    self.updateFullscreenVisibility()
                    if self.settings.openTrigger == .hoverToExpand && self.state.isPeeking {
                        self.state.cancelScheduledPeek()
                        self.state.isPeeking = false
                    }
                }
            }
            .store(in: &cancellables)
    }

    private func updateMouseInteractivity() {
        let shouldAcceptMouse = state.isExpanded || state.isDragHovering || state.isPeeking
        if panel.ignoresMouseEvents == shouldAcceptMouse {
            panel.ignoresMouseEvents = !shouldAcceptMouse
        }
    }

    private static func effectiveExpandedSize(
        for metrics: NotchMetrics,
        baseSize: CGSize,
        enabledModules: [NotchModule] = [],
        preferredLeftCount: Int = 5
    ) -> CGSize {
        let extraTop: CGFloat = metrics.hasPhysicalNotch ? metrics.topSafeHeight : 0
        if metrics.hasPhysicalNotch && !enabledModules.isEmpty {
            let layout = NotchLayout.computeWingLayout(
                enabledModules: enabledModules,
                preferredLeftCount: preferredLeftCount,
                physicalNotchWidth: metrics.collapsedSize.width,
                minimumExpandedWidth: baseSize.width,
                screenWidth: metrics.screenFrame.width
            )
            let earExtraWidth: CGFloat = 24
            let width = max(baseSize.width, layout.totalBarWidth) + earExtraWidth
            return CGSize(width: width, height: baseSize.height + extraTop)
        }
        let earExtraWidth: CGFloat = metrics.hasPhysicalNotch ? 24 : 0
        return CGSize(width: baseSize.width + earExtraWidth, height: baseSize.height + extraTop)
    }

    private func effectiveExpandedSize(for metrics: NotchMetrics) -> CGSize {
        Self.effectiveExpandedSize(
            for: metrics,
            baseSize: settings.notchSize.expandedSize,
            enabledModules: settings.enabledModules,
            preferredLeftCount: settings.leftMenuCount
        )
    }

    private func updateMetricsAndFrame() {
        let screen = NSScreen.main ?? NSScreen.screens.first
        let metrics = NotchGeometry.metrics(for: screen)
        if state.metrics != metrics {
            state.metrics = metrics
        }
        let targetFrame = NotchGeometry.panelFrame(
            for: metrics,
            expandedSize: effectiveExpandedSize(for: metrics)
        )
        if panel.frame != targetFrame {
            panel.setFrame(targetFrame, display: false)
        }
    }

    private func updateFullscreenVisibility() {
        guard settings.autoHideFullscreen else {
            state.isHiddenForFullscreen = false
            return
        }

        guard let screen = NSScreen.main ?? NSScreen.screens.first else {
            state.isHiddenForFullscreen = false
            return
        }

        let menuBarVisible = screen.visibleFrame.maxY < screen.frame.maxY - 1
        let isLikelyFullscreen = !menuBarVisible && state.metrics.hasPhysicalNotch == false
        state.isHiddenForFullscreen = isLikelyFullscreen
    }

    private func installEventMonitors() {
        if let globalMove = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved], handler: { [weak self] _ in
            MainActor.assumeIsolated {
                self?.handlePointerMoved()
            }
        }) {
            globalMonitors.append(globalMove)
        }

        if let globalDrag = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDragged], handler: { [weak self] _ in
            MainActor.assumeIsolated {
                self?.handlePointerDragged()
            }
        }) {
            globalMonitors.append(globalDrag)
        }

        if let globalMouseUp = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseUp], handler: { [weak self] _ in
            MainActor.assumeIsolated {
                self?.handleDragEnded()
            }
        }) {
            globalMonitors.append(globalMouseUp)
        }

        if let globalClick = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { [weak self] _ in
            MainActor.assumeIsolated {
                self?.handleMouseDownOutsideCheck()
            }
        }) {
            globalMonitors.append(globalClick)
        }

        if let localMove = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved], handler: { [weak self] event in
            MainActor.assumeIsolated {
                self?.handlePointerMoved()
            }
            return event
        }) {
            localMonitors.append(localMove)
        }

        if let localDrag = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDragged], handler: { [weak self] event in
            MainActor.assumeIsolated {
                self?.handlePointerDragged()
            }
            return event
        }) {
            localMonitors.append(localDrag)
        }

        if let localClick = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { [weak self] event in
            MainActor.assumeIsolated {
                self?.handleMouseDownOutsideCheck()
            }
            return event
        }) {
            localMonitors.append(localClick)
        }

        if let localScroll = NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel], handler: { [weak self] event in
            MainActor.assumeIsolated {
                self?.handleScrollWheel(event)
            }
            return event
        }) {
            localMonitors.append(localScroll)
        }

        if let localKeyDown = NSEvent.addLocalMonitorForEvents(matching: [.keyDown], handler: { [weak self] event in
            guard let self else { return event }
            return self.handleKeyDown(event) ? nil : event
        }) {
            localMonitors.append(localKeyDown)
        }
    }

    private func installScreenObservers() {
        let screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.updateMetricsAndFrame()
                self?.updateFullscreenVisibility()
            }
        }
        observers.append(screenObserver)

        let spaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.updateFullscreenVisibility()
                self?.updateMetricsAndFrame()
            }
        }
        observers.append(spaceObserver)

        let modalBeginObserver = NotificationCenter.default.addObserver(
            forName: .notchZoneModalWillBegin,
            object: nil,
            queue: nil
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.state.isPresentingModal = true
                self.panel.level = .normal
            }
        }
        observers.append(modalBeginObserver)

        let modalEndObserver = NotificationCenter.default.addObserver(
            forName: .notchZoneModalDidEnd,
            object: nil,
            queue: nil
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.state.isPresentingModal = false
                self.panel.level = .statusBar
            }
        }
        observers.append(modalEndObserver)
    }

    private func currentCollapsedTriggerRect() -> NSRect {
        let base = state.metrics
        let showWater = hydrationStore.isReminderDue && settings.enableHydration && settings.hydrationShowNotchGlow
        let showTimers = timersStore.isBreakPromptDue || (timersStore.collapsedDisplayText != nil)
        let showShelf = !shelfStore.items.isEmpty && settings.shelfShowFileCountBadge
        let showPrayer = prayerTimesStore.collapsedIndicatorText != nil

        let statusWing: CGFloat
        if showWater {
            statusWing = 82
        } else if showTimers {
            if timersStore.isStopwatchRunning {
                statusWing = 106
            } else if timersStore.isRunning && !timersStore.isBreakMode {
                statusWing = 102
            } else {
                statusWing = 84
            }
        } else if showPrayer {
            statusWing = 96
        } else {
            statusWing = 0
        }

        var width = base.collapsedSize.width
        if statusWing > 0 || showShelf {
            if base.hasPhysicalNotch {
                let shelfExtra: CGFloat = (showShelf && statusWing > 0) ? 24 : (showShelf ? 64 : 0)
                let wingWidth = max(statusWing + shelfExtra, showShelf ? 64 : 0)
                width = base.collapsedSize.width + wingWidth * 2
            } else {
                var extra: CGFloat = 0
                if showShelf { extra += 28 }
                if statusWing > 0 { extra += statusWing * 1.45 }
                width = max(width, 96 + extra)
            }
        }

        let topOffset: CGFloat = base.hasPhysicalNotch ? 0 : NotchMetrics.fallbackTopMargin
        let triggerWidth = width + 12
        let triggerHeight = base.collapsedSize.height + 6
        let x = base.screenFrame.midX - triggerWidth / 2
        let y = base.screenFrame.maxY - topOffset - triggerHeight
        return NSRect(x: x, y: y, width: triggerWidth, height: triggerHeight)
    }

    private func currentPeekingScreenRect() -> NSRect {
        let base = state.metrics
        let expandedW = effectiveExpandedSize(for: base).width
        let peekHeight: CGFloat = base.hasPhysicalNotch
            ? max(base.topSafeHeight, base.collapsedSize.height)
            : 44
        let topOffset: CGFloat = base.hasPhysicalNotch ? 0 : NotchMetrics.fallbackTopMargin
        let x = base.screenFrame.midX - expandedW / 2
        let y = base.screenFrame.maxY - topOffset - peekHeight
        return NSRect(x: x, y: y, width: expandedW, height: peekHeight)
    }

    private func handlePointerMoved() {
        guard !state.isHiddenForFullscreen, NSApp.modalWindow == nil else { return }
        let mouseLocation = NSEvent.mouseLocation

        if state.isExpanded {
            let expandedRect = NotchGeometry.expandedScreenRect(
                for: state.metrics,
                expandedSize: effectiveExpandedSize(for: state.metrics)
            ).insetBy(dx: -16, dy: -16)

            if expandedRect.contains(mouseLocation) {
                state.cancelScheduledCollapse()
            } else if settings.closeTrigger.closesOnCursorExit {
                state.scheduleHoverCollapse(delay: 0.3)
            }
        } else if state.isPeeking {
            guard settings.openTrigger == .clickToExpand else {
                state.cancelScheduledPeek()
                state.isPeeking = false
                return
            }
            let peekRect = currentPeekingScreenRect().insetBy(dx: -12, dy: -10)
            if peekRect.contains(mouseLocation) {
                state.cancelScheduledPeekHide()
            } else {
                state.schedulePeekHide(delay: 0.14)
            }
        } else {
            // Fast path: skip trigger rect calculation when cursor is far below the top bar.
            if mouseLocation.y < state.metrics.screenFrame.maxY - 80 {
                state.cancelScheduledPeekShow()
                state.cancelScheduledHoverExpand()
                return
            }
            let triggerRect = currentCollapsedTriggerRect()
            if triggerRect.contains(mouseLocation) {
                switch settings.openTrigger {
                case .hoverToExpand:
                    state.scheduleHoverExpand(delay: settings.hoverDelay) { [weak self] in
                        self?.activeGlowModule()
                    }
                case .clickToExpand:
                    state.schedulePeek(delay: settings.hoverDelay)
                }
            } else {
                state.cancelScheduledPeekShow()
                state.cancelScheduledHoverExpand()
            }
        }
    }

    private func handlePointerDragged() {
        guard !state.isHiddenForFullscreen, !state.isExpanded else { return }
        let mouseLocation = NSEvent.mouseLocation
        let dragRect = NotchGeometry.dragTriggerScreenRect(for: state.metrics)

        if dragRect.contains(mouseLocation) {
            state.cancelScheduledPeek()
            state.isPeeking = false
            state.isDragHovering = true
            panel.ignoresMouseEvents = false
            state.activeModule = .shelf
            state.expand(module: .shelf)
        }
    }

    private func handleDragEnded() {
        if state.isDragHovering {
            state.isDragHovering = false
            updateMouseInteractivity()
        }
    }

    private func activeGlowModule() -> NotchModule? {
        if hydrationStore.isDue() && settings.enableHydration && settings.hydrationShowNotchGlow {
            return .hydration
        }
        if prayerTimesStore.isReminderGlowActive && settings.enablePrayerTimes && settings.prayerShowNotchGlow {
            return .prayerTimes
        }
        if settings.enableTimers && settings.timersShowNotchGlow && (timersStore.isBreakPromptDue || timersStore.isCountdownComplete) {
            return .timers
        }
        if settings.enableBattery && settings.batteryShowNotchGlow && batteryManager.activeAlert != nil {
            return .battery
        }
        if settings.enableCaffeine && settings.caffeineShowNotchGlow && caffeineManager.isComplete {
            return .caffeine
        }
        return nil
    }

    private func handleMouseDownOutsideCheck() {
        guard !state.isPresentingModal, NSApp.modalWindow == nil else { return }

        let mouseLocation = NSEvent.mouseLocation

        if !state.isExpanded {
            if state.isPeeking {
                let peekRect = currentPeekingScreenRect().insetBy(dx: -8, dy: -6)
                if peekRect.contains(mouseLocation) {
                    if panel.canBecomeKey && !panel.isKeyWindow {
                        panel.makeKey()
                    }
                    // Clicks inside the peeking bar are handled by SwiftUI:
                    // icon buttons open their module, Settings opens Preferences,
                    // and any empty area (wings or center notch) expands the full notch.
                    return
                }
                // Clicked outside the peeking bar -> dismiss immediately
                state.cancelScheduledPeek()
                state.isPeeking = false
                return
            }

            let triggerRect = currentCollapsedTriggerRect().insetBy(dx: -10, dy: -6)
            if triggerRect.contains(mouseLocation) {
                state.cancelScheduledPeek()
                state.isPeeking = false
                state.expand(module: activeGlowModule())
                panel.ignoresMouseEvents = false
                if panel.canBecomeKey && !panel.isKeyWindow {
                    panel.makeKey()
                }
            }
            return
        }

        let expandedRect = NotchGeometry.expandedScreenRect(
            for: state.metrics,
            expandedSize: effectiveExpandedSize(for: state.metrics)
        ).insetBy(dx: -8, dy: -6)

        if expandedRect.contains(mouseLocation) {
            if panel.canBecomeKey && !panel.isKeyWindow {
                panel.makeKey()
            }
            return
        }

        if settings.closeTrigger.closesOnClickOutside {
            state.collapse()
        }
    }

    private func handleScrollWheel(_ event: NSEvent) {
        guard settings.swipeGestures,
              state.isExpanded,
              !state.isPresentingModal else { return }

        let mouseLocation = NSEvent.mouseLocation
        let expandedRect = NotchGeometry.expandedScreenRect(
            for: state.metrics,
            expandedSize: effectiveExpandedSize(for: state.metrics)
        ).insetBy(dx: -8, dy: -6)

        guard expandedRect.contains(mouseLocation) else { return }
        if event.scrollingDeltaY > 18 && abs(event.scrollingDeltaX) < 12 {
            state.collapse()
        }
    }

    private func handleKeyDown(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)

        // Block Cmd+Q so Hello Notch can only be quit via the explicit Quit button.
        if flags == .command, event.charactersIgnoringModifiers?.lowercased() == "q" {
            return true
        }

        guard state.isExpanded,
              !state.isPresentingModal else {
            return false
        }

        if event.keyCode == 53 { // Escape
            if state.activeModule == .shelf && shelfStore.dismissQuickLookIfVisible() {
                return true
            }
            state.collapse()
            return true
        }

        if state.activeModule == .teleprompter {
            // Do not hijack keys while user is typing inside the script TextEditor
            if teleprompterStore.isEditing || panel.firstResponder is NSTextView {
                return false
            }
            switch event.keyCode {
            case 49: // Spacebar
                teleprompterStore.togglePlayPause()
                return true
            case 126: // Up arrow
                teleprompterStore.nudgeScroll(lines: -1)
                return true
            case 125: // Down arrow
                teleprompterStore.nudgeScroll(lines: 1)
                return true
            default:
                return false
            }
        }

        guard state.activeModule == .shelf else { return false }

        let mouseLocation = NSEvent.mouseLocation
        let expandedRect = NotchGeometry.expandedScreenRect(
            for: state.metrics,
            expandedSize: effectiveExpandedSize(for: state.metrics)
        ).insetBy(dx: -8, dy: -6)
        guard panel.isKeyWindow || expandedRect.contains(mouseLocation) else {
            return false
        }

        if flags == .command, event.charactersIgnoringModifiers?.lowercased() == "a" {
            shelfStore.selectAll()
            return true
        }

        if event.keyCode == 49 { // Spacebar -> Quick Look
            if !shelfStore.selectedIDs.isEmpty || ShelfQuickLookController.shared.isVisible {
                shelfStore.toggleQuickLook()
                return true
            }
        }

        if event.keyCode == 51 || event.keyCode == 117 {
            if !shelfStore.selectedIDs.isEmpty {
                shelfStore.removeSelected()
                return true
            }
        }

        return false
    }
}
