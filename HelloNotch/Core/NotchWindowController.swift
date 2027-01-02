import AppKit
import Combine
import Foundation
import SwiftUI

final class NotchPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }
}

private final class NotchSensorPanel: NSPanel {
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }
}

private final class NotchHoverSensorView: NSView {
    var onMouseEntered: (() -> Void)?
    var onMouseExited: (() -> Void)?
    private var trackingArea: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea {
            removeTrackingArea(trackingArea)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        onMouseEntered?()
    }

    override func mouseExited(with event: NSEvent) {
        onMouseExited?()
    }
}

final class NotchWindowController {
    let panel: NotchPanel
    private let sensorPanel: NSPanel
    private let sensorView = NotchHoverSensorView()
    private let state: NotchState
    private let settings: AppSettings
    private let shelfStore: ShelfStore
    private let localReceiveStore: LocalReceiveStore
    private let clipboardStore: ClipboardStore
    private let timersStore: TimersStore
    private let mirrorCameraProvider: () -> MirrorCameraManager
    private let mirrorCameraIfLoaded: () -> MirrorCameraManager?
    private let hydrationStore: HydrationStore
    private let teleprompterStore: TeleprompterStore
    private let prayerTimesStore: PrayerTimesStore
    private let batteryManager: BatteryManager
    private let caffeineManager: CaffeineManager
    private let musicStore: MusicStore
    private let updaterController: UpdaterController
    private let onOpenMirrorPopOut: () -> Void
    private let onCloseMirrorPopOut: () -> Void
    private let onOpenTeleprompterPopOut: () -> Void
    private let isTeleprompterPopOutOpen: () -> Bool
    private let onOpenFullscreenLyrics: () -> Void
    private let onOpenPreferences: () -> Void

    private let fixedDisplayID: CGDirectDisplayID?
    private var followCursorDisplayID: CGDirectDisplayID?
    private var followCursorSensors: [CGDirectDisplayID: (panel: NSPanel, view: NotchHoverSensorView)] = [:]
    private var globalMonitors: [Any] = []
    private var dragMonitors: [Any] = []
    private var activeGlobalMoveMonitor: Any?
    private var localMonitors: [Any] = []
    private var activeOnlyLocalMonitors: [Any] = []
    private var baselineDragPasteboardCount: Int = NSPasteboard(name: .drag).changeCount
    private var checkedDragPasteboardCount: Int = -1
    private var cachedDragHasFilePayload: Bool = false
    private var observers: [NSObjectProtocol] = []
    private var distributedObservers: [NSObjectProtocol] = []
    private var isScreenLocked = false
    private var isTrackingMenu = false
    private var isUsingCompactPanelFrame = false
    private var compactFrameWorkItem: DispatchWorkItem?
    private var cancellables: Set<AnyCancellable> = []

    init(
        state: NotchState,
        settings: AppSettings,
        shelfStore: ShelfStore,
        localReceiveStore: LocalReceiveStore,
        clipboardStore: ClipboardStore,
        timersStore: TimersStore,
        mirrorCameraProvider: @escaping () -> MirrorCameraManager,
        mirrorCameraIfLoaded: @escaping () -> MirrorCameraManager?,
        hydrationStore: HydrationStore,
        teleprompterStore: TeleprompterStore,
        prayerTimesStore: PrayerTimesStore,
        batteryManager: BatteryManager,
        caffeineManager: CaffeineManager,
        musicStore: MusicStore,
        updaterController: UpdaterController,
        onOpenMirrorPopOut: @escaping () -> Void,
        onCloseMirrorPopOut: @escaping () -> Void,
        onOpenTeleprompterPopOut: @escaping () -> Void,
        isTeleprompterPopOutOpen: @escaping () -> Bool,
        onOpenFullscreenLyrics: @escaping () -> Void,
        onOpenPreferences: @escaping () -> Void,
        fixedDisplayID: CGDirectDisplayID? = nil
    ) {
        self.fixedDisplayID = fixedDisplayID
        self.state = state
        self.settings = settings
        self.shelfStore = shelfStore
        self.localReceiveStore = localReceiveStore
        self.clipboardStore = clipboardStore
        self.timersStore = timersStore
        self.mirrorCameraProvider = mirrorCameraProvider
        self.mirrorCameraIfLoaded = mirrorCameraIfLoaded
        self.hydrationStore = hydrationStore
        self.teleprompterStore = teleprompterStore
        self.prayerTimesStore = prayerTimesStore
        self.batteryManager = batteryManager
        self.caffeineManager = caffeineManager
        self.musicStore = musicStore
        self.updaterController = updaterController
        self.onOpenMirrorPopOut = onOpenMirrorPopOut
        self.onCloseMirrorPopOut = onCloseMirrorPopOut
        self.onOpenTeleprompterPopOut = onOpenTeleprompterPopOut
        self.isTeleprompterPopOutOpen = isTeleprompterPopOutOpen
        self.onOpenFullscreenLyrics = onOpenFullscreenLyrics
        self.onOpenPreferences = onOpenPreferences

        let initialFrame = NotchGeometry.panelFrame(
            for: state.metrics,
            expandedSize: Self.effectiveExpandedSize(for: state.metrics, baseSize: AppSettings.defaultExpandedSize)
        )

        self.panel = NotchPanel(
            contentRect: initialFrame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        self.sensorPanel = NotchSensorPanel(
            contentRect: NSRect(x: 0, y: 0, width: 200, height: 40),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        configurePanel()
        configureSensorPanel()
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
        sensorPanel.orderFrontRegardless()
    }

    func currentExpandedScreenRect() -> NSRect {
        NotchGeometry.expandedScreenRect(
            for: state.metrics,
            expandedSize: effectiveExpandedSize(for: state.metrics)
        )
    }

    func expandAndFocus(module: NotchModule? = nil, holdDuration: TimeInterval? = nil) {
        clipboardStore.checkNowIfNeeded()
        ensureFullPanelFrame()
        updateMetricsAndFrame()
        state.isHiddenForFullscreen = false
        panel.orderFrontRegardless()
        sensorPanel.orderFrontRegardless()
        state.expand(module: module)
        if let holdDuration {
            state.beginMenuBarHold(duration: holdDuration)
        }
        panel.ignoresMouseEvents = false
        if panel.canBecomeKey && !panel.isKeyWindow {
            panel.makeKey()
        }
    }

    func tearDown() {
        compactFrameWorkItem?.cancel()
        compactFrameWorkItem = nil

        if let moveMonitor = activeGlobalMoveMonitor {
            NSEvent.removeMonitor(moveMonitor)
            activeGlobalMoveMonitor = nil
        }

        for monitor in globalMonitors {
            NSEvent.removeMonitor(monitor)
        }
        globalMonitors.removeAll()

        for monitor in dragMonitors {
            NSEvent.removeMonitor(monitor)
        }
        dragMonitors.removeAll()

        for monitor in localMonitors {
            NSEvent.removeMonitor(monitor)
        }
        localMonitors.removeAll()

        for monitor in activeOnlyLocalMonitors {
            NSEvent.removeMonitor(monitor)
        }
        activeOnlyLocalMonitors.removeAll()

        sensorPanel.orderOut(nil)

        for observer in observers {
            NotificationCenter.default.removeObserver(observer)
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
        observers.removeAll()

        for observer in distributedObservers {
            DistributedNotificationCenter.default().removeObserver(observer)
        }
        distributedObservers.removeAll()
        removeFollowCursorSensors()
        cancellables.removeAll()
    }

    private func configurePanel() {
        // Mark as a floating panel BEFORE setting .statusBar level so AppKit/WindowServer
        // treats NotchPanel's NSGlassEffectView as an always-active overlay even while
        // Preferences is open and key (preventing inactive-window dimming/frosting).
        panel.isFloatingPanel = true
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
        syncPanelAppearance()
    }

    private func syncPanelAppearance() {
        let targetName: NSAppearance.Name = settings.isDarkSurface ? .darkAqua : .aqua
        if panel.appearance?.name != targetName {
            panel.appearance = NSAppearance(named: targetName)
        }
    }

    private func configureSensorPanel() {
        sensorPanel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        sensorPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]
        sensorPanel.isOpaque = false
        sensorPanel.backgroundColor = .clear
        sensorPanel.hasShadow = false
        sensorPanel.hidesOnDeactivate = false
        sensorPanel.isMovable = false
        sensorPanel.ignoresMouseEvents = true
        sensorPanel.contentView = sensorView

        sensorView.onMouseEntered = { [weak self] in
            self?.handleSensorMouseEntered()
        }
        sensorView.onMouseExited = { [weak self] in
            self?.handleSensorMouseExited()
        }
    }

    private func handleSensorMouseEntered() {
        guard !isScreenLocked,
              !state.isHiddenForFullscreen,
              !state.isPlayingHelloIntro,
              !state.isExpanded,
              !state.isPeeking,
              NSApp.modalWindow == nil else { return }

        ensureFullPanelFrame()
        clipboardStore.checkNowIfNeeded()
        let mouseLocation = NSEvent.mouseLocation
        if isCursorInCollapsedLowerStrip(mouseLocation) {
            state.schedulePeek(delay: settings.hoverDelay)
            return
        }
        switch settings.openTrigger {
        case .hoverToExpand:
            state.scheduleHoverExpand(delay: settings.hoverDelay) { [weak self] in
                guard let self else { return nil }
                if self.shouldOpenUpdateViewFromCollapsedClick() {
                    self.state.isShowingUpdateView = true
                    return nil
                }
                self.state.isShowingUpdateView = false
                return self.activeGlowModule()
            }
        case .clickToExpand:
            state.schedulePeek(delay: settings.hoverDelay)
        }
    }

    private func handleSensorMouseExited() {
        guard !state.isExpanded, !state.isPeeking else { return }
        state.cancelScheduledPeekShow()
        state.cancelScheduledHoverExpand()
    }

    private func updateSensorFrame() {
        let target = currentCollapsedTriggerRect()
        if sensorPanel.frame != target {
            sensorPanel.setFrame(target, display: false)
        }
    }

    private func installRootView() {
        let rootView = NotchShellView(
            state: state,
            settings: settings,
            shelfStore: shelfStore,
            localReceiveStore: localReceiveStore,
            clipboardStore: clipboardStore,
            timersStore: timersStore,
            mirrorCameraProvider: mirrorCameraProvider,
            mirrorCameraIfLoaded: mirrorCameraIfLoaded,
            hydrationStore: hydrationStore,
            teleprompterStore: teleprompterStore,
            prayerTimesStore: prayerTimesStore,
            batteryManager: batteryManager,
            caffeineManager: caffeineManager,
            musicStore: musicStore,
            updaterController: updaterController,
            onOpenMirrorPopOut: onOpenMirrorPopOut,
            onCloseMirrorPopOut: onCloseMirrorPopOut,
            onOpenTeleprompterPopOut: onOpenTeleprompterPopOut,
            isTeleprompterPopOutOpen: isTeleprompterPopOutOpen,
            onOpenFullscreenLyrics: onOpenFullscreenLyrics,
            onOpenPreferences: onOpenPreferences
        )

        let hostingView = NSHostingView(rootView: rootView)
        hostingView.sizingOptions = []
        hostingView.safeAreaRegions = []
        hostingView.wantsLayer = true
        hostingView.layerContentsPlacement = .top
        hostingView.frame = NSRect(origin: .zero, size: panel.frame.size)
        hostingView.autoresizingMask = [.width, .height]
        panel.contentView = hostingView
    }

    private func bindState() {
        state.$isExpanded
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.updateMouseInteractivity()
                self?.syncPanelBackingStoreSize()
            }
            .store(in: &cancellables)

        state.$isDragHovering
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.updateMouseInteractivity()
                self?.syncPanelBackingStoreSize()
            }
            .store(in: &cancellables)

        state.$isPeeking
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.updateMouseInteractivity()
                self?.syncPanelBackingStoreSize()
            }
            .store(in: &cancellables)

        state.$isPassiveMenuPreview
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.updateMouseInteractivity()
                self?.syncPanelBackingStoreSize()
            }
            .store(in: &cancellables)

        state.$isPlayingHelloIntro
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.syncPanelBackingStoreSize()
            }
            .store(in: &cancellables)

        state.$isPreviewingGlow
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.syncPanelBackingStoreSize()
            }
            .store(in: &cancellables)

        state.$isPreviewingAppearance
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.syncPanelBackingStoreSize()
            }
            .store(in: &cancellables)

        state.onWillRequireFullPanel = { [weak self] in
            MainActor.assumeIsolated {
                self?.ensureFullPanelFrame()
            }
        }

        state.onCollapsedHitSizeChanged = { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.updateSensorFrame()
                if self.isUsingCompactPanelFrame {
                    let target = self.computeCompactPanelFrame()
                    let isGrowing = target.width > self.panel.frame.width + 0.5
                        || target.height > self.panel.frame.height + 0.5
                    if isGrowing {
                        self.compactFrameWorkItem?.cancel()
                        self.compactFrameWorkItem = nil
                        self.applyCompactPanelFrameIfStillIdle()
                    } else {
                        self.compactFrameWorkItem?.cancel()
                        let item = DispatchWorkItem { [weak self] in
                            MainActor.assumeIsolated {
                                self?.applyCompactPanelFrameIfStillIdle()
                            }
                        }
                        self.compactFrameWorkItem = item
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.38, execute: item)
                    }
                }
            }
        }

        state.$isHiddenForFullscreen
            .receive(on: DispatchQueue.main)
            .sink { [weak self] hidden in
                guard let self else { return }
                if hidden {
                    self.state.collapse()
                    self.panel.orderOut(nil)
                    self.sensorPanel.orderOut(nil)
                } else {
                    self.panel.orderFrontRegardless()
                    self.sensorPanel.orderFrontRegardless()
                }
            }
            .store(in: &cancellables)

        settings.objectWillChange
            .debounce(for: .milliseconds(80), scheduler: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else { return }
                self.syncPanelAppearance()
                self.updateMetricsAndFrame()
                self.updateFullscreenVisibility()
                self.syncDragEventMonitors()
                if self.settings.openTrigger == .hoverToExpand
                    && self.state.isPeeking
                    && !self.state.isIntroPeeking
                    && !self.state.isPassiveMenuPreview
                    && !self.isCursorInCollapsedLowerStrip(NSEvent.mouseLocation) {
                    self.state.cancelScheduledPeek()
                    self.state.isPeeking = false
                }
            }
            .store(in: &cancellables)
    }

    private func updateMouseInteractivity() {
        let isInsidePeekBar = currentPeekingScreenRect().insetBy(dx: -4, dy: -2).contains(NSEvent.mouseLocation)
        let shouldAcceptMouse = state.isExpanded
            || state.isDragHovering
            || (state.isPeeking && !state.isPassiveMenuPreview && isInsidePeekBar)
        if panel.ignoresMouseEvents == shouldAcceptMouse {
            panel.ignoresMouseEvents = !shouldAcceptMouse
        }
        syncLocalEventMonitors(active: state.isExpanded || state.isPeeking || state.isDragHovering)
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
            let earExtraWidth: CGFloat = 32
            let width = max(baseSize.width, layout.totalBarWidth) + earExtraWidth
            return CGSize(width: width, height: baseSize.height + extraTop)
        }
        let earExtraWidth: CGFloat = metrics.hasPhysicalNotch ? 32 : 0
        return CGSize(width: baseSize.width + earExtraWidth, height: baseSize.height + extraTop)
    }

    private func effectiveExpandedSize(for metrics: NotchMetrics) -> CGSize {
        Self.effectiveExpandedSize(
            for: metrics,
            baseSize: AppSettings.defaultExpandedSize,
            enabledModules: settings.visibleBarModules,
            preferredLeftCount: settings.visibleLeftCount
        )
    }

    private func targetScreen() -> NSScreen? {
        if let fixedDisplayID {
            return NSScreen.screen(for: fixedDisplayID) ?? NSScreen.screens.first
        }
        switch settings.displaySupportMode {
        case .allDisplays, .primaryDisplayOnly:
            return NSScreen.screens.first
        case .followCursor:
            if let followCursorDisplayID,
               let tracked = NSScreen.screen(for: followCursorDisplayID) {
                return tracked
            }
            return NSScreen.screenContainingCursor()
        }
    }

    private func syncFollowCursorSensors() {
        guard fixedDisplayID == nil,
              settings.displaySupportMode == .followCursor,
              !isScreenLocked else {
            removeFollowCursorSensors()
            return
        }

        let activeDisplayID = targetScreen()?.displayID
        let secondaryScreens = NSScreen.screens.filter { screen in
            guard let id = screen.displayID else { return false }
            return id != activeDisplayID
        }
        let validIDs = Set(secondaryScreens.compactMap(\.displayID))

        for (id, entry) in followCursorSensors where !validIDs.contains(id) {
            entry.panel.orderOut(nil)
            followCursorSensors.removeValue(forKey: id)
        }

        for screen in secondaryScreens {
            guard let displayID = screen.displayID else { continue }
            let metrics = NotchGeometry.metrics(for: screen)
            let topOffset: CGFloat = metrics.hasPhysicalNotch ? 0 : NotchMetrics.fallbackTopMargin
            let hitWidth = max(metrics.collapsedSize.width, 220)
            let hitHeight = max(metrics.collapsedSize.height + 6, 36)
            let frame = NSRect(
                x: metrics.screenFrame.midX - hitWidth / 2,
                y: metrics.screenFrame.maxY - topOffset - hitHeight,
                width: hitWidth,
                height: hitHeight + topOffset + 8
            )

            if let existing = followCursorSensors[displayID] {
                if existing.panel.frame != frame {
                    existing.panel.setFrame(frame, display: false)
                }
            } else {
                let sensorView = NotchHoverSensorView()
                let sPanel = NSPanel(
                    contentRect: frame,
                    styleMask: [.borderless, .nonactivatingPanel],
                    backing: .buffered,
                    defer: false
                )
                sPanel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
                sPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]
                sPanel.isOpaque = false
                sPanel.backgroundColor = .clear
                sPanel.hasShadow = false
                sPanel.hidesOnDeactivate = false
                sPanel.isMovable = false
                sPanel.ignoresMouseEvents = true
                sPanel.contentView = sensorView

                sensorView.onMouseEntered = { [weak self] in
                    self?.moveToScreen(displayID, triggerHover: true)
                }

                sPanel.orderFrontRegardless()
                followCursorSensors[displayID] = (panel: sPanel, view: sensorView)
            }
        }
    }

    private func removeFollowCursorSensors() {
        for (_, entry) in followCursorSensors {
            entry.panel.orderOut(nil)
        }
        followCursorSensors.removeAll()
    }

    private func moveToScreen(_ displayID: CGDirectDisplayID, triggerHover: Bool) {
        guard fixedDisplayID == nil,
              settings.displaySupportMode == .followCursor,
              !isScreenLocked,
              NSScreen.screen(for: displayID) != nil else { return }

        if state.isExpanded {
            state.collapse()
        }
        followCursorDisplayID = displayID
        updateMetricsAndFrame()
        syncFollowCursorSensors()
        if triggerHover {
            handleSensorMouseEntered()
        }
    }

    private func updateMetricsAndFrame() {
        let screen = targetScreen()
        let metrics = NotchGeometry.metrics(for: screen)
        if state.metrics != metrics {
            state.metrics = metrics
        }
        updateSensorFrame()
        syncFollowCursorSensors()
        if isUsingCompactPanelFrame && !panelNeedsFullFrame {
            applyCompactPanelFrameIfStillIdle()
        } else {
            let targetFrame = NotchGeometry.panelFrame(
                for: metrics,
                expandedSize: effectiveExpandedSize(for: metrics)
            )
            if panel.frame != targetFrame {
                panel.setFrame(targetFrame, display: false)
            }
        }
    }

    private var panelNeedsFullFrame: Bool {
        state.isExpanded
            || state.isPeeking
            || state.isDragHovering
            || state.isPlayingHelloIntro
            || state.isPreviewingGlow
            || state.isPreviewingAppearance
            || state.isPassiveMenuPreview
    }

    private func ensureFullPanelFrame() {
        compactFrameWorkItem?.cancel()
        compactFrameWorkItem = nil
        guard isUsingCompactPanelFrame else { return }
        isUsingCompactPanelFrame = false
        let fullFrame = NotchGeometry.panelFrame(
            for: state.metrics,
            expandedSize: effectiveExpandedSize(for: state.metrics)
        )
        if panel.frame != fullFrame {
            panel.setFrame(fullFrame, display: true)
        }
    }

    private func syncPanelBackingStoreSize() {
        if panelNeedsFullFrame {
            ensureFullPanelFrame()
        } else {
            compactFrameWorkItem?.cancel()
            let item = DispatchWorkItem { [weak self] in
                MainActor.assumeIsolated {
                    self?.applyCompactPanelFrameIfStillIdle()
                }
            }
            compactFrameWorkItem = item
            let settleDelay = max(0.65, settings.notchAnimationDuration + 0.35)
            DispatchQueue.main.asyncAfter(deadline: .now() + settleDelay, execute: item)
        }
    }

    private var currentTopOffset: CGFloat {
        if !state.metrics.hasPhysicalNotch {
            return NotchMetrics.fallbackTopMargin
        }
        return settings.notchShapeTheme == .obsidianCapsule ? NotchMetrics.fallbackTopMargin : 0
    }

    private func computeCompactPanelFrame() -> NSRect {
        let base = state.metrics
        let hitSize = (state.collapsedHitSize.width > 0 && state.collapsedHitSize.height > 0)
            ? state.collapsedHitSize
            : base.collapsedSize
        let compactWidth = ceil(max(hitSize.width, base.collapsedSize.width) + NotchMetrics.shadowPadding * 2 + 32)
        let topOffset = currentTopOffset
        let compactHeight = ceil(max(hitSize.height, base.collapsedSize.height) + topOffset + NotchMetrics.shadowPadding + 16)
        let x = round(base.screenFrame.midX - compactWidth / 2)
        let y = base.screenFrame.maxY - compactHeight
        return NSRect(x: x, y: y, width: compactWidth, height: compactHeight)
    }

    private func applyCompactPanelFrameIfStillIdle() {
        guard !panelNeedsFullFrame, !isScreenLocked else { return }
        let compactFrame = computeCompactPanelFrame()
        isUsingCompactPanelFrame = true
        if panel.frame != compactFrame {
            panel.setFrame(compactFrame, display: true)
        }
    }

    private func updateFullscreenVisibility() {
        guard settings.autoHideFullscreen else {
            state.isHiddenForFullscreen = false
            return
        }

        guard let screen = targetScreen() else {
            state.isHiddenForFullscreen = false
            return
        }

        let menuBarVisible = screen.visibleFrame.maxY < screen.frame.maxY - 1
        let isLikelyFullscreen = !menuBarVisible && state.metrics.hasPhysicalNotch == false
        state.isHiddenForFullscreen = isLikelyFullscreen
    }

    private func installEventMonitors() {
        installGlobalEventMonitors()
        installPersistentLocalMonitors()
    }

    private func installPersistentLocalMonitors() {
        guard localMonitors.isEmpty else { return }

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
                self?.handleMouseDownOutsideCheck(localEvent: event)
            }
            return event
        }) {
            localMonitors.append(localClick)
        }
    }

    private func installGlobalEventMonitors() {
        if globalMonitors.isEmpty {
            // Global mouseMoved is NOT installed while collapsed — hover detection is handled
            // natively with zero CPU wakeups by NotchHoverSensorView's NSTrackingArea.
            if let globalClick = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.handleMouseDownOutsideCheck()
                }
            }) {
                globalMonitors.append(globalClick)
            }
        }
        syncDragEventMonitors()
    }

    private func syncDragEventMonitors() {
        let shouldMonitorDrag = !isScreenLocked && (settings.enableShelf || settings.enableAirDrop)
        if shouldMonitorDrag {
            guard dragMonitors.isEmpty else { return }
            baselineDragPasteboardCount = NSPasteboard(name: .drag).changeCount
            checkedDragPasteboardCount = -1
            cachedDragHasFilePayload = false

            if let globalDrag = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDragged], handler: { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.handlePointerDragged()
                }
            }) {
                dragMonitors.append(globalDrag)
            }

            if let globalMouseUp = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseUp], handler: { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.handleDragEnded()
                }
            }) {
                dragMonitors.append(globalMouseUp)
            }
        } else if !dragMonitors.isEmpty {
            for monitor in dragMonitors {
                NSEvent.removeMonitor(monitor)
            }
            dragMonitors.removeAll()
        }
    }

    private func removeGlobalEventMonitors() {
        if let moveMonitor = activeGlobalMoveMonitor {
            NSEvent.removeMonitor(moveMonitor)
            activeGlobalMoveMonitor = nil
        }
        for monitor in globalMonitors {
            NSEvent.removeMonitor(monitor)
        }
        globalMonitors.removeAll()
        for monitor in dragMonitors {
            NSEvent.removeMonitor(monitor)
        }
        dragMonitors.removeAll()
    }

    private func syncLocalEventMonitors(active: Bool) {
        if active {
            if activeGlobalMoveMonitor == nil {
                activeGlobalMoveMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved], handler: { [weak self] _ in
                    MainActor.assumeIsolated {
                        self?.handlePointerMoved()
                    }
                })
            }
            guard activeOnlyLocalMonitors.isEmpty else { return }
            if let localScroll = NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel], handler: { [weak self] event in
                MainActor.assumeIsolated {
                    self?.handleScrollWheel(event)
                }
                return event
            }) {
                activeOnlyLocalMonitors.append(localScroll)
            }

            if let localKeyDown = NSEvent.addLocalMonitorForEvents(matching: [.keyDown], handler: { [weak self] event in
                guard let self else { return event }
                return self.handleKeyDown(event) ? nil : event
            }) {
                activeOnlyLocalMonitors.append(localKeyDown)
            }
        } else {
            if let moveMonitor = activeGlobalMoveMonitor {
                NSEvent.removeMonitor(moveMonitor)
                activeGlobalMoveMonitor = nil
            }
            if !activeOnlyLocalMonitors.isEmpty {
                for monitor in activeOnlyLocalMonitors {
                    NSEvent.removeMonitor(monitor)
                }
                activeOnlyLocalMonitors.removeAll()
            }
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
                self.updateMetricsAndFrame()
            }
        }
        observers.append(modalEndObserver)

        let menuBeginObserver = NotificationCenter.default.addObserver(
            forName: NSMenu.didBeginTrackingNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.state.isExpanded else { return }
                self.isTrackingMenu = true
                self.state.cancelScheduledCollapse()
                self.state.cancelMenuBarHold()
            }
        }
        observers.append(menuBeginObserver)

        let menuEndObserver = NotificationCenter.default.addObserver(
            forName: NSMenu.didEndTrackingNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.isTrackingMenu else { return }
                self.isTrackingMenu = false
                self.state.cancelScheduledCollapse()
            }
        }
        observers.append(menuEndObserver)

        let lockObserver = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.apple.screenIsLocked"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleScreenLocked()
            }
        }
        distributedObservers.append(lockObserver)

        let unlockObserver = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.apple.screenIsUnlocked"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleScreenUnlocked()
            }
        }
        distributedObservers.append(unlockObserver)

        let resignSessionObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.sessionDidResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleScreenLocked()
            }
        }
        observers.append(resignSessionObserver)

        let becomeSessionObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.sessionDidBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleScreenUnlocked()
            }
        }
        observers.append(becomeSessionObserver)

        let powerOffObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.willPowerOffNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleScreenLocked()
            }
        }
        observers.append(powerOffObserver)

        let willSleepObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.willSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleScreenLocked()
            }
        }
        observers.append(willSleepObserver)

        let didWakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleScreenUnlocked()
            }
        }
        observers.append(didWakeObserver)

        let screensSleepObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.screensDidSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.state.cancelScheduledPeek()
                self.state.isPeeking = false
                self.state.isIntroPeeking = false
                self.state.isPassiveMenuPreview = false
                if self.state.isExpanded {
                    self.state.collapse()
                }
            }
        }
        observers.append(screensSleepObserver)
    }

    private func handleScreenLocked() {
        guard !isScreenLocked else { return }
        isScreenLocked = true
        compactFrameWorkItem?.cancel()
        compactFrameWorkItem = nil
        state.collapse()
        removeGlobalEventMonitors()
        syncLocalEventMonitors(active: false)
        sensorPanel.orderOut(nil)
        state.cancelScheduledPeek()
        state.isPeeking = false
        state.isIntroPeeking = false
        state.isPassiveMenuPreview = false

        // Slide cleanly upward behind the top bezel and hide so the notch never drops onto the Lock Screen.
        var hiddenFrame = panel.frame
        hiddenFrame.origin.y += hiddenFrame.height
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.16
            panel.animator().setFrame(hiddenFrame, display: false)
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, self.isScreenLocked else { return }
                self.panel.orderOut(nil)
            }
        })
    }

    private func handleScreenUnlocked() {
        guard isScreenLocked else { return }
        isScreenLocked = false
        installGlobalEventMonitors()
        updateMetricsAndFrame()
        updateFullscreenVisibility()
        panel.alphaValue = 1
        if !state.isHiddenForFullscreen {
            panel.orderFrontRegardless()
            sensorPanel.orderFrontRegardless()
        }
    }

    private func currentCollapsedTriggerRect() -> NSRect {
        let base = state.metrics
        let hitSize = (state.collapsedHitSize.width > 0 && state.collapsedHitSize.height > 0)
            ? state.collapsedHitSize
            : base.collapsedSize
        let topOffset = currentTopOffset
        let x = base.screenFrame.midX - hitSize.width / 2
        let y = base.screenFrame.maxY - topOffset - hitSize.height
        // Extend upward past screenFrame.maxY because NSRect.contains uses half-open (y < maxY)
        // and fast cursor flicks clamp to screenFrame.maxY at the top bezel.
        return NSRect(x: x, y: y, width: hitSize.width, height: hitSize.height + topOffset + 8)
    }

    private func currentPeekingScreenRect() -> NSRect {
        let base = state.metrics
        let expandedW = effectiveExpandedSize(for: base).width
        let peekHeight: CGFloat = base.hasPhysicalNotch
            ? max(26, max(base.topSafeHeight, base.collapsedSize.height) + 3 + settings.notchHeightOffset)
            : max(30, 36 + settings.notchHeightOffset)
        let topOffset = currentTopOffset
        let x = base.screenFrame.midX - expandedW / 2
        let y = base.screenFrame.maxY - topOffset - peekHeight
        return NSRect(x: x, y: y, width: expandedW, height: peekHeight + topOffset + 8)
    }

    /// True when the cursor is inside the extra vertical area below the 1-row bar
    /// (e.g. the 2-line mini-notch lyrics strip covering browser tabs underneath).
    private func isCursorInCollapsedLowerStrip(_ point: NSPoint, horizontalPadding: CGFloat = 8, bottomPadding: CGFloat = 6) -> Bool {
        let collapsedRect = currentCollapsedTriggerRect().insetBy(dx: -horizontalPadding, dy: -bottomPadding)
        let peekBarBottomY = currentPeekingScreenRect().minY
        return collapsedRect.contains(point) && point.y < peekBarBottomY
    }

    private func handlePointerMoved() {
        guard !state.isHiddenForFullscreen, !state.isPlayingHelloIntro, NSApp.modalWindow == nil else { return }
        let mouseLocation = NSEvent.mouseLocation

        if state.isExpanded {
            let expandedRect = NotchGeometry.expandedScreenRect(
                for: state.metrics,
                expandedSize: effectiveExpandedSize(for: state.metrics)
            ).insetBy(dx: -16, dy: -16)

            if expandedRect.contains(mouseLocation) {
                state.isPreviewingAppearance = false
                state.cancelMenuBarHold()
                state.cancelScheduledCollapse()
            } else if isTrackingMenu || state.isPopoverPresented || state.isMenuBarHoldActive || state.isPreviewingAppearance || state.isPreviewingGlow {
                // Keep the notch expanded while a menu dropdown, popover, menu bar hold, or settings preview is active.
                return
            } else if settings.closeTrigger.closesOnCursorExit {
                state.scheduleHoverCollapse(delay: 0.3)
            }
        } else if state.isPeeking {
            updateMouseInteractivity()
            if state.isPassiveMenuPreview {
                return
            }
            if state.isIntroPeeking {
                let peekRect = currentPeekingScreenRect().insetBy(dx: -12, dy: -10)
                if peekRect.contains(mouseLocation) {
                    // User engaged with the intro peek bar -> hand off to normal peek behavior.
                    state.isIntroPeeking = false
                    state.cancelScheduledPeekHide()
                }
                return
            }
            let peekBarKeepRect = currentPeekingScreenRect().insetBy(dx: -12, dy: -6)
            let inLowerLyricZone = isCursorInCollapsedLowerStrip(mouseLocation)

            if settings.openTrigger == .hoverToExpand {
                if currentPeekingScreenRect().contains(mouseLocation) {
                    state.cancelScheduledPeekHide()
                    state.scheduleHoverExpand(delay: settings.hoverDelay) { [weak self] in
                        self?.activeGlowModule()
                    }
                } else if inLowerLyricZone || peekBarKeepRect.contains(mouseLocation) {
                    state.cancelScheduledHoverExpand()
                    state.cancelScheduledPeekHide()
                } else {
                    state.cancelScheduledHoverExpand()
                    state.schedulePeekHide(delay: 0.14)
                }
                return
            }

            if peekBarKeepRect.contains(mouseLocation) || inLowerLyricZone {
                state.cancelScheduledPeekHide()
            } else {
                state.schedulePeekHide(delay: 0.14)
            }
        } else {
            // Collapsed hover is driven by NotchHoverSensorView's NSTrackingArea when inactive,
            // and handled here as fallback when Hello Notch itself is the active app (localMove).
            if mouseLocation.y < state.metrics.screenFrame.maxY - 96 {
                return
            }
            let triggerRect = currentCollapsedTriggerRect()
            if triggerRect.contains(mouseLocation) {
                ensureFullPanelFrame()
                if isCursorInCollapsedLowerStrip(mouseLocation) {
                    state.schedulePeek(delay: settings.hoverDelay)
                } else {
                    switch settings.openTrigger {
                    case .hoverToExpand:
                        state.scheduleHoverExpand(delay: settings.hoverDelay) { [weak self] in
                            self?.activeGlowModule()
                        }
                    case .clickToExpand:
                        state.schedulePeek(delay: settings.hoverDelay)
                    }
                }
            } else {
                state.cancelScheduledPeekShow()
                state.cancelScheduledHoverExpand()
            }
        }
    }

    private func hasActiveFileDragSession() -> Bool {
        let dragPB = NSPasteboard(name: .drag)
        let count = dragPB.changeCount
        guard count != baselineDragPasteboardCount else { return false }

        if count != checkedDragPasteboardCount {
            checkedDragPasteboardCount = count
            let types = dragPB.types ?? []
            let hasFileType = types.contains(.fileURL)
                || types.contains(NSPasteboard.PasteboardType("NSFilenamesPboardType"))
                || types.contains(NSPasteboard.PasteboardType("com.apple.pasteboard.promised-file-url"))
            if hasFileType {
                cachedDragHasFilePayload = true
            } else {
                cachedDragHasFilePayload = dragPB.canReadObject(
                    forClasses: [NSURL.self],
                    options: [.urlReadingFileURLsOnly: true]
                )
            }
        }
        return cachedDragHasFilePayload
    }

    private func handlePointerDragged() {
        guard !isScreenLocked,
              !state.isHiddenForFullscreen,
              !state.isExpanded,
              (settings.enableShelf || settings.enableAirDrop) else { return }

        let mouseLocation = NSEvent.mouseLocation
        let screenFrame = state.metrics.screenFrame
        guard mouseLocation.y >= screenFrame.maxY - 64,
              abs(mouseLocation.x - screenFrame.midX) <= max(240, state.metrics.collapsedSize.width) else {
            return
        }

        guard hasActiveFileDragSession() else { return }

        let dragRect = currentCollapsedTriggerRect()
        if dragRect.contains(mouseLocation) {
            ensureFullPanelFrame()
            state.cancelScheduledPeek()
            state.isPeeking = false
            state.isDragHovering = true
            panel.ignoresMouseEvents = false
            state.activeModule = .shelf
            state.expand(module: .shelf)
        }
    }

    private func handleDragEnded() {
        baselineDragPasteboardCount = NSPasteboard(name: .drag).changeCount
        checkedDragPasteboardCount = -1
        cachedDragHasFilePayload = false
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
        if settings.enableTimers && settings.timersShowNotchGlow && (
            timersStore.isEyeRestDue || timersStore.isBreakPromptDue || timersStore.isCountdownComplete
        ) {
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

    private func shouldOpenUpdateViewFromCollapsedClick() -> Bool {
        guard updaterController.shouldShowMiniNotchUpdate else { return false }
        let showShelf = !shelfStore.items.isEmpty && settings.shelfShowFileCountBadge
        if showShelf || activeGlowModule() != nil || localReceiveStore.isSessionActive || musicStore.shouldShowCollapsedIndicator {
            return false
        }
        if settings.enableTimers && (timersStore.isEyeRestDue || (settings.timersShowCollapsedCountdown && (timersStore.isBreakPromptDue || timersStore.isCountdownComplete || timersStore.isAnyTimerRunning))) {
            return false
        }
        if settings.enableBattery && settings.batteryShowCollapsedIndicator {
            let isBatteryLow = batteryManager.percentage <= settings.batteryLowAlertThreshold
            let isBatteryFullOrLimit = batteryManager.isPluggedIn
                && (batteryManager.percentage >= settings.batteryFullAlertThreshold || batteryManager.percentage >= 100)
            if batteryManager.activeAlert != nil || batteryManager.isCharging || isBatteryLow || isBatteryFullOrLimit {
                return false
            }
        }
        if settings.enableCaffeine && settings.caffeineShowCollapsedIndicator && (caffeineManager.isComplete || caffeineManager.isActive) {
            return false
        }
        if settings.enablePrayerTimes && settings.prayerShowCollapsedIndicator,
           let next = prayerTimesStore.nextPrayer,
           next.date.timeIntervalSinceNow <= Double(settings.prayerCollapsedLeadMinutes * 60) {
            return false
        }
        return true
    }

    private func preferredCollapsedClickModule() -> NotchModule? {
        if let glowModule = activeGlowModule() {
            return glowModule
        }

        let hasHigherPriorityCollapsedStatus =
            (settings.enableTimers && timersStore.isEyeRestDue)
            || (settings.enableTimers && settings.timersShowCollapsedCountdown && (
                timersStore.isBreakPromptDue
                || timersStore.isCountdownComplete
                || timersStore.isRunning
                || timersStore.isCountdownRunning
                || timersStore.isStopwatchRunning
            ))
            || (settings.enableBattery && settings.batteryShowCollapsedIndicator && batteryManager.activeAlert != nil)
            || (settings.enableCaffeine && settings.caffeineShowCollapsedIndicator && caffeineManager.isComplete)

        if !hasHigherPriorityCollapsedStatus && localReceiveStore.isSessionActive {
            localReceiveStore.isReceivePanelPresented = true
            return .shelf
        }

        if !hasHigherPriorityCollapsedStatus && musicStore.shouldShowCollapsedIndicator {
            return .music
        }

        return nil
    }

    private func handleMouseDownOutsideCheck(localEvent: NSEvent? = nil) {
        guard !isTrackingMenu, !state.isPopoverPresented, !state.isPresentingModal, !state.isPlayingHelloIntro, NSApp.modalWindow == nil else { return }

        // Clicking controls inside Hello Notch's own Preferences/pop-out windows must never
        // collapse the notch on mouseDown (which previously caused a collapse-then-reopen bounce
        // when switching Notch Style, Theme, or dragging the Glass Tint slider).
        if let localEvent, localEvent.windowNumber != panel.windowNumber {
            return
        }

        let mouseLocation = NSEvent.mouseLocation

        if !state.isExpanded {
            if state.isPeeking {
                let peekRect = currentPeekingScreenRect().insetBy(dx: -4, dy: -2)
                if peekRect.contains(mouseLocation) {
                    if panel.canBecomeKey && !panel.isKeyWindow {
                        panel.makeKey()
                    }
                    // Clicks inside the peeking bar are handled by SwiftUI:
                    // icon buttons open their module, Settings opens Preferences,
                    // and any empty area (wings or center notch) expands the full notch.
                    return
                }
                // Clicking underlying app controls (e.g. browser tabs) inside the dodged lower
                // lyric strip must keep the notch stably parked in 1-row Preview Mode.
                if isCursorInCollapsedLowerStrip(mouseLocation) {
                    return
                }
                // Clicked outside both the peeking bar and lower strip -> dismiss immediately
                if !state.isPassiveMenuPreview {
                    state.cancelScheduledPeek()
                    state.isPeeking = false
                    state.isIntroPeeking = false
                }
                return
            }

            let triggerRect = currentCollapsedTriggerRect()
            if triggerRect.contains(mouseLocation) {
                ensureFullPanelFrame()
                if isCursorInCollapsedLowerStrip(mouseLocation, horizontalPadding: 0, bottomPadding: 0) {
                    // Fast click on an underlying control before hoverDelay elapsed: dodge into
                    // 1-row Preview Mode instead of hijacking the click into Full Notch.
                    state.cancelScheduledPeek()
                    state.isPeeking = true
                    updateMouseInteractivity()
                    return
                }
                state.cancelScheduledPeek()
                state.isPeeking = false
                if shouldOpenUpdateViewFromCollapsedClick() {
                    state.isShowingUpdateView = true
                    state.expand()
                } else {
                    state.isShowingUpdateView = false
                    state.expand(module: preferredCollapsedClickModule())
                }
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

        if settings.closeTrigger.closesOnClickOutside && !state.isTeleprompterReading {
            state.collapse()
        }
    }

    private func handleScrollWheel(_ event: NSEvent) {
        guard settings.swipeGestures,
              state.isExpanded,
              !state.isPopoverPresented,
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
              !state.isPopoverPresented,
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

        if state.activeModule == .music && event.keyCode == 49 { // Spacebar
            musicStore.togglePlayPause()
            return true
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
