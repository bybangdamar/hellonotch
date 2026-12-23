import Combine
import Foundation
import SwiftUI

final class TeleprompterStore: ObservableObject {
    @Published var scriptText: String = "" {
        didSet {
            guard scriptText != oldValue else { return }
            scheduleSave()
        }
    }

    @Published var isPlaying: Bool = false
    @Published var isEditing: Bool = false
    @Published var scrollOffset: CGFloat = 0
    @Published var contentHeight: CGFloat = 0
    @Published var viewportHeight: CGFloat = 140
    @Published var scrollSpeed: Double
    @Published var fontSize: Double

    private let settings: AppSettings
    private let fileManager = FileManager.default
    private var scrollTimer: Timer?
    private var lastTickDate: Date?
    private var saveWorkItem: DispatchWorkItem?

    static let minSpeed: Double = 12
    static let maxSpeed: Double = 120
    static let minFontSize: Double = 12
    static let maxFontSize: Double = 36

    private var appSupportDirectory: URL {
        let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        return base.appendingPathComponent("NotchZone", isDirectory: true)
    }

    private var scriptURL: URL {
        appSupportDirectory.appendingPathComponent("teleprompter_script.txt")
    }

    var hasScript: Bool {
        !scriptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var maxScrollOffset: CGFloat {
        max(0, contentHeight - viewportHeight * 0.55)
    }

    var estimatedLineHeight: CGFloat {
        CGFloat(fontSize * 1.48)
    }

    init(settings: AppSettings = .shared) {
        self.settings = settings
        self.scrollSpeed = Self.clamp(settings.teleprompterDefaultSpeed, min: Self.minSpeed, max: Self.maxSpeed)
        self.fontSize = Self.clamp(settings.teleprompterDefaultFontSize, min: Self.minFontSize, max: Self.maxFontSize)
        loadScript()
    }

    deinit {
        stopTimer()
        saveWorkItem?.cancel()
    }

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
        scrollOffset = max(0, min(max(maxScrollOffset, next), next))
    }

    func adjustFontSize(by delta: Double) {
        fontSize = Self.clamp(fontSize + delta, min: Self.minFontSize, max: Self.maxFontSize)
        settings.teleprompterDefaultFontSize = fontSize
    }

    func setSpeed(_ newSpeed: Double) {
        let clamped = Self.clamp(newSpeed, min: Self.minSpeed, max: Self.maxSpeed)
        scrollSpeed = clamped
        settings.teleprompterDefaultSpeed = clamped
    }

    func clearScript() {
        pause()
        scriptText = ""
        scrollOffset = 0
        contentHeight = 0
        saveScriptImmediately()
    }

    func stopForCollapse(popOutOpen: Bool) {
        if !popOutOpen {
            pause()
        }
    }

    func stopAll() {
        pause()
        saveScriptImmediately()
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
        if maxScrollOffset > 0 && next >= maxScrollOffset {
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

    private func loadScript() {
        guard fileManager.fileExists(atPath: scriptURL.path),
              let content = try? String(contentsOf: scriptURL, encoding: .utf8) else {
            return
        }
        scriptText = content
    }

    private func scheduleSave() {
        saveWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            self?.saveScriptImmediately()
        }
        saveWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: item)
    }

    private func saveScriptImmediately() {
        saveWorkItem?.cancel()
        saveWorkItem = nil
        try? fileManager.createDirectory(at: appSupportDirectory, withIntermediateDirectories: true)
        try? scriptText.write(to: scriptURL, atomically: true, encoding: .utf8)
    }

    private static func clamp(_ value: Double, min: Double, max: Double) -> Double {
        Swift.max(min, Swift.min(max, value))
    }
}
