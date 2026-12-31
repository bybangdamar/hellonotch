import AppKit
import Combine
import Foundation

final class ShelfStore: ObservableObject {
    @Published private(set) var items: [ShelfItem] = []
    @Published var selectedIDs: Set<UUID> = []
    @Published var transferMode: ShelfTransferMode
    @Published private(set) var isZipping = false
    @Published private(set) var zipFeedback: String?

    private let settings: AppSettings
    private var lastSelectedID: UUID?
    private var lastItemClickDate: Date = .distantPast
    private var settingsCancellable: AnyCancellable?
    private var autoCleanWorkItem: DispatchWorkItem?
    private var workspaceObservers: [NSObjectProtocol] = []
    private var isSleeping = false
    private var zipFeedbackTask: Task<Void, Never>?

    init(settings: AppSettings = .shared) {
        self.settings = settings
        self.transferMode = settings.shelfDefaultMode
        DispatchQueue.global(qos: .background).asyncAfter(deadline: .now() + 10.0) { [weak self] in
            Task { @MainActor [weak self] in
                self?.cleanupStaleTempArchives()
            }
        }
        setupSleepObservers()
        scheduleNextAutoClean()
        self.settingsCancellable = settings.objectWillChange
            .debounce(for: .milliseconds(150), scheduler: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else { return }
                if self.items.isEmpty && settings.shelfAutoResetModeWhenEmpty && self.transferMode != settings.shelfDefaultMode {
                    self.transferMode = settings.shelfDefaultMode
                }
                self.scheduleNextAutoClean()
            }
    }

    deinit {
        autoCleanWorkItem?.cancel()
        zipFeedbackTask?.cancel()
        let wsCenter = NSWorkspace.shared.notificationCenter
        for observer in workspaceObservers {
            wsCenter.removeObserver(observer)
        }
    }

    private func setupSleepObservers() {
        let wsCenter = NSWorkspace.shared.notificationCenter
        workspaceObservers.append(
            wsCenter.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.isSleeping = true
                    self?.autoCleanWorkItem?.cancel()
                    self?.autoCleanWorkItem = nil
                }
            }
        )
        workspaceObservers.append(
            wsCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.isSleeping = false
                    self?.scheduleNextAutoClean()
                }
            }
        )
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
            scheduleNextAutoClean()
        }
    }

    func remove(id: UUID) {
        items.removeAll { $0.id == id }
        selectedIDs.remove(id)
        if lastSelectedID == id {
            lastSelectedID = selectedIDs.first
        }
        scheduleNextAutoClean()
    }

    func remove(ids: Set<UUID>) {
        guard !ids.isEmpty else { return }
        items.removeAll { ids.contains($0.id) }
        selectedIDs.subtract(ids)
        if let last = lastSelectedID, ids.contains(last) {
            lastSelectedID = selectedIDs.first
        }
        scheduleNextAutoClean()
    }

    func removeSelected() {
        remove(ids: selectedIDs)
    }

    func clearAll() {
        items.removeAll()
        selectedIDs.removeAll()
        lastSelectedID = nil
        scheduleNextAutoClean()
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

    // MARK: - Quick Look Preview

    func toggleQuickLook() {
        let targetItems: [ShelfItem]
        if !selectedIDs.isEmpty {
            targetItems = items.filter { selectedIDs.contains($0.id) }
        } else {
            targetItems = []
        }
        ShelfQuickLookController.shared.togglePreview(for: targetItems.map(\.url))
    }

    @discardableResult
    func dismissQuickLookIfVisible() -> Bool {
        ShelfQuickLookController.shared.dismissIfVisible()
    }

    // MARK: - One-Click Zip Archive

    func zipCurrentItems() {
        guard !isZipping, !items.isEmpty else { return }
        let fileManager = FileManager.default
        let sourceURLs = items.map(\.url).filter { url in
            guard fileManager.fileExists(atPath: url.path),
                  fileManager.isReadableFile(atPath: url.path) else {
                return false
            }
            // Reject broken/dangling symlinks before invoking zip.
            return (try? url.checkResourceIsReachable()) == true
        }
        guard !sourceURLs.isEmpty else {
            showZipFeedback("No files found")
            return
        }

        isZipping = true
        zipFeedback = nil

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd_HHmm"
        let baseName = "Dropzone_\(formatter.string(from: Date()))"
        var archiveURL = fileManager.temporaryDirectory.appendingPathComponent("\(baseName).zip")
        if fileManager.fileExists(atPath: archiveURL.path) {
            let preciseFormatter = DateFormatter()
            preciseFormatter.dateFormat = "yyyy-MM-dd_HHmmss"
            archiveURL = fileManager.temporaryDirectory.appendingPathComponent("Dropzone_\(preciseFormatter.string(from: Date())).zip")
        }

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var succeeded = true
            for url in sourceURLs {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
                process.currentDirectoryURL = url.deletingLastPathComponent()
                process.arguments = ["-r", "-q", "-y", archiveURL.path, "--", url.lastPathComponent]
                process.standardOutput = FileHandle.nullDevice
                process.standardError = FileHandle.nullDevice

                do {
                    try process.run()
                    process.waitUntilExit()
                    if process.terminationStatus != 0 {
                        succeeded = false
                        break
                    }
                } catch {
                    succeeded = false
                    break
                }
            }

            let exists = FileManager.default.fileExists(atPath: archiveURL.path)
            DispatchQueue.main.async {
                guard let self else { return }
                self.isZipping = false
                if succeeded && exists {
                    self.add(urls: [archiveURL])
                    NSWorkspace.shared.activateFileViewerSelecting([archiveURL])
                    self.showZipFeedback("Zipped!")
                } else {
                    try? FileManager.default.removeItem(at: archiveURL)
                    self.showZipFeedback("Zip failed")
                }
            }
        }
    }

    private func showZipFeedback(_ message: String) {
        zipFeedback = message
        zipFeedbackTask?.cancel()
        zipFeedbackTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.0))
            guard !Task.isCancelled else { return }
            await MainActor.run {
                if self?.zipFeedback == message {
                    self?.zipFeedback = nil
                }
            }
        }
    }

    /// Removes leftover `Dropzone_*.zip` temp archives older than 24 hours on app launch.
    private func cleanupStaleTempArchives() {
        DispatchQueue.global(qos: .utility).async {
            let fileManager = FileManager.default
            let tempDir = fileManager.temporaryDirectory
            guard let files = try? fileManager.contentsOfDirectory(
                at: tempDir,
                includingPropertiesForKeys: [.contentModificationDateKey],
                options: [.skipsHiddenFiles]
            ) else { return }

            let cutoff = Date().addingTimeInterval(-86_400)
            for url in files {
                let name = url.lastPathComponent
                guard name.hasPrefix("Dropzone_"), name.hasSuffix(".zip") else { continue }
                let modDate = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                if modDate < cutoff {
                    try? fileManager.removeItem(at: url)
                }
            }
        }
    }

    // MARK: - Auto-Clean

    func performQuitCleanup() {
        autoCleanWorkItem?.cancel()
        autoCleanWorkItem = nil
        if settings.shelfAutoCleanPolicy == .onQuit {
            clearAll()
        }
    }

    private func scheduleNextAutoClean() {
        autoCleanWorkItem?.cancel()
        autoCleanWorkItem = nil
        guard !isSleeping,
              let maxAge = settings.shelfAutoCleanPolicy.maxAgeSeconds else {
            return
        }
        purgeExpiredItems(maxAge: maxAge)
        guard let oldest = items.map(\.addedAt).min() else { return }
        let delay = max(1.0, oldest.addingTimeInterval(maxAge).timeIntervalSinceNow)
        let item = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                self?.scheduleNextAutoClean()
            }
        }
        autoCleanWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    private func purgeExpiredItems(maxAge: TimeInterval) {
        guard !items.isEmpty else { return }
        let now = Date()
        let expiredIDs = Set(items.filter { now.timeIntervalSince($0.addedAt) >= maxAge }.map(\.id))
        if !expiredIDs.isEmpty {
            remove(ids: expiredIDs)
        }
    }
}
