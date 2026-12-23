import AppKit
import Combine
import Foundation

final class NotchState: ObservableObject {
    @Published var isExpanded: Bool = false
    @Published var isPeeking: Bool = false
    @Published var activeModule: NotchModule = .shelf
    @Published var metrics: NotchMetrics
    @Published var isDragHovering: Bool = false
    @Published var isHiddenForFullscreen: Bool = false
    @Published var isPresentingModal: Bool = false

    private var collapseWorkItem: DispatchWorkItem?

    init(metrics: NotchMetrics = NotchGeometry.metrics(for: NSScreen.main ?? NSScreen.screens.first)) {
        self.metrics = metrics
    }

    func expand(module: NotchModule? = nil) {
        cancelScheduledCollapse()
        isPeeking = false
        if let module {
            activeModule = module
        }
        guard !isExpanded else { return }
        isExpanded = true
    }

    func collapse() {
        cancelScheduledCollapse()
        isDragHovering = false
        isPeeking = false
        guard isExpanded else { return }
        isExpanded = false
    }

    func toggle() {
        if isExpanded {
            collapse()
        } else {
            expand()
        }
    }

    func scheduleHoverCollapse(delay: TimeInterval = 0.28) {
        guard isExpanded, !isPresentingModal, !isDragHovering, collapseWorkItem == nil else { return }

        let workItem = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.collapseWorkItem = nil
                if self.isExpanded && !self.isPresentingModal && !self.isDragHovering {
                    self.collapse()
                }
            }
        }
        collapseWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0.05, delay), execute: workItem)
    }

    func cancelScheduledCollapse() {
        collapseWorkItem?.cancel()
        collapseWorkItem = nil
    }
}
