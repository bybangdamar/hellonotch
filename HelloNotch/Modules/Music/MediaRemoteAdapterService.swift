import AppKit
import CryptoKit
import Darwin
import Foundation
import SwiftUI

nonisolated enum MediaRemoteCommand: Sendable {
    case togglePlayPause
    case nextTrack
    case previousTrack
    case seek(seconds: TimeInterval)

    var adapterArguments: [String] {
        switch self {
        case .togglePlayPause:
            return ["send", "2"]
        case .nextTrack:
            return ["send", "4"]
        case .previousTrack:
            return ["send", "5"]
        case .seek(let seconds):
            let micros = max(0, Int64((seconds * 1_000_000.0).rounded()))
            return ["seek", "\(micros)"]
        }
    }
}

nonisolated struct MediaStreamEvent: @unchecked Sendable {
    let track: NowPlayingTrack?
    let artworkChanged: Bool
    let miniArtwork: NSImage?
    let dominantAccent: Color?
    let backdropColors: [Color]
    let originalMaxDimension: Int
    let rawArtworkData: Data?
}

nonisolated final class MediaRemoteAdapterService: @unchecked Sendable {
    var onStatusChange: (@MainActor @Sendable (MediaAdapterStatus) -> Void)?
    var onStreamEvent: (@MainActor @Sendable (MediaStreamEvent) -> Void)?

    private let perlPath = "/usr/bin/perl"
    private let serialQueue = DispatchQueue(label: "id.hello.notch.music.adapter", qos: .userInitiated)
    private let commandQueue = DispatchQueue(label: "id.hello.notch.music.commands", qos: .userInteractive)
    private let processLock = NSLock()

    private let maxLineBufferBytes = 16 * 1024 * 1024
    private let maxBase64ArtworkBytes = 11_200_000

    private var activeStreamProcess: Process?
    private var activeStdoutPipe: Pipe?
    private var isStopping = false
    private var shouldBeStreaming = false
    private var pendingSeekSeconds: TimeInterval?
    private var isSeekDrainScheduled = false

    // Accessed only on `serialQueue`
    private var compatibilityResult: Bool?
    private var isCheckingCompatibility = false
    private var mergedPayload: [String: Any] = [:]
    private var lineBuffer = Data()
    private var cachedArtworkDigest: SHA256Digest?

    private struct BundlePaths {
        let scriptPath: String
        let frameworkPath: String
        let testClientPath: String?
    }

    private func resolveBundlePaths() -> BundlePaths? {
        let bundle = Bundle.main
        guard let scriptURL = bundle.url(forResource: "mediaremote-adapter", withExtension: "pl") else {
            return nil
        }
        guard let frameworksURL = bundle.privateFrameworksURL else {
            return nil
        }
        let frameworkURL = frameworksURL.appendingPathComponent("MediaRemoteAdapter.framework", isDirectory: true)
        let binaryURL = frameworkURL.appendingPathComponent("MediaRemoteAdapter")
        guard FileManager.default.fileExists(atPath: scriptURL.path),
              FileManager.default.fileExists(atPath: binaryURL.path) else {
            return nil
        }

        let testClientURL = bundle.bundleURL
            .appendingPathComponent("Contents/MacOS/MediaRemoteAdapterTestClient")
        let testClientPath = FileManager.default.isExecutableFile(atPath: testClientURL.path)
            ? testClientURL.path
            : nil

        return BundlePaths(
            scriptPath: scriptURL.path,
            frameworkPath: frameworkURL.path,
            testClientPath: testClientPath
        )
    }

    deinit {
        stop()
    }

    func start() {
        processLock.lock()
        isStopping = false
        shouldBeStreaming = true
        let alreadyRunning = activeStreamProcess?.isRunning == true
        processLock.unlock()

        if alreadyRunning {
            return
        }

        serialQueue.async { [weak self] in
            self?.ensureReadyAndStartStream()
        }
    }

    func restartIfNeeded() {
        processLock.lock()
        let desired = shouldBeStreaming && !isStopping
        let running = activeStreamProcess?.isRunning == true
        processLock.unlock()

        guard desired, !running else { return }
        serialQueue.async { [weak self] in
            self?.ensureReadyAndStartStream()
        }
    }

    func stop() {
        let processToStop: Process?
        let pipeToClose: Pipe?

        processLock.lock()
        isStopping = true
        shouldBeStreaming = false
        processToStop = activeStreamProcess
        pipeToClose = activeStdoutPipe
        activeStreamProcess = nil
        activeStdoutPipe = nil
        processLock.unlock()

        if let pipeToClose {
            pipeToClose.fileHandleForReading.readabilityHandler = nil
            try? pipeToClose.fileHandleForReading.close()
        }

        if let processToStop {
            processToStop.terminationHandler = nil
            let pid = processToStop.processIdentifier
            if processToStop.isRunning {
                processToStop.terminate()
                DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 0.25) {
                    if processToStop.isRunning && pid > 0 {
                        kill(pid, SIGKILL)
                    }
                }
            }
        }

        serialQueue.async { [weak self] in
            guard let self else { return }
            self.lineBuffer.removeAll(keepingCapacity: false)
            self.mergedPayload.removeAll(keepingCapacity: false)
            self.cachedArtworkDigest = nil
        }
    }

    func execute(_ command: MediaRemoteCommand) {
        guard let paths = resolveBundlePaths() else { return }

        if case .seek(let seconds) = command {
            processLock.lock()
            pendingSeekSeconds = seconds
            let shouldSchedule = !isSeekDrainScheduled
            if shouldSchedule {
                isSeekDrainScheduled = true
            }
            processLock.unlock()

            guard shouldSchedule else { return }
            serialQueue.async { [weak self] in
                guard let self, self.compatibilityResult == true else {
                    self?.clearPendingSeek()
                    return
                }
                self.commandQueue.async { [weak self] in
                    self?.drainPendingSeek(paths: paths)
                }
            }
            return
        }

        serialQueue.async { [weak self] in
            guard let self, self.compatibilityResult == true else { return }
            self.commandQueue.async { [weak self] in
                self?.runOneShotCommand(command.adapterArguments, paths: paths)
            }
        }
    }

    private func clearPendingSeek() {
        processLock.lock()
        pendingSeekSeconds = nil
        isSeekDrainScheduled = false
        processLock.unlock()
    }

    private func drainPendingSeek(paths: BundlePaths) {
        while true {
            processLock.lock()
            guard let target = pendingSeekSeconds else {
                isSeekDrainScheduled = false
                processLock.unlock()
                return
            }
            pendingSeekSeconds = nil
            processLock.unlock()

            runOneShotCommand(MediaRemoteCommand.seek(seconds: target).adapterArguments, paths: paths)
        }
    }

    // MARK: - Compatibility Test & Stream Launch (serialQueue)

    private func ensureReadyAndStartStream() {
        guard isStillDesired() else { return }

        if let result = compatibilityResult {
            if result {
                emitStatus(.ready)
                launchStreamProcessIfNeeded()
            } else {
                emitStatus(.unavailable)
            }
            return
        }

        guard !isCheckingCompatibility else { return }

        guard let paths = resolveBundlePaths(),
              FileManager.default.isExecutableFile(atPath: perlPath) else {
            compatibilityResult = false
            emitStatus(.unavailable)
            return
        }

        isCheckingCompatibility = true
        emitStatus(.checking)

        let testOK = runCompatibilityTest(paths: paths)
        isCheckingCompatibility = false
        compatibilityResult = testOK

        guard testOK else {
            emitStatus(.unavailable)
            return
        }

        emitStatus(.ready)
        if isStillDesired() {
            launchStreamProcessIfNeeded()
        }
    }

    private func runCompatibilityTest(paths: BundlePaths) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: perlPath)
        process.arguments = [paths.scriptPath, paths.frameworkPath, "test"]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice

        var env = ProcessInfo.processInfo.environment
        if let testClientPath = paths.testClientPath {
            env["MEDIAREMOTEADAPTER_TEST_CLIENT_PATH"] = testClientPath
        }
        process.environment = env

        let exitSemaphore = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in
            exitSemaphore.signal()
        }

        do {
            try process.run()
        } catch {
            process.terminationHandler = nil
            return false
        }

        let waitResult = exitSemaphore.wait(timeout: .now() + 5.0)
        if waitResult == .timedOut {
            let pid = process.processIdentifier
            if process.isRunning {
                process.terminate()
                DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 0.25) {
                    if process.isRunning && pid > 0 {
                        kill(pid, SIGKILL)
                    }
                }
            }
            process.terminationHandler = nil
            return false
        }

        process.terminationHandler = nil
        return process.terminationStatus == 0
    }

    private func launchStreamProcessIfNeeded() {
        processLock.lock()
        let alreadyRunning = activeStreamProcess?.isRunning == true
        let stopRequested = isStopping || !shouldBeStreaming
        processLock.unlock()

        guard !alreadyRunning, !stopRequested, let paths = resolveBundlePaths() else { return }

        lineBuffer.removeAll(keepingCapacity: false)
        mergedPayload.removeAll(keepingCapacity: false)
        cachedArtworkDigest = nil

        let process = Process()
        let stdoutPipe = Pipe()
        process.executableURL = URL(fileURLWithPath: perlPath)
        process.arguments = [paths.scriptPath, paths.frameworkPath, "stream", "--micros"]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = stdoutPipe
        process.standardError = FileHandle.nullDevice

        let readHandle = stdoutPipe.fileHandleForReading
        readHandle.readabilityHandler = { [weak self] handle in
            let chunk = handle.availableData
            guard !chunk.isEmpty else {
                handle.readabilityHandler = nil
                return
            }
            self?.serialQueue.async { [weak self] in
                self?.appendStreamChunk(chunk)
            }
        }

        process.terminationHandler = { [weak self] terminated in
            guard let self else { return }
            stdoutPipe.fileHandleForReading.readabilityHandler = nil
            try? stdoutPipe.fileHandleForReading.close()

            self.processLock.lock()
            let wasActive = (self.activeStreamProcess === terminated)
            if wasActive {
                self.activeStreamProcess = nil
                self.activeStdoutPipe = nil
            }
            self.processLock.unlock()
        }

        do {
            try process.run()
        } catch {
            readHandle.readabilityHandler = nil
            try? readHandle.close()
            process.terminationHandler = nil
            emitStatus(.unavailable)
            return
        }

        processLock.lock()
        if isStopping || !shouldBeStreaming {
            processLock.unlock()
            readHandle.readabilityHandler = nil
            try? readHandle.close()
            process.terminationHandler = nil
            if process.isRunning {
                process.terminate()
            }
            return
        }
        activeStreamProcess = process
        activeStdoutPipe = stdoutPipe
        processLock.unlock()
    }

    private func runOneShotCommand(_ commandArgs: [String], paths: BundlePaths) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: perlPath)
        process.arguments = [paths.scriptPath, paths.frameworkPath] + commandArgs
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice

        let watchdog = DispatchWorkItem { [weak process] in
            guard let process, process.isRunning else { return }
            let pid = process.processIdentifier
            process.terminate()
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 0.25) {
                if process.isRunning && pid > 0 {
                    kill(pid, SIGKILL)
                }
            }
        }

        do {
            try process.run()
        } catch {
            return
        }

        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 3.0, execute: watchdog)
        process.waitUntilExit()
        watchdog.cancel()
    }

    // MARK: - NDJSON Parsing & Diff Merging (serialQueue)

    private func appendStreamChunk(_ chunk: Data) {
        guard isStillDesired() else { return }
        lineBuffer.append(chunk)

        if lineBuffer.count > maxLineBufferBytes {
            lineBuffer.removeAll(keepingCapacity: false)
            return
        }

        let newlineByte: UInt8 = 0x0A
        while let newlineIndex = lineBuffer.firstIndex(of: newlineByte) {
            let lineData = lineBuffer.subdata(in: lineBuffer.startIndex..<newlineIndex)
            lineBuffer.removeSubrange(lineBuffer.startIndex...newlineIndex)
            if !lineData.isEmpty {
                handleJSONLine(lineData)
            }
        }
    }

    private func handleJSONLine(_ lineData: Data) {
        autoreleasepool {
            guard let object = try? JSONSerialization.jsonObject(with: lineData, options: []),
                  let dict = object as? [String: Any],
                  (dict["type"] as? String) == "data" else {
                return
            }

            let isDiff = (dict["diff"] as? Bool) ?? false
            var incomingArtworkValue: Any?
            var artworkFieldPresent = false

            if !isDiff {
                guard let payload = dict["payload"] as? [String: Any], !payload.isEmpty else {
                    clearStateAndEmitEmpty()
                    return
                }

                let rawTitle = (payload["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                guard !rawTitle.isEmpty else {
                    clearStateAndEmitEmpty()
                    return
                }

                artworkFieldPresent = true
                incomingArtworkValue = payload["artworkData"]

                var replaced: [String: Any] = [:]
                replaced.reserveCapacity(payload.count)
                for (key, value) in payload where key != "artworkData" && !(value is NSNull) {
                    replaced[key] = value
                }
                mergedPayload = replaced
            } else {
                guard let payload = dict["payload"] as? [String: Any], !payload.isEmpty else {
                    return
                }

                if payload.keys.contains("artworkData") {
                    artworkFieldPresent = true
                    incomingArtworkValue = payload["artworkData"]
                }

                let wasPlaying = Self.boolValue(mergedPayload["playing"])
                let prevElapsed = Self.doubleValue(mergedPayload["elapsedTimeMicros"]).map { $0 / 1_000_000.0 }
                    ?? Self.doubleValue(mergedPayload["elapsedTime"])
                    ?? 0
                let prevTimestamp = Self.doubleValue(mergedPayload["timestampEpochMicros"]).map { Date(timeIntervalSince1970: $0 / 1_000_000.0) }
                    ?? Date()
                let prevRate = Self.doubleValue(mergedPayload["playbackRate"]) ?? (wasPlaying ? 1.0 : 0.0)
                let prevDuration = Self.doubleValue(mergedPayload["durationMicros"]).map { $0 / 1_000_000.0 }
                    ?? Self.doubleValue(mergedPayload["duration"])
                    ?? 0

                for (key, value) in payload where key != "artworkData" {
                    if value is NSNull {
                        mergedPayload.removeValue(forKey: key)
                    } else {
                        mergedPayload[key] = value
                    }
                }

                let playingChanged = payload.keys.contains("playing")
                let elapsedUpdated = payload.keys.contains("elapsedTimeMicros") || payload.keys.contains("elapsedTime")
                if playingChanged && !elapsedUpdated {
                    let now = Date()
                    let effectiveRate = wasPlaying ? (prevRate > 0 ? prevRate : 1.0) : 0.0
                    var computed = prevElapsed + (wasPlaying ? max(0, now.timeIntervalSince(prevTimestamp)) * effectiveRate : 0.0)
                    if prevDuration > 0 {
                        computed = min(prevDuration, max(0, computed))
                    } else {
                        computed = max(0, computed)
                    }
                    mergedPayload["elapsedTimeMicros"] = floor(computed * 1_000_000.0)
                    mergedPayload["timestampEpochMicros"] = floor(now.timeIntervalSince1970 * 1_000_000.0)
                }
            }

            let title = (mergedPayload["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !title.isEmpty else {
                clearStateAndEmitEmpty()
                return
            }

            let artist = (mergedPayload["artist"] as? String) ?? ""
            let album = (mergedPayload["album"] as? String) ?? ""

            let parentBundleID = (mergedPayload["parentApplicationBundleIdentifier"] as? String)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let directBundleID = (mergedPayload["bundleIdentifier"] as? String)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let resolvedBundleID: String? = (parentBundleID?.isEmpty == false)
                ? parentBundleID
                : ((directBundleID?.isEmpty == false) ? directBundleID : nil)

            let duration = Self.doubleValue(mergedPayload["durationMicros"]).map { $0 / 1_000_000.0 }
                ?? Self.doubleValue(mergedPayload["duration"])
                ?? 0
            let elapsed = Self.doubleValue(mergedPayload["elapsedTimeMicros"]).map { $0 / 1_000_000.0 }
                ?? Self.doubleValue(mergedPayload["elapsedTime"])
                ?? 0
            let timestamp: Date
            if let tsMicros = Self.doubleValue(mergedPayload["timestampEpochMicros"]), tsMicros > 0 {
                timestamp = Date(timeIntervalSince1970: tsMicros / 1_000_000.0)
            } else {
                timestamp = Date()
            }

            let isPlaying = Self.boolValue(mergedPayload["playing"])
            let playbackRate = Self.doubleValue(mergedPayload["playbackRate"]) ?? (isPlaying ? 1.0 : 0.0)

            var artworkChanged = false
            var emittedMiniArtwork: NSImage?
            var emittedAccent: Color?
            var emittedBackdrop: [Color] = []
            var emittedMaxDim = 0
            var emittedRawData: Data?

            if artworkFieldPresent {
                if let base64 = incomingArtworkValue as? String,
                   !base64.isEmpty,
                   base64.utf8.count <= maxBase64ArtworkBytes {
                    var hasher = SHA256()
                    var mutableBase64 = base64
                    mutableBase64.withUTF8 { utf8 in
                        hasher.update(bufferPointer: UnsafeRawBufferPointer(utf8))
                    }
                    let digest = hasher.finalize()
                    if digest != cachedArtworkDigest {
                        artworkChanged = true
                        cachedArtworkDigest = digest
                        if let decodedData = Data(base64Encoded: base64, options: .ignoreUnknownCharacters),
                           decodedData.count <= MusicArtworkProcessor.maxRawArtworkBytes {
                            if let mini = MusicArtworkProcessor.decodeMiniOnly(from: decodedData) {
                                emittedMiniArtwork = mini.miniImage
                                emittedAccent = mini.dominantAccent
                                emittedBackdrop = mini.backdropColors
                                emittedMaxDim = mini.originalMaxDimension
                                if decodedData.count <= 2 * 1024 * 1024 {
                                    emittedRawData = decodedData
                                }
                            }
                        }
                    }
                } else if cachedArtworkDigest != nil {
                    artworkChanged = true
                    cachedArtworkDigest = nil
                }
            }

            let track = NowPlayingTrack(
                title: title,
                artist: artist,
                album: album,
                bundleIdentifier: resolvedBundleID,
                duration: max(0, duration),
                elapsedTime: max(0, elapsed),
                timestamp: timestamp,
                playbackRate: playbackRate,
                isPlaying: isPlaying,
                artworkData: nil
            )

            emitStreamEvent(
                MediaStreamEvent(
                    track: track,
                    artworkChanged: artworkChanged,
                    miniArtwork: emittedMiniArtwork,
                    dominantAccent: emittedAccent,
                    backdropColors: emittedBackdrop,
                    originalMaxDimension: emittedMaxDim,
                    rawArtworkData: emittedRawData
                )
            )
        }
    }

    private func clearStateAndEmitEmpty() {
        let hadArtwork = cachedArtworkDigest != nil
        mergedPayload.removeAll(keepingCapacity: false)
        cachedArtworkDigest = nil
        emitStreamEvent(
            MediaStreamEvent(
                track: nil,
                artworkChanged: hadArtwork || true,
                miniArtwork: nil,
                dominantAccent: nil,
                backdropColors: [],
                originalMaxDimension: 0,
                rawArtworkData: nil
            )
        )
    }

    private func isStillDesired() -> Bool {
        processLock.lock()
        defer { processLock.unlock() }
        return shouldBeStreaming && !isStopping
    }

    private func emitStatus(_ status: MediaAdapterStatus) {
        let handler = onStatusChange
        DispatchQueue.main.async {
            handler?(status)
        }
    }

    private func emitStreamEvent(_ event: MediaStreamEvent) {
        let handler = onStreamEvent
        DispatchQueue.main.async {
            handler?(event)
        }
    }

    private static func doubleValue(_ raw: Any?) -> Double? {
        if let double = raw as? Double {
            return double.isFinite ? double : nil
        }
        if let number = raw as? NSNumber {
            let value = number.doubleValue
            return value.isFinite ? value : nil
        }
        if let string = raw as? String, let value = Double(string), value.isFinite {
            return value
        }
        return nil
    }

    private static func boolValue(_ raw: Any?) -> Bool {
        if let bool = raw as? Bool {
            return bool
        }
        if let number = raw as? NSNumber {
            return number.boolValue
        }
        return false
    }
}
