import AppKit
import Combine
import Foundation

final class ShelfStore: ObservableObject {
    @Published private(set) var items: [ShelfItem] = []
    @Published var selectedIDs: Set<UUID> = []
    @Published var transferMode: ShelfTransferMode

    private var lastSelectedID: UUID?
    private var lastItemClickDate: Date = .distantPast
    private var settingsCancellable: AnyCancellable?

    init(settings: AppSettings = .shared) {
        self.transferMode = settings.shelfDefaultMode
        self.settingsCancellable = settings.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                DispatchQueue.main.async {
                    guard let self else { return }
                    if self.items.isEmpty && settings.shelfAutoResetModeWhenEmpty && self.transferMode != settings.shelfDefaultMode {
                        self.transferMode = settings.shelfDefaultMode
                    }
                }
            }
    }

    func setTransferMode(_ mode: ShelfTransferMode) {
        guard transferMode != mode else { return }
        DispatchQueue.main.async { [weak self] in
            self?.transferMode = mode
        }
    }

    func add(urls: [URL]) {
        let existingURLs = Set(items.map(\.url))
        var newItems: [ShelfItem] = []

        for rawURL in urls {
            guard rawURL.isFileURL else { continue }
            let standardized = rawURL.standardizedFileURL
            guard !existingURLs.contains(standardized),
                  !newItems.contains(where: { $0.url == standardized }) else { continue }
            newItems.append(ShelfItem(url: standardized))
        }

        if !newItems.isEmpty {
            items.append(contentsOf: newItems)
        }
    }

    func remove(id: UUID) {
        items.removeAll { $0.id == id }
        selectedIDs.remove(id)
        if lastSelectedID == id {
            lastSelectedID = selectedIDs.first
        }
    }

    func remove(ids: Set<UUID>) {
        guard !ids.isEmpty else { return }
        items.removeAll { ids.contains($0.id) }
        selectedIDs.subtract(ids)
        if let last = lastSelectedID, ids.contains(last) {
            lastSelectedID = selectedIDs.first
        }
    }

    func removeSelected() {
        remove(ids: selectedIDs)
    }

    func clearAll() {
        items.removeAll()
        selectedIDs.removeAll()
        lastSelectedID = nil
    }

    func clearSelection() {
        selectedIDs.removeAll()
        lastSelectedID = nil
    }

    func clearSelectionFromBackgroundTap() {
        guard Date().timeIntervalSince(lastItemClickDate) > 0.08 else { return }
        clearSelection()
    }

    func selectAll() {
        selectedIDs = Set(items.map(\.id))
        lastSelectedID = items.last?.id
    }

    func handleClick(id: UUID, isCommandPressed: Bool, isShiftPressed: Bool) {
        lastItemClickDate = Date()
        if isShiftPressed {
            if let anchorID = lastSelectedID ?? selectedIDs.first,
               let anchorIndex = items.firstIndex(where: { $0.id == anchorID }),
               let clickedIndex = items.firstIndex(where: { $0.id == id }) {
                let lower = min(anchorIndex, clickedIndex)
                let upper = max(anchorIndex, clickedIndex)
                let rangeIDs = items[lower...upper].map(\.id)
                selectedIDs.formUnion(rangeIDs)
            } else {
                selectedIDs.insert(id)
                lastSelectedID = id
            }
        } else if isCommandPressed {
            if selectedIDs.contains(id) {
                selectedIDs.remove(id)
            } else {
                selectedIDs.insert(id)
            }
            lastSelectedID = id
        } else {
            selectedIDs = [id]
            lastSelectedID = id
        }
    }

    func dragItems(for initiatingItemID: UUID) -> [ShelfItem] {
        if selectedIDs.contains(initiatingItemID) && selectedIDs.count > 1 {
            return items.filter { selectedIDs.contains($0.id) }
        }
        return items.filter { $0.id == initiatingItemID }
    }

    func handleDragEnded(urls: [URL], operation: NSDragOperation) {
        guard operation.contains(.move) else { return }
        let movedSet = Set(urls.map(\.standardizedFileURL))
        let removedIDs = Set(items.filter { movedSet.contains($0.url) }.map(\.id))
        remove(ids: removedIDs)
    }
}
