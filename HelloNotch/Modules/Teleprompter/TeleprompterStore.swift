import Combine
import Foundation
import SwiftUI

enum TeleprompterViewMode: Equatable {
    case library
    case player
    case editor
}

final class TeleprompterStore: ObservableObject {
    @Published var scriptText: String = ""
    @Published var viewMode: TeleprompterViewMode = .library
    @Published var activeScriptID: UUID?
    @Published var draftTitle: String = ""
    @Published var draftContent: String = ""
    @Published var editingScript: TeleprompterScript?

    @Published var isPlaying: Bool = false
    @Published var isEditing: Bool = false
    @Published var scrollOffset: CGFloat = 0
    @Published var contentHeight: CGFloat = 0
    @Published var viewportHeight: CGFloat = 140
    @Published var viewportWidth: CGFloat = 520
    @Published var scrollSpeed: Double
    @Published var fontSize: Double

    let manager = TeleprompterManager()

    private var editorReturnMode: TeleprompterViewMode = .library
    private var activeSurfaceIDs: Set<ObjectIdentifier> = []
    private let settings: AppSettings
    private var scrollTimer: Timer?
    private var lastTickDate: Date?
    private var cancellables: Set<AnyCancellable> = []

    static let minSpeed: Double = 1.5
    static let maxSpeed: Double = 40
    static let minFontSize: Double = 12
    static let maxFontSize: Double = 36
    static let fontSizePresets: [Double] = [12, 14, 16, 18, 20, 22, 24, 28, 32, 36]
    static let wpmPresets: [Int] = [80, 100, 120, 135, 150, 165, 180, 200, 220, 240]

    var scripts: [TeleprompterScript] {
        manager.scripts
    }

    var activeScript: TeleprompterScript? {
        guard let id = activeScriptID else { return nil }
        return manager.scripts.first(where: { $0.id == id })
    }

    var hasScript: Bool {
        !scriptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var maxScrollOffset: CGFloat {
        max(0, contentHeight - viewportHeight)
    }

    var estimatedLineHeight: CGFloat {
        CGFloat(fontSize * 1.48)
    }

    var estimatedWPM: Int {
        let usableWidth = max(120, viewportWidth - 36)
        let avgCharWidth = max(6, CGFloat(fontSize) * 0.52)
        let wordsPerLine = max(2, (usableWidth / avgCharWidth) / 6.0)
        let linesPerSecond = CGFloat(scrollSpeed) / max(1, estimatedLineHeight)
        return max(10, Int((linesPerSecond * wordsPerLine * 60.0).rounded()))
    }

    var nearestWPMPresetIndex: Int {
        let current = estimatedWPM
        var bestIdx = 0
        var bestDiff = Int.max
        for (idx, preset) in Self.wpmPresets.enumerated() {
            let diff = abs(preset - current)
            if diff < bestDiff {
                bestDiff = diff
                bestIdx = idx
            }
        }
        return bestIdx
    }

    var nearestFontSizePresetIndex: Int {
        var bestIdx = 0
        var bestDiff = Double.greatestFiniteMagnitude
        for (idx, preset) in Self.fontSizePresets.enumerated() {
            let diff = abs(preset - fontSize)
            if diff < bestDiff {
                bestDiff = diff
                bestIdx = idx
            }
        }
        return bestIdx
    }

    init(settings: AppSettings = .shared) {
        self.settings = settings
        self.scrollSpeed = Self.clamp(settings.teleprompterDefaultSpeed, min: Self.minSpeed, max: Self.maxSpeed)
        self.fontSize = Self.clamp(settings.teleprompterDefaultFontSize, min: Self.minFontSize, max: Self.maxFontSize)

        if !settings.enableTeleprompter {
            manager.unloadFromMemory()
        }

        manager.objectWillChange
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)

        settings.objectWillChange
            .debounce(for: .milliseconds(150), scheduler: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else { return }
                if self.settings.enableTeleprompter {
                    if !self.activeSurfaceIDs.isEmpty {
                        self.manager.reloadIfNeeded()
                    }
                } else {
                    self.stopAll()
                    self.clearLoadedState()
                }
            }
            .store(in: &cancellables)
    }

    func setSurfaceActive(_ active: Bool, id: ObjectIdentifier) {
        if active {
            activeSurfaceIDs.insert(id)
            if settings.enableTeleprompter {
                manager.reloadIfNeeded()
            }
        } else {
            activeSurfaceIDs.remove(id)
            if activeSurfaceIDs.isEmpty && !isPlaying && !isEditing {
                clearLoadedState()
            }
        }
    }

    private func clearLoadedState() {
        scriptText = ""
        draftTitle = ""
        draftContent = ""
        editingScript = nil
        activeScriptID = nil
        viewMode = .library
        manager.unloadFromMemory()
    }

    deinit {
        stopTimer()
    }

    // MARK: - Multi-Script Library Actions

    func openLibrary() {
        pause()
        isEditing = false
        editingScript = nil
        viewMode = .library
    }

    func selectScript(_ script: TeleprompterScript) {
        pause()
        isEditing = false
        activeScriptID = script.id
        scriptText = script.content
        scrollOffset = 0
        viewMode = .player
    }

    func beginNewScript() {
        pause()
        isEditing = true
        editingScript = nil
        editorReturnMode = .library
        draftTitle = ""
        draftContent = ""
        viewMode = .editor
    }

    func beginEditScript(_ script: TeleprompterScript, returnTo mode: TeleprompterViewMode = .library) {
        pause()
        isEditing = true
        editingScript = script
        editorReturnMode = mode
        draftTitle = script.title
        draftContent = script.content
        viewMode = .editor
    }

    func cancelEditor() {
        isEditing = false
        editingScript = nil
        viewMode = (editorReturnMode == .player && activeScript != nil) ? .player : .library
    }

    func saveDraft() {
        let trimmedContent = draftContent.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedContent.isEmpty else {
            cancelEditor()
            return
        }

        if let existing = editingScript {
            manager.updateScript(existing, title: draftTitle, content: draftContent)
            if activeScriptID == existing.id {
                scriptText = draftContent
                scrollOffset = min(scrollOffset, maxScrollOffset)
            }
        } else {
            let created = manager.addScript(title: draftTitle, content: draftContent)
            activeScriptID = created.id
            scriptText = created.content
            scrollOffset = 0
        }

        let target = (editorReturnMode == .player && activeScript != nil) ? TeleprompterViewMode.player : .library
        isEditing = false
        editingScript = nil
        viewMode = target
    }

    func commitPopOutEdit() {
        let trimmed = scriptText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if let active = activeScript {
            manager.updateScript(active, title: active.title, content: scriptText)
        } else {
            let created = manager.addScript(title: "", content: scriptText)
            activeScriptID = created.id
        }
        scrollOffset = min(scrollOffset, maxScrollOffset)
    }

    func deleteScript(_ script: TeleprompterScript) {
        manager.deleteScript(script)
        if activeScriptID == script.id {
            pause()
            activeScriptID = nil
            scriptText = ""
            scrollOffset = 0
            contentHeight = 0
            viewMode = .library
        }
    }

    func togglePin(_ script: TeleprompterScript) {
        manager.togglePin(script)
    }

    func clearUnpinnedScripts() {
        let activeWasUnpinned = activeScript.map { !$0.isPinned } ?? false
        manager.clearUnpinned()
        if activeWasUnpinned {
            pause()
            activeScriptID = nil
            scriptText = ""
            scrollOffset = 0
            contentHeight = 0
            viewMode = .library
        }
    }

    // MARK: - Playback Controls

    func togglePlayPause() {
        if isPlaying {
            pause()
        } else {
            play()
        }
    }

    func play() {
        guard hasScript else { return }
        isEditing = false
        if scrollOffset >= maxScrollOffset && maxScrollOffset > 0 {
            scrollOffset = 0
        }
        guard !isPlaying else { return }
        isPlaying = true
        lastTickDate = Date()

        let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.tick()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        scrollTimer = timer
    }

    func pause() {
        isPlaying = false
        stopTimer()
    }

    func reset() {
        pause()
        scrollOffset = 0
    }

    func nudgeScroll(lines: CGFloat) {
        if isPlaying {
            pause()
        }
        let delta = lines * estimatedLineHeight
        let next = scrollOffset + delta
        scrollOffset = max(0, min(maxScrollOffset, next))
    }

    func stepFontSize(by step: Int) {
        let nextIdx = max(0, min(Self.fontSizePresets.count - 1, nearestFontSizePresetIndex + step))
        setFontSize(Self.fontSizePresets[nextIdx])
    }

    func adjustFontSize(by delta: Double) {
        setFontSize(fontSize + delta)
    }

    func setViewportWidth(_ newWidth: CGFloat) {
        let clampedWidth = max(120, newWidth)
        guard abs(clampedWidth - viewportWidth) > 1 else { return }
        let targetWPM = estimatedWPM
        viewportWidth = clampedWidth
        setWPM(targetWPM)
    }

    func setFontSize(_ newSize: Double) {
        let targetWPM = estimatedWPM
        fontSize = Self.clamp(newSize, min: Self.minFontSize, max: Self.maxFontSize)
        settings.teleprompterDefaultFontSize = fontSize
        setWPM(targetWPM)
        scrollOffset = min(scrollOffset, maxScrollOffset)
    }

    func setWPM(_ targetWPM: Int) {
        let clampedWPM = Swift.max(40, Swift.min(350, targetWPM))
        let usableWidth = max(120, viewportWidth - 36)
        let avgCharWidth = max(6, CGFloat(fontSize) * 0.52)
        let wordsPerLine = max(2, (usableWidth / avgCharWidth) / 6.0)
        let linesPerSecond = (CGFloat(clampedWPM) / 60.0) / wordsPerLine
        let newSpeed = Double(linesPerSecond * max(1, estimatedLineHeight))
        setSpeed(newSpeed)
    }

    func setSpeed(_ newSpeed: Double) {
        let clamped = Self.clamp(newSpeed, min: Self.minSpeed, max: Self.maxSpeed)
        scrollSpeed = clamped
        settings.teleprompterDefaultSpeed = clamped
    }

    func clearScript() {
        clearUnpinnedScripts()
    }

    func stopForCollapse(popOutOpen: Bool) {
        if !popOutOpen {
            pause()
            isEditing = false
            viewMode = .library
        }
    }

    func stopAll() {
        pause()
    }

    private func tick() {
        guard isPlaying else {
            stopTimer()
            return
        }
        let now = Date()
        let dt = min(now.timeIntervalSince(lastTickDate ?? now), 0.1)
        lastTickDate = now

        let next = scrollOffset + CGFloat(scrollSpeed * dt)
        if next >= maxScrollOffset {
            scrollOffset = maxScrollOffset
            pause()
        } else {
            scrollOffset = max(0, next)
        }
    }

    private func stopTimer() {
        scrollTimer?.invalidate()
        scrollTimer = nil
        lastTickDate = nil
    }

    private static func clamp(_ value: Double, min: Double, max: Double) -> Double {
        Swift.max(min, Swift.min(max, value))
    }
}
