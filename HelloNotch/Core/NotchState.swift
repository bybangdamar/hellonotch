import AppKit
import Combine
import Foundation

final class NotchState: ObservableObject {
    @Published var isExpanded: Bool = false
    @Published var isPeeking: Bool = false
    @Published var isIntroPeeking: Bool = false
    @Published var isPassiveMenuPreview: Bool = false
    @Published var activeModule: NotchModule = .shelf
    @Published var metrics: NotchMetrics
    @Published var isDragHovering: Bool = false
    @Published var isHiddenForFullscreen: Bool = false
    @Published var isPresentingModal: Bool = false
    @Published var isPopoverPresented: Bool = false
    @Published var isTeleprompterReading: Bool = false
    @Published var isPreviewingGlow: Bool = false
    @Published var isPreviewingAppearance: Bool = false
    @Published var isPlayingHelloIntro: Bool = false
    @Published var isShowingUpdateView: Bool = false
    /// Exact rendered size of the collapsed notch/indicator bar, used for precise hover & click hit-testing.
    var collapsedHitSize: CGSize = .zero {
        didSet {
            if collapsedHitSize != oldValue {
                onCollapsedHitSizeChanged?(collapsedHitSize)
            }
        }
    }
    var onCollapsedHitSizeChanged: ((CGSize) -> Void)?
    /// Called synchronously BEFORE `isExpanded`/`isPlayingHelloIntro` flips to `true`
    /// so the backing `NSPanel` restores to full height before SwiftUI commits frame 0 of the expand animation.
    var onWillRequireFullPanel: (() -> Void)?

    var isMenuBarHoldActive: Bool = false

    private var collapseWorkItem: DispatchWorkItem?
    private var menuBarHoldWorkItem: DispatchWorkItem?
    private var hoverExpandWorkItem: DispatchWorkItem?
    private var peekShowWorkItem: DispatchWorkItem?
    private var peekHideWorkItem: DispatchWorkItem?

    init(metrics: NotchMetrics = NotchGeometry.metrics(for: NSScreen.main ?? NSScreen.screens.first)) {
        self.metrics = metrics
    }

    func playHelloIntro() {
        guard !isExpanded, !isHiddenForFullscreen else { return }
        onWillRequireFullPanel?()
        cancelScheduledPeek()
        cancelScheduledHoverExpand()
        isPeeking = false
        isPlayingHelloIntro = true
    }

    func finishHelloIntro() {
        guard isPlayingHelloIntro else { return }
        isPlayingHelloIntro = false
        guard !isHiddenForFullscreen, !isExpanded else { return }
        onWillRequireFullPanel?()
        cancelScheduledPeek()
        isPeeking = true
        isIntroPeeking = true
        schedulePeekHide(delay: 3.0)
    }

    func expand(module: NotchModule? = nil) {
        cancelScheduledCollapse()
        cancelScheduledHoverExpand()
        cancelScheduledPeek()
        isPeeking = false
        isIntroPeeking = false
        isPassiveMenuPreview = false
        isPlayingHelloIntro = false
        if let module {
            activeModule = module
            isShowingUpdateView = false
        }
        guard !isExpanded else { return }
        onWillRequireFullPanel?()
        isExpanded = true
    }

    func collapse() {
        cancelScheduledCollapse()
        cancelMenuBarHold()
        cancelScheduledHoverExpand()
        cancelScheduledPeek()
        isDragHovering = false
        isPeeking = false
        isIntroPeeking = false
        isPassiveMenuPreview = false
        isPopoverPresented = false
        isPreviewingGlow = false
        isPreviewingAppearance = false
        isShowingUpdateView = false
        guard isExpanded else { return }
        isExpanded = false
    }

    func scheduleHoverExpand(delay: TimeInterval, module: @escaping () -> NotchModule?) {
        cancelScheduledPeek()
        guard !isExpanded, !isHiddenForFullscreen, hoverExpandWorkItem == nil else { return }

        let workItem = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.hoverExpandWorkItem = nil
                if !self.isExpanded && !self.isHiddenForFullscreen {
                    self.expand(module: module())
                }
            }
        }
        hoverExpandWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0.02, delay), execute: workItem)
    }

    func cancelScheduledHoverExpand() {
        hoverExpandWorkItem?.cancel()
        hoverExpandWorkItem = nil
    }

    func toggle() {
        if isExpanded {
            collapse()
        } else {
            expand()
        }
    }

    func schedulePeek(delay: TimeInterval) {
        cancelScheduledPeekHide()
        guard !isExpanded, !isPeeking, !isHiddenForFullscreen, peekShowWorkItem == nil else { return }

        let workItem = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.peekShowWorkItem = nil
                if !self.isExpanded && !self.isHiddenForFullscreen && !self.isDragHovering {
                    self.onWillRequireFullPanel?()
                    self.isPeeking = true
                }
            }
        }
        peekShowWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0.02, delay), execute: workItem)
    }

    func schedulePeekHide(delay: TimeInterval = 0.14) {
        cancelScheduledPeekShow()
        guard isPeeking, peekHideWorkItem == nil else { return }

        let workItem = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.peekHideWorkItem = nil
                if self.isPeeking && !self.isExpanded {
                    self.isPeeking = false
                    self.isIntroPeeking = false
                }
            }
        }
        peekHideWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0.04, delay), execute: workItem)
    }

    func cancelScheduledPeek() {
        cancelScheduledPeekShow()
        cancelScheduledPeekHide()
    }

    func cancelScheduledPeekShow() {
        peekShowWorkItem?.cancel()
        peekShowWorkItem = nil
    }

    func cancelScheduledPeekHide() {
        peekHideWorkItem?.cancel()
        peekHideWorkItem = nil
    }

    func scheduleHoverCollapse(delay: TimeInterval = 0.28, forceReset: Bool = false) {
        if forceReset {
            cancelScheduledCollapse()
        }
        guard isExpanded, !isPresentingModal, !isPopoverPresented, !isTeleprompterReading, !isDragHovering, collapseWorkItem == nil else { return }

        let workItem = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.collapseWorkItem = nil
                if self.isExpanded && !self.isPresentingModal && !self.isPopoverPresented && !self.isTeleprompterReading && !self.isDragHovering {
                    self.collapse()
                }
            }
        }
        collapseWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0.05, delay), execute: workItem)
    }

    func beginMenuBarHold(duration: TimeInterval) {
        cancelMenuBarHold()
        cancelScheduledCollapse()
        isMenuBarHoldActive = true

        let workItem = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.menuBarHoldWorkItem = nil
                self.isMenuBarHoldActive = false
                if self.isExpanded && !self.isPresentingModal && !self.isPopoverPresented && !self.isTeleprompterReading && !self.isDragHovering {
                    self.collapse()
                }
            }
        }
        menuBarHoldWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0.5, duration), execute: workItem)
    }

    func cancelMenuBarHold() {
        menuBarHoldWorkItem?.cancel()
        menuBarHoldWorkItem = nil
        isMenuBarHoldActive = false
    }

    func cancelScheduledCollapse() {
        collapseWorkItem?.cancel()
        collapseWorkItem = nil
    }
}
