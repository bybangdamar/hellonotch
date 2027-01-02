import AppKit
import Combine
import Foundation
import SwiftUI

/// Lightweight clock object observed ONLY by the seek bar so high-frequency ticks
/// never invalidate the entire MusicView or FullscreenLyricsView hierarchy.
@MainActor
final class MusicPlaybackClock: ObservableObject {
    @Published fileprivate(set) var elapsedTime: TimeInterval = 0
}

@MainActor
final class MusicStore: ObservableObject {
    @Published private(set) var currentTrack: NowPlayingTrack?
    @Published private(set) var fullArtwork: NSImage?
    @Published private(set) var miniArtwork: NSImage?
    @Published private(set) var albumAccentColor: Color?
    @Published private(set) var albumBackdropColors: [Color] = []
    @Published private(set) var adapterStatus: MediaAdapterStatus = .idle
    @Published private(set) var isCollapsedIndicatorPausedHidden: Bool = false
    @Published private(set) var lyricsState: LyricsLoadState = .idle
    @Published private(set) var activeLyricLineIndex: Int?
    @Published private(set) var cachedLyricsCount: Int = 0
    @Published private(set) var lyricTimeOffset: TimeInterval = 0.0
    @Published private(set) var lyricSpeedMultiplier: Double = 1.0
    @Published private(set) var isUsingManualLyricsOverride: Bool = false
    @Published private(set) var activeLyricsLRCLIBID: Int? = nil
    @Published private(set) var lyricsCandidates: [LyricsCandidate] = []
    @Published private(set) var isLoadingLyricsCandidates: Bool = false
    @Published private(set) var lyricsCandidatesError: String? = nil
    @Published private(set) var savedLyricsItems: [SavedLyricsSummary] = []
    @Published private(set) var isDisplayInactive: Bool = false

    static let syncOptions: [TimeInterval] = [-1.25, -1.00, -0.75, -0.50, -0.25, 0.00, 0.25, 0.50, 0.75, 1.00, 1.25]
    static let speedOptions: [Double] = [0.75, 0.80, 0.85, 0.90, 0.95, 1.00, 1.05, 1.10, 1.15, 1.20, 1.25]

    static func formatSync(_ value: TimeInterval) -> String {
        abs(value) < 0.001 ? "0.00s" : String(format: "%+.2fs", value)
    }

    static func formatSpeed(_ value: Double) -> String {
        String(format: "%.2f×", value)
    }

    static func syncedLyricPair(in lines: [LyricLine], activeIndex: Int?) -> (active: String, next: String?) {
        let activeText: String = {
            guard let activeIndex, lines.indices.contains(activeIndex) else { return "♪" }
            let text = lines[activeIndex].text
            return text.isEmpty ? "♪" : text
        }()
        let nextText: String? = {
            let startIdx = (activeIndex ?? -1) + 1
            guard startIdx < lines.count else { return nil }
            for idx in startIdx..<lines.count where !lines[idx].text.isEmpty {
                return lines[idx].text
            }
            return nil
        }()
        return (activeText, nextText)
    }

    let playbackClock = MusicPlaybackClock()

    var interpolatedElapsedTime: TimeInterval {
        playbackClock.elapsedTime
    }

    var effectiveLyricTime: TimeInterval {
        max(0, (playbackClock.elapsedTime * lyricSpeedMultiplier) + lyricTimeOffset)
    }

    private let settings: AppSettings
    private let service = MediaRemoteAdapterService()
    private let lyricsService = LyricsService()
    private let hdArtworkFetcher = MusicArtworkFetcher()
    private var visibleSourceIDs: Set<ObjectIdentifier> = []
    private var fullscreenLyricsSourceIDs: Set<ObjectIdentifier> = []
    private var uiTickTimer: Timer?
    private var currentTickInterval: TimeInterval?
    private var pausedHideWorkItem: DispatchWorkItem?
    private var lyricsFetchTask: Task<Void, Never>?
    private var hdArtworkFetchTask: Task<Void, Never>?
    private var fullArtworkEvictWorkItem: DispatchWorkItem?
    private var latestCompressedArtworkData: Data?
    private var rawStreamArtworkMaxDimension: Int = 0
    private var artworkSourceMaxDimension: Int = 0
    private var hdArtworkResolvedKey: String?
    private var lastTrackIdentityKey: String?
    private var activeLyricsCacheKey: String?
    private var resolvedLyricsCacheKey: String?
    private var lyricsCandidatesTrackKey: String?
    private var lyricsCandidatesTask: Task<Void, Never>?
    private var syncSaveWorkItem: DispatchWorkItem?
    private var workspaceObservers: [NSObjectProtocol] = []
    private var distributedObservers: [NSObjectProtocol] = []
    private var settingsCancellable: AnyCancellable?
    private var isSystemSleeping = false
    private var isScreenSleeping = false
    private var isScreenLocked = false
    private var isEngineRunning = false

    private let pausedAutoHideDelay: TimeInterval = 15.0

    var isFullscreenLyricsOpen: Bool {
        !fullscreenLyricsSourceIDs.isEmpty
    }

    var isFullMusicSurfaceVisible: Bool {
        !visibleSourceIDs.isEmpty || !fullscreenLyricsSourceIDs.isEmpty
    }

    var isInlineLyricsVisible: Bool {
        !visibleSourceIDs.isEmpty && settings.musicLyricsEnabled && settings.musicShowInlineLyrics
    }

    var isMiniNotchLyricsVisible: Bool {
        shouldShowCollapsedIndicator && settings.musicLyricsEnabled && settings.musicShowInlineLyrics
    }

    var isFullscreenLyricsVisibleAndEnabled: Bool {
        isFullscreenLyricsOpen && settings.musicLyricsEnabled && settings.musicFullscreenShowLyrics
    }

    var isAnyLyricsPresentationActive: Bool {
        settings.musicModuleEnabled && (isInlineLyricsVisible || isMiniNotchLyricsVisible || isFullscreenLyricsVisibleAndEnabled)
    }

    var shouldShowCollapsedIndicator: Bool {
        settings.musicModuleEnabled
            && settings.musicShowInCollapsedNotch
            && currentTrack != nil
            && !(settings.musicAutoHideWhenPaused && isCollapsedIndicatorPausedHidden)
    }

    init(settings: AppSettings) {
        self.settings = settings

        service.onStatusChange = { [weak self] status in
            self?.adapterStatus = status
        }

        service.onStreamEvent = { [weak self] event in
            self?.handleStreamEvent(event)
        }

        let wsCenter = NSWorkspace.shared.notificationCenter
        workspaceObservers.append(
            wsCenter.addObserver(
                forName: NSWorkspace.willSleepNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.handleSystemWillSleep()
                }
            }
        )
        workspaceObservers.append(
            wsCenter.addObserver(
                forName: NSWorkspace.didWakeNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.handleSystemDidWake()
                }
            }
        )
        workspaceObservers.append(
            wsCenter.addObserver(
                forName: NSWorkspace.screensDidSleepNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.isScreenSleeping = true
                    self.refreshDisplayActivityState()
                }
            }
        )
        workspaceObservers.append(
            wsCenter.addObserver(
                forName: NSWorkspace.screensDidWakeNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.isScreenSleeping = false
                    self.refreshDisplayActivityState()
                }
            }
        )

        let distCenter = DistributedNotificationCenter.default()
        distributedObservers.append(
            distCenter.addObserver(
                forName: Notification.Name("com.apple.screenIsLocked"),
                object: nil,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.isScreenLocked = true
                    self.refreshDisplayActivityState()
                }
            }
        )
        distributedObservers.append(
            distCenter.addObserver(
                forName: Notification.Name("com.apple.screenIsUnlocked"),
                object: nil,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.isScreenLocked = false
                    self.refreshDisplayActivityState()
                }
            }
        )

        settingsCancellable = settings.objectWillChange
            .debounce(for: .milliseconds(120), scheduler: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else { return }
                self.syncEngineLifecycle()
                self.syncPausedAutoHideState()
                self.syncLyricsLifecycle()
                self.syncHDArtworkFallback()
                self.syncUITickTimer()
            }

        syncEngineLifecycle()
        performLyricsCacheStartupMaintenance()
    }

    deinit {
        uiTickTimer?.invalidate()
        pausedHideWorkItem?.cancel()
        fullArtworkEvictWorkItem?.cancel()
        syncSaveWorkItem?.cancel()
        lyricsFetchTask?.cancel()
        lyricsCandidatesTask?.cancel()
        hdArtworkFetchTask?.cancel()
        let wsCenter = NSWorkspace.shared.notificationCenter
        for observer in workspaceObservers {
            wsCenter.removeObserver(observer)
        }
        let distCenter = DistributedNotificationCenter.default()
        for observer in distributedObservers {
            distCenter.removeObserver(observer)
        }
        service.stop()
    }

    // MARK: - Controls (Phase 2-ready)

    func togglePlayPause() {
        guard settings.musicModuleEnabled, let track = currentTrack else { return }
        let now = Date()
        let elapsedNow = track.interpolatedElapsedTime(at: now)
        let nextPlaying = !track.isPlaying

        currentTrack = NowPlayingTrack(
            title: track.title,
            artist: track.artist,
            album: track.album,
            bundleIdentifier: track.bundleIdentifier,
            duration: track.duration,
            elapsedTime: elapsedNow,
            timestamp: now,
            playbackRate: nextPlaying ? (track.playbackRate > 0 ? track.playbackRate : 1.0) : 0.0,
            isPlaying: nextPlaying,
            artworkData: track.artworkData
        )
        playbackClock.elapsedTime = elapsedNow
        syncPausedAutoHideState()
        syncUITickTimer()

        service.execute(.togglePlayPause)
    }

    func pauseIfPlaying() {
        guard settings.musicModuleEnabled, currentTrack?.isPlaying == true else { return }
        togglePlayPause()
    }

    func nextTrack() {
        guard settings.musicModuleEnabled else { return }
        service.execute(.nextTrack)
    }

    func previousTrack() {
        guard settings.musicModuleEnabled else { return }
        service.execute(.previousTrack)
    }

    func seek(to seconds: TimeInterval) {
        guard settings.musicModuleEnabled, let track = currentTrack else { return }
        let clamped: TimeInterval
        if track.duration > 0 {
            clamped = min(track.duration, max(0, seconds))
        } else {
            clamped = max(0, seconds)
        }

        let now = Date()
        currentTrack = NowPlayingTrack(
            title: track.title,
            artist: track.artist,
            album: track.album,
            bundleIdentifier: track.bundleIdentifier,
            duration: track.duration,
            elapsedTime: clamped,
            timestamp: now,
            playbackRate: track.playbackRate,
            isPlaying: track.isPlaying,
            artworkData: track.artworkData
        )
        playbackClock.elapsedTime = clamped
        updateActiveLyricLineIndex()

        service.execute(.seek(seconds: clamped))
    }

    // MARK: - Lyric Sync Offset & Speed Adjustments

    func adjustLyricOffset(by delta: TimeInterval) {
        let stepped = ((lyricTimeOffset + delta) * 4.0).rounded() / 4.0
        lyricTimeOffset = min(10.0, max(-10.0, stepped))
        updateActiveLyricLineIndex()
        schedulePersistLyricAdjustments()
    }

    func adjustLyricSpeed(by delta: Double) {
        let stepped = ((lyricSpeedMultiplier + delta) * 20.0).rounded() / 20.0
        lyricSpeedMultiplier = min(1.25, max(0.75, stepped))
        updateActiveLyricLineIndex()
        schedulePersistLyricAdjustments()
    }

    func resetLyricSync() {
        lyricTimeOffset = 0.0
        lyricSpeedMultiplier = 1.0
        updateActiveLyricLineIndex()
        schedulePersistLyricAdjustments()
    }

    private func schedulePersistLyricAdjustments() {
        guard let key = resolvedLyricsCacheKey else { return }
        let offset = lyricTimeOffset
        let speed = lyricSpeedMultiplier
        syncSaveWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            guard let self else { return }
            Task {
                await self.lyricsService.updateAdjustments(key: key, offset: offset, speed: speed)
            }
        }
        syncSaveWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.30, execute: workItem)
    }

    // MARK: - Manual Lyrics Selection & Override

    func loadLyricsCandidatesIfNeeded(force: Bool = false) {
        guard settings.musicModuleEnabled,
              settings.musicLyricsEnabled,
              let track = currentTrack else { return }

        let key = LyricsService.makeCacheKey(
            title: track.title,
            artist: track.artist,
            duration: track.duration
        )

        if !force, lyricsCandidatesTrackKey == key, !lyricsCandidates.isEmpty {
            return
        }
        if !force, lyricsCandidatesTrackKey == key, isLoadingLyricsCandidates, lyricsCandidatesTask != nil {
            return
        }

        lyricsCandidatesTask?.cancel()
        lyricsCandidatesTrackKey = key
        isLoadingLyricsCandidates = true
        lyricsCandidatesError = nil

        let title = track.title
        let artist = track.artist
        let duration = track.duration

        lyricsCandidatesTask = Task { [weak self] in
            guard let self else { return }
            do {
                let results = try await self.lyricsService.searchCandidates(
                    title: title,
                    artist: artist,
                    duration: duration
                )
                guard !Task.isCancelled, self.lyricsCandidatesTrackKey == key else { return }
                self.lyricsCandidates = results
                self.isLoadingLyricsCandidates = false
                self.lyricsCandidatesTask = nil
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled, self.lyricsCandidatesTrackKey == key else { return }
                self.lyricsCandidatesError = "Couldn't load candidates from LRCLIB."
                self.isLoadingLyricsCandidates = false
                self.lyricsCandidatesTask = nil
            }
        }
    }

    func selectManualLyricsCandidate(_ candidate: LyricsCandidate) {
        guard let track = currentTrack else { return }
        let key = LyricsService.makeCacheKey(
            title: track.title,
            artist: track.artist,
            duration: track.duration
        )

        lyricsFetchTask?.cancel()
        lyricsFetchTask = nil
        syncSaveWorkItem?.cancel()
        syncSaveWorkItem = nil

        let title = track.title
        let artist = track.artist
        let duration = track.duration

        // Show a brief reload animation in the lyrics view while persisting the override
        activeLyricsCacheKey = key
        resolvedLyricsCacheKey = key
        lyricsState = .loading
        activeLyricLineIndex = nil
        lyricTimeOffset = 0.0
        lyricSpeedMultiplier = 1.0
        isUsingManualLyricsOverride = true
        activeLyricsLRCLIBID = candidate.lrclibID

        Task { [weak self] in
            guard let self else { return }
            async let saveTask = self.lyricsService.saveOverride(
                title: title,
                artist: artist,
                duration: duration,
                candidate: candidate
            )
            try? await Task.sleep(for: .milliseconds(160))
            let (_, summaries) = await saveTask
            guard self.activeLyricsCacheKey == key,
                  self.isUsingManualLyricsOverride,
                  self.activeLyricsLRCLIBID == candidate.lrclibID else {
                self.savedLyricsItems = summaries
                self.cachedLyricsCount = summaries.count
                return
            }
            self.lyricsState = candidate.asLoadState
            self.savedLyricsItems = summaries
            self.cachedLyricsCount = summaries.count
            self.updateActiveLyricLineIndex()
        }
    }

    func resetLyricsToAuto() {
        guard let track = currentTrack else { return }
        let key = LyricsService.makeCacheKey(
            title: track.title,
            artist: track.artist,
            duration: track.duration
        )

        lyricsFetchTask?.cancel()
        lyricsFetchTask = nil
        syncSaveWorkItem?.cancel()
        syncSaveWorkItem = nil
        isUsingManualLyricsOverride = false
        activeLyricsLRCLIBID = nil
        resolvedLyricsCacheKey = nil
        activeLyricsCacheKey = nil
        activeLyricLineIndex = nil
        lyricsState = .loading
        lyricTimeOffset = 0.0
        lyricSpeedMultiplier = 1.0

        Task { [weak self] in
            guard let self else { return }
            async let removeTask = self.lyricsService.removeOverride(key: key)
            try? await Task.sleep(for: .milliseconds(160))
            let summaries = await removeTask
            self.savedLyricsItems = summaries
            self.cachedLyricsCount = summaries.count
            self.syncLyricsLifecycle()
        }
    }

    func refreshSavedLyricsList() {
        Task { [weak self] in
            guard let self else { return }
            let summaries = await self.lyricsService.listSavedLyrics()
            self.savedLyricsItems = summaries
            self.cachedLyricsCount = summaries.count
        }
    }

    func deleteSavedLyrics(key: String) {
        if resolvedLyricsCacheKey == key {
            lyricsFetchTask?.cancel()
            lyricsFetchTask = nil
            resolvedLyricsCacheKey = nil
            activeLyricsCacheKey = nil
            isUsingManualLyricsOverride = false
            activeLyricsLRCLIBID = nil
            lyricTimeOffset = 0.0
            lyricSpeedMultiplier = 1.0
            activeLyricLineIndex = nil
            if !settings.musicLyricsEnabled {
                lyricsState = .idle
            }
        }
        Task { [weak self] in
            guard let self else { return }
            let summaries = await self.lyricsService.removeSavedEntry(key: key)
            self.savedLyricsItems = summaries
            self.cachedLyricsCount = summaries.count
            if self.resolvedLyricsCacheKey == nil {
                self.syncLyricsLifecycle()
            }
        }
    }

    // MARK: - Lyrics Cache Management

    func reloadLyrics() {
        guard settings.musicModuleEnabled,
              settings.musicLyricsEnabled,
              let track = currentTrack else { return }

        let key = LyricsService.makeCacheKey(
            title: track.title,
            artist: track.artist,
            duration: track.duration
        )

        let preservedOverrideID = isUsingManualLyricsOverride ? activeLyricsLRCLIBID : nil
        let previousState = lyricsState
        let previousOffset = lyricTimeOffset
        let previousSpeed = lyricSpeedMultiplier

        lyricsFetchTask?.cancel()
        lyricsFetchTask = nil
        syncSaveWorkItem?.cancel()
        syncSaveWorkItem = nil
        activeLyricsCacheKey = key
        resolvedLyricsCacheKey = nil
        activeLyricLineIndex = nil
        lyricsState = .loading

        let title = track.title
        let artist = track.artist
        let duration = track.duration
        let cacheLimit = settings.musicLyricsCacheLimit

        if let overrideID = preservedOverrideID {
            isUsingManualLyricsOverride = true
            activeLyricsLRCLIBID = overrideID

            lyricsFetchTask = Task { [weak self] in
                guard let self else { return }
                do {
                    let result = try await self.lyricsService.reloadOverride(
                        title: title,
                        artist: artist,
                        duration: duration,
                        lrclibID: overrideID
                    )
                    guard !Task.isCancelled, self.activeLyricsCacheKey == key else { return }
                    if let result {
                        self.lyricsState = result.state
                        self.lyricTimeOffset = result.offset
                        self.lyricSpeedMultiplier = result.speed
                        self.isUsingManualLyricsOverride = true
                        self.activeLyricsLRCLIBID = result.lrclibID ?? overrideID
                    } else {
                        self.lyricsState = previousState
                        self.lyricTimeOffset = previousOffset
                        self.lyricSpeedMultiplier = previousSpeed
                    }
                    self.resolvedLyricsCacheKey = key
                    let summaries = await self.lyricsService.listSavedLyrics()
                    if !Task.isCancelled {
                        self.savedLyricsItems = summaries
                        self.cachedLyricsCount = summaries.count
                    }
                    self.lyricsFetchTask = nil
                    self.updateActiveLyricLineIndex()
                } catch is CancellationError {
                    return
                } catch {
                    guard !Task.isCancelled, self.activeLyricsCacheKey == key else { return }
                    // Keep the user's selected override on transient network failures
                    self.lyricsState = previousState
                    self.lyricTimeOffset = previousOffset
                    self.lyricSpeedMultiplier = previousSpeed
                    self.isUsingManualLyricsOverride = true
                    self.activeLyricsLRCLIBID = overrideID
                    self.resolvedLyricsCacheKey = key
                    self.lyricsFetchTask = nil
                    self.updateActiveLyricLineIndex()
                }
            }
            return
        }

        lyricTimeOffset = 0.0
        lyricSpeedMultiplier = 1.0
        isUsingManualLyricsOverride = false
        activeLyricsLRCLIBID = nil

        lyricsFetchTask = Task { [weak self] in
            guard let self else { return }
            _ = await self.lyricsService.removeCacheEntry(key: key)
            let summariesAfterRemove = await self.lyricsService.listSavedLyrics()
            guard !Task.isCancelled, self.activeLyricsCacheKey == key else { return }
            self.savedLyricsItems = summariesAfterRemove
            self.cachedLyricsCount = summariesAfterRemove.count

            do {
                let result = try await self.lyricsService.fetchAndCache(
                    title: title,
                    artist: artist,
                    duration: duration,
                    cacheLimit: cacheLimit
                )
                guard !Task.isCancelled, self.activeLyricsCacheKey == key else { return }
                self.lyricsState = result.state
                self.lyricTimeOffset = result.offset
                self.lyricSpeedMultiplier = result.speed
                self.isUsingManualLyricsOverride = result.isOverride
                self.activeLyricsLRCLIBID = result.lrclibID
                self.resolvedLyricsCacheKey = key
                let summaries = await self.lyricsService.listSavedLyrics()
                if !Task.isCancelled {
                    self.savedLyricsItems = summaries
                    self.cachedLyricsCount = summaries.count
                }
                self.lyricsFetchTask = nil
                self.updateActiveLyricLineIndex()
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled, self.activeLyricsCacheKey == key else { return }
                self.lyricsState = .notFound
                self.lyricsFetchTask = nil
            }
        }
    }

    func pruneLyricsCache(to limit: Int) {
        Task { [weak self] in
            guard let self else { return }
            _ = await self.lyricsService.pruneCache(to: limit)
            let summaries = await self.lyricsService.listSavedLyrics()
            self.savedLyricsItems = summaries
            self.cachedLyricsCount = summaries.count
        }
    }

    func clearLyricsCache() {
        lyricsFetchTask?.cancel()
        lyricsFetchTask = nil
        activeLyricsCacheKey = nil
        resolvedLyricsCacheKey = nil
        activeLyricLineIndex = nil
        lyricTimeOffset = 0.0
        lyricSpeedMultiplier = 1.0
        isUsingManualLyricsOverride = false
        activeLyricsLRCLIBID = nil
        if !settings.musicLyricsEnabled {
            lyricsState = .idle
        }
        Task { [weak self] in
            guard let self else { return }
            let count = await self.lyricsService.clearCache()
            self.cachedLyricsCount = count
            self.savedLyricsItems = []
            self.syncLyricsLifecycle()
        }
    }

    private func performLyricsCacheStartupMaintenance() {
        let limit = settings.musicLyricsCacheLimit
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(10))
            guard !Task.isCancelled, let self else { return }
            _ = await self.lyricsService.performStartupMaintenance(limit: limit)
            let summaries = await self.lyricsService.listSavedLyrics()
            guard !Task.isCancelled else { return }
            self.savedLyricsItems = summaries
            self.cachedLyricsCount = summaries.count
        }
    }

    // MARK: - Lifecycle

    func setMusicTabVisible(_ visible: Bool, sourceID: ObjectIdentifier) {
        if visible {
            visibleSourceIDs.insert(sourceID)
        } else {
            visibleSourceIDs.remove(sourceID)
        }
        syncEngineLifecycle()
        reconcileFullArtworkMemory()
        syncLyricsLifecycle()
        syncHDArtworkFallback()
        syncUITickTimer()
    }

    func setFullscreenLyricsVisible(_ visible: Bool, sourceID: ObjectIdentifier) {
        if visible {
            fullscreenLyricsSourceIDs.insert(sourceID)
        } else {
            fullscreenLyricsSourceIDs.remove(sourceID)
        }
        syncEngineLifecycle()
        reconcileFullArtworkMemory()
        syncLyricsLifecycle()
        syncHDArtworkFallback()
        syncUITickTimer()
    }

    private func reconcileFullArtworkMemory() {
        fullArtworkEvictWorkItem?.cancel()
        fullArtworkEvictWorkItem = nil

        if isFullMusicSurfaceVisible {
            if fullArtwork == nil, let data = latestCompressedArtworkData {
                fullArtwork = MusicArtworkProcessor.decodeFullImage(from: data)
            }
        } else {
            // Delay eviction slightly so Full Notch / Fullscreen fade-out never flashes a blank artwork.
            let item = DispatchWorkItem { [weak self] in
                MainActor.assumeIsolated {
                    guard let self, !self.isFullMusicSurfaceVisible else { return }
                    self.fullArtworkEvictWorkItem = nil
                    if self.fullArtwork != nil {
                        self.fullArtwork = nil
                    }
                    self.hdArtworkFetcher.clearCache()
                    self.hdArtworkResolvedKey = nil
                    self.artworkSourceMaxDimension = self.rawStreamArtworkMaxDimension
                }
            }
            fullArtworkEvictWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: item)
        }
    }

    func stopAll() {
        uiTickTimer?.invalidate()
        uiTickTimer = nil
        currentTickInterval = nil
        pausedHideWorkItem?.cancel()
        pausedHideWorkItem = nil
        fullArtworkEvictWorkItem?.cancel()
        fullArtworkEvictWorkItem = nil
        syncSaveWorkItem?.cancel()
        syncSaveWorkItem = nil
        lyricsFetchTask?.cancel()
        lyricsFetchTask = nil
        lyricsCandidatesTask?.cancel()
        lyricsCandidatesTask = nil
        lyricsCandidatesTrackKey = nil
        lyricsCandidates = []
        isLoadingLyricsCandidates = false
        lyricsCandidatesError = nil
        hdArtworkFetchTask?.cancel()
        hdArtworkFetchTask = nil
        hdArtworkFetcher.clearCache()
        hdArtworkResolvedKey = nil
        latestCompressedArtworkData = nil
        lastTrackIdentityKey = nil
        rawStreamArtworkMaxDimension = 0
        artworkSourceMaxDimension = 0
        activeLyricsCacheKey = nil
        resolvedLyricsCacheKey = nil
        isUsingManualLyricsOverride = false
        activeLyricsLRCLIBID = nil
        service.stop()
        isEngineRunning = false
        clearTrackState()
    }

    private func suspendEngine() {
        uiTickTimer?.invalidate()
        uiTickTimer = nil
        currentTickInterval = nil
        lyricsFetchTask?.cancel()
        lyricsFetchTask = nil
        hdArtworkFetchTask?.cancel()
        hdArtworkFetchTask = nil
        fullArtwork = nil
        hdArtworkFetcher.clearCache()
        hdArtworkResolvedKey = nil
        service.stop()
        isEngineRunning = false
        if !settings.musicShowInCollapsedNotch && !isFullMusicSurfaceVisible {
            clearTrackState()
        }
    }

    private func syncEngineLifecycle() {
        if !settings.musicModuleEnabled {
            if isEngineRunning || currentTrack != nil {
                stopAll()
            }
            return
        }

        let shouldRunEngine = !isDisplayInactive && (settings.musicShowInCollapsedNotch || isFullMusicSurfaceVisible)
        if shouldRunEngine {
            if !isEngineRunning {
                isEngineRunning = true
                service.start()
            }
        } else if isEngineRunning {
            suspendEngine()
        }
    }

    private func handleStreamEvent(_ event: MediaStreamEvent) {
        guard settings.musicModuleEnabled else { return }

        guard let track = event.track else {
            clearTrackState()
            return
        }

        let trackIdentityKey = "\(track.bundleIdentifier ?? "")|\(track.title)|\(track.artist)"
        let trackIdentityChanged = (trackIdentityKey != lastTrackIdentityKey)
        lastTrackIdentityKey = trackIdentityKey

        if trackIdentityChanged {
            lyricsCandidatesTask?.cancel()
            lyricsCandidatesTask = nil
            lyricsCandidatesTrackKey = nil
            lyricsCandidates = []
            isLoadingLyricsCandidates = false
            lyricsCandidatesError = nil
        }

        currentTrack = track
        playbackClock.elapsedTime = track.interpolatedElapsedTime()

        if event.artworkChanged {
            hdArtworkFetchTask?.cancel()
            hdArtworkFetchTask = nil
            hdArtworkResolvedKey = nil
            latestCompressedArtworkData = event.rawArtworkData
            miniArtwork = event.miniArtwork
            if isFullMusicSurfaceVisible, let data = event.rawArtworkData {
                fullArtwork = MusicArtworkProcessor.decodeFullImage(from: data)
            } else {
                fullArtwork = nil
            }
            albumAccentColor = event.dominantAccent
            albumBackdropColors = event.backdropColors
            rawStreamArtworkMaxDimension = event.originalMaxDimension
            artworkSourceMaxDimension = event.originalMaxDimension
        } else if trackIdentityChanged {
            // Track changed via diff without a new artwork payload: drop any previous track's
            // HD iTunes override so we don't keep showing Track A's HD cover on Track B.
            let hadHDOverride = (hdArtworkResolvedKey != nil)
            hdArtworkFetchTask?.cancel()
            hdArtworkFetchTask = nil
            hdArtworkResolvedKey = nil
            artworkSourceMaxDimension = rawStreamArtworkMaxDimension
            if hadHDOverride && rawStreamArtworkMaxDimension == 0 {
                latestCompressedArtworkData = nil
                fullArtwork = nil
                miniArtwork = nil
                albumAccentColor = nil
                albumBackdropColors = []
            }
        }

        syncPausedAutoHideState()
        syncLyricsLifecycle()
        syncHDArtworkFallback()
        updateActiveLyricLineIndex()
        syncUITickTimer()
    }

    private func syncHDArtworkFallback() {
        guard settings.musicModuleEnabled,
              settings.musicHDArtworkEnabled,
              isFullMusicSurfaceVisible,
              let track = currentTrack else {
            hdArtworkFetchTask?.cancel()
            hdArtworkFetchTask = nil
            if !settings.musicHDArtworkEnabled {
                hdArtworkFetcher.clearCache()
                hdArtworkResolvedKey = nil
            }
            return
        }

        guard artworkSourceMaxDimension < 400 else {
            return
        }

        let key = LyricsService.makeCacheKey(
            title: track.title,
            artist: track.artist,
            duration: track.duration
        )
        guard hdArtworkResolvedKey != key, hdArtworkFetchTask == nil else { return }

        let title = track.title
        let artist = track.artist
        let duration = track.duration

        hdArtworkFetchTask = Task { [weak self] in
            guard let self else { return }
            let fetched = await self.hdArtworkFetcher.fetchHDArtwork(
                title: title,
                artist: artist,
                duration: duration
            )
            guard !Task.isCancelled,
                  let current = self.currentTrack,
                  LyricsService.makeCacheKey(title: current.title, artist: current.artist, duration: current.duration) == key else {
                self.hdArtworkFetchTask = nil
                return
            }
            self.hdArtworkResolvedKey = key
            self.hdArtworkFetchTask = nil
            if let fetched {
                self.fullArtwork = fetched.fullImage
                self.miniArtwork = fetched.miniImage
                self.albumAccentColor = fetched.dominantAccent
                self.albumBackdropColors = fetched.backdropColors
                self.artworkSourceMaxDimension = fetched.originalMaxDimension
            }
        }
    }

    private func clearTrackState() {
        currentTrack = nil
        fullArtwork = nil
        miniArtwork = nil
        albumAccentColor = nil
        albumBackdropColors = []
        playbackClock.elapsedTime = 0
        pausedHideWorkItem?.cancel()
        pausedHideWorkItem = nil
        isCollapsedIndicatorPausedHidden = false
        lyricsFetchTask?.cancel()
        lyricsFetchTask = nil
        lyricsCandidatesTask?.cancel()
        lyricsCandidatesTask = nil
        lyricsCandidatesTrackKey = nil
        lyricsCandidates = []
        isLoadingLyricsCandidates = false
        lyricsCandidatesError = nil
        hdArtworkFetchTask?.cancel()
        hdArtworkFetchTask = nil
        hdArtworkResolvedKey = nil
        latestCompressedArtworkData = nil
        lastTrackIdentityKey = nil
        rawStreamArtworkMaxDimension = 0
        artworkSourceMaxDimension = 0
        activeLyricsCacheKey = nil
        resolvedLyricsCacheKey = nil
        isUsingManualLyricsOverride = false
        activeLyricsLRCLIBID = nil
        lyricsState = .idle
        activeLyricLineIndex = nil
        lyricTimeOffset = 0.0
        lyricSpeedMultiplier = 1.0
        syncUITickTimer()
    }

    private func syncLyricsLifecycle() {
        guard isAnyLyricsPresentationActive, let track = currentTrack else {
            lyricsFetchTask?.cancel()
            lyricsFetchTask = nil
            activeLyricsCacheKey = nil
            if currentTrack == nil || !settings.musicLyricsEnabled {
                resolvedLyricsCacheKey = nil
                lyricsState = .idle
                activeLyricLineIndex = nil
            }
            return
        }

        let key = LyricsService.makeCacheKey(
            title: track.title,
            artist: track.artist,
            duration: track.duration
        )

        if resolvedLyricsCacheKey == key {
            updateActiveLyricLineIndex()
            return
        }

        if activeLyricsCacheKey == key && lyricsFetchTask != nil {
            return
        }

        lyricsFetchTask?.cancel()
        activeLyricsCacheKey = key
        resolvedLyricsCacheKey = nil
        activeLyricLineIndex = nil

        let title = track.title
        let artist = track.artist
        let duration = track.duration
        let allowNetwork = settings.musicLyricsEnabled
        let cacheLimit = settings.musicLyricsCacheLimit

        lyricsFetchTask = Task { [weak self] in
            guard let self else { return }

            // 1. Always check local override & disk cache first (works completely offline)
            if let cached = await self.lyricsService.lookupCache(
                title: title,
                artist: artist,
                duration: duration
            ) {
                guard !Task.isCancelled, self.activeLyricsCacheKey == key else { return }
                self.lyricsState = cached.state
                self.lyricTimeOffset = cached.offset
                self.lyricSpeedMultiplier = cached.speed
                self.isUsingManualLyricsOverride = cached.isOverride
                self.activeLyricsLRCLIBID = cached.lrclibID
                self.resolvedLyricsCacheKey = key
                self.lyricsFetchTask = nil
                self.updateActiveLyricLineIndex()
                return
            }

            guard allowNetwork, !Task.isCancelled, self.activeLyricsCacheKey == key else {
                if self.activeLyricsCacheKey == key {
                    self.lyricsFetchTask = nil
                }
                return
            }

            // 2. Cache miss & user opted in & lyrics UI visible -> coalesce rapid track metadata diffs before querying LRCLIB
            //    Wait longer (1.2s) when duration == 0 so Chrome/Spotify can send the real track duration first.
            let coalesceMs = (duration <= 0) ? 1200 : 180
            self.lyricsState = .loading
            self.lyricTimeOffset = 0.0
            self.lyricSpeedMultiplier = 1.0
            self.isUsingManualLyricsOverride = false
            self.activeLyricsLRCLIBID = nil
            do {
                try await Task.sleep(for: .milliseconds(coalesceMs))
                guard !Task.isCancelled, self.activeLyricsCacheKey == key else { return }

                let result = try await self.lyricsService.fetchAndCache(
                    title: title,
                    artist: artist,
                    duration: duration,
                    cacheLimit: cacheLimit
                )
                guard !Task.isCancelled, self.activeLyricsCacheKey == key else { return }
                self.lyricsState = result.state
                self.lyricTimeOffset = result.offset
                self.lyricSpeedMultiplier = result.speed
                self.isUsingManualLyricsOverride = result.isOverride
                self.activeLyricsLRCLIBID = result.lrclibID
                self.resolvedLyricsCacheKey = key
                let summaries = await self.lyricsService.listSavedLyrics()
                if !Task.isCancelled {
                    self.savedLyricsItems = summaries
                    self.cachedLyricsCount = summaries.count
                }
                self.lyricsFetchTask = nil
                self.updateActiveLyricLineIndex()
            } catch is CancellationError {
                return
            } catch {
                // Do not persist or permanently lock transient network/offline errors so reopening after Wi-Fi reconnects works cleanly.
                guard !Task.isCancelled, self.activeLyricsCacheKey == key else { return }
                self.lyricsState = .notFound
                self.lyricsFetchTask = nil
            }
        }
    }

    private func updateActiveLyricLineIndex() {
        guard case .synced(let lines) = lyricsState else {
            if activeLyricLineIndex != nil {
                activeLyricLineIndex = nil
            }
            return
        }
        let nextIndex = LRCParser.activeLineIndex(in: lines, at: effectiveLyricTime)
        if activeLyricLineIndex != nextIndex {
            activeLyricLineIndex = nextIndex
        }
    }

    private func syncUITickTimer() {
        let anySurfaceVisible = !visibleSourceIDs.isEmpty || !fullscreenLyricsSourceIDs.isEmpty
        let shouldTick = settings.musicModuleEnabled
            && anySurfaceVisible
            && !isDisplayInactive
            && (currentTrack?.isPlaying == true)

        guard shouldTick else {
            uiTickTimer?.invalidate()
            uiTickTimer = nil
            currentTickInterval = nil
            return
        }

        let desiredInterval: TimeInterval = isAnyLyricsPresentationActive ? 0.25 : 0.50
        playbackClock.elapsedTime = currentTrack?.interpolatedElapsedTime() ?? 0
        updateActiveLyricLineIndex()

        if uiTickTimer != nil && currentTickInterval == desiredInterval {
            return
        }

        uiTickTimer?.invalidate()
        let timer = Timer(timeInterval: desiredInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let track = self.currentTrack else { return }
                self.playbackClock.elapsedTime = track.interpolatedElapsedTime()
                self.updateActiveLyricLineIndex()
            }
        }
        timer.tolerance = desiredInterval * 0.2
        RunLoop.main.add(timer, forMode: .common)
        uiTickTimer = timer
        currentTickInterval = desiredInterval
    }

    private func syncPausedAutoHideState() {
        guard let track = currentTrack else {
            pausedHideWorkItem?.cancel()
            pausedHideWorkItem = nil
            if isCollapsedIndicatorPausedHidden {
                isCollapsedIndicatorPausedHidden = false
            }
            return
        }

        if track.isPlaying || !settings.musicAutoHideWhenPaused {
            pausedHideWorkItem?.cancel()
            pausedHideWorkItem = nil
            if isCollapsedIndicatorPausedHidden {
                withAnimation(.easeInOut(duration: 0.25)) {
                    isCollapsedIndicatorPausedHidden = false
                }
            }
            return
        }

        guard !isCollapsedIndicatorPausedHidden, pausedHideWorkItem == nil else { return }
        let workItem = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self,
                      let current = self.currentTrack,
                      !current.isPlaying,
                      self.settings.musicAutoHideWhenPaused else {
                    return
                }
                self.pausedHideWorkItem = nil
                withAnimation(.easeInOut(duration: 0.25)) {
                    self.isCollapsedIndicatorPausedHidden = true
                }
            }
        }
        pausedHideWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + pausedAutoHideDelay, execute: workItem)
    }

    private func refreshDisplayActivityState() {
        let inactive = isSystemSleeping || isScreenSleeping || isScreenLocked
        if isDisplayInactive != inactive {
            isDisplayInactive = inactive
        }
        if !inactive, let track = currentTrack {
            playbackClock.elapsedTime = track.interpolatedElapsedTime()
            updateActiveLyricLineIndex()
        }
        syncEngineLifecycle()
        syncUITickTimer()
    }

    private func handleSystemWillSleep() {
        isSystemSleeping = true
        refreshDisplayActivityState()
    }

    private func handleSystemDidWake() {
        isSystemSleeping = false
        refreshDisplayActivityState()
        if settings.musicModuleEnabled {
            service.restartIfNeeded()
        }
        syncLyricsLifecycle()
    }
}
