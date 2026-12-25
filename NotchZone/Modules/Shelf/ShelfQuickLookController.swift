import AppKit
import Foundation
import Quartz

final class ShelfQuickLookController: NSObject, QLPreviewPanelDataSource, QLPreviewPanelDelegate {
    static let shared = ShelfQuickLookController()

    private var previewURLs: [URL] = []

    private override init() {
        super.init()
    }

    var isVisible: Bool {
        QLPreviewPanel.sharedPreviewPanelExists() && QLPreviewPanel.shared().isVisible
    }

    func togglePreview(for urls: [URL]) {
        guard !urls.isEmpty else {
            dismissIfVisible()
            return
        }

        if isVisible {
            dismissIfVisible()
            return
        }

        previewURLs = urls
        guard let panel = QLPreviewPanel.shared() else { return }
        panel.dataSource = self
        panel.delegate = self
        panel.currentPreviewItemIndex = 0
        panel.reloadData()
        panel.makeKeyAndOrderFront(nil)
    }

    @discardableResult
    func dismissIfVisible() -> Bool {
        guard isVisible, let panel = QLPreviewPanel.shared() else { return false }
        panel.orderOut(nil)
        return true
    }

    func updatePreviewIfVisible(with urls: [URL]) {
        guard isVisible, let panel = QLPreviewPanel.shared() else { return }
        if urls.isEmpty {
            panel.orderOut(nil)
            return
        }
        previewURLs = urls
        panel.reloadData()
    }

    // MARK: - QLPreviewPanelDataSource

    func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int {
        previewURLs.count
    }

    func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> (any QLPreviewItem)! {
        guard previewURLs.indices.contains(index) else { return nil }
        return previewURLs[index] as NSURL
    }

    // MARK: - QLPreviewPanelDelegate

    func previewPanel(_ panel: QLPreviewPanel!, handle event: NSEvent!) -> Bool {
        guard let event else { return false }
        if event.type == .keyDown && (event.keyCode == 49 || event.keyCode == 53) {
            panel.orderOut(nil)
            return true
        }
        return false
    }
}
