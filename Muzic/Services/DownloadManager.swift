import Foundation
import AVFoundation
import Observation
import SwiftData

@MainActor
@Observable
final class DownloadManager {
    static let shared = DownloadManager()

    private(set) var statesByVideoID: [String: DownloadState] = [:]

    @ObservationIgnored private var activeTasksByVideoID: [String: URLSessionDownloadTask] = [:]
    @ObservationIgnored private var pendingTrackByTaskID: [Int: (track: OnlineTrack, retryCount: Int)] = [:]
    @ObservationIgnored private var pendingResolveTasks: [String: Task<Void, Never>] = [:]
    @ObservationIgnored private var attachedContext: ModelContext?
    @ObservationIgnored private var onDownloadCompleteToast: ((String) -> Void)?
    @ObservationIgnored private let delegateBridge = DownloadSessionBridge()
    @ObservationIgnored private var urlSession: URLSession!

    private init() {
        FileImportService.ensureMusicDirectoryExists()

        let config = URLSessionConfiguration.default
        config.waitsForConnectivity = true
        config.httpMaximumConnectionsPerHost = 3
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 600

        self.urlSession = URLSession(configuration: config, delegate: delegateBridge, delegateQueue: nil)

        delegateBridge.onProgress = { [weak self] taskID, progress in
            Task { @MainActor [weak self] in
                self?.handleProgress(taskID: taskID, progress: progress)
            }
        }

        delegateBridge.onFinishedMovingFile = { [weak self] taskID, savedFileURL, httpStatusCode in
            Task { @MainActor [weak self] in
                await self?.handleCompletedMove(taskID: taskID, savedFileURL: savedFileURL, httpStatusCode: httpStatusCode)
            }
        }

        delegateBridge.onError = { [weak self] taskID, error in
            Task { @MainActor [weak self] in
                await self?.handleTaskError(taskID: taskID, error: error)
            }
        }
    }

    func attach(context: ModelContext, onToast: @escaping (String) -> Void) {
        attachedContext = context
        onDownloadCompleteToast = onToast
    }

    func state(for videoID: String) -> DownloadState {
        statesByVideoID[videoID] ?? .idle
    }

    var activeDownloadCount: Int {
        statesByVideoID.values.filter(\.isActive).count
    }

    func startDownload(track: OnlineTrack, context: ModelContext? = nil) {
        if attachedContext == nil, let context {
            attachedContext = context
        }
        let modelContext = context ?? attachedContext
        if let modelContext, isAlreadyDownloaded(videoID: track.videoID, context: modelContext) {
            statesByVideoID[track.videoID] = .completed
            onDownloadCompleteToast?("\"\(track.title)\" đã có sẵn trong Thư viện.")
            return
        }

        if let currentState = statesByVideoID[track.videoID], currentState.isActive {
            return
        }

        statesByVideoID[track.videoID] = .resolving
        launchStreamDownload(for: track, forceRefresh: false, retryCount: 0)
    }

    func cancelDownload(videoID: String) {
        pendingResolveTasks[videoID]?.cancel()
        pendingResolveTasks.removeValue(forKey: videoID)

        if let task = activeTasksByVideoID.removeValue(forKey: videoID) {
            pendingTrackByTaskID.removeValue(forKey: task.taskIdentifier)
            task.cancel()
        }

        statesByVideoID[videoID] = .idle
        onDownloadCompleteToast?("Đã hủy tải xuống.")
    }

    func resetState(for videoID: String?) {
        guard let videoID, !videoID.isEmpty else { return }
        if let current = statesByVideoID[videoID], !current.isActive {
            statesByVideoID.removeValue(forKey: videoID)
        }
    }

    func isAlreadyDownloaded(videoID: String, context: ModelContext) -> Bool {
        let targetVideoID: String? = videoID
        let descriptor = FetchDescriptor<Song>(
            predicate: #Predicate<Song> { $0.youtubeVideoID == targetVideoID }
        )
        guard let matched = try? context.fetch(descriptor).first else {
            return false
        }
        return matched.fileExists
    }

    // MARK: - Internal Download Pipeline

    private func launchStreamDownload(for track: OnlineTrack, forceRefresh: Bool, retryCount: Int) {
        pendingResolveTasks[track.videoID]?.cancel()
        pendingResolveTasks[track.videoID] = Task { [weak self] in
            guard let self else { return }
            do {
                let resolved = try await YouTubeMusicService.shared.resolveAudioStream(
                    videoID: track.videoID,
                    forceRefresh: forceRefresh
                )
                guard !Task.isCancelled else { return }

                var request = URLRequest(url: resolved.url)
                request.setValue(
                    "Mozilla/5.0 (iPhone; CPU iPhone OS 17_4 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.4 Mobile/15E148 Safari/604.1",
                    forHTTPHeaderField: "User-Agent"
                )

                let sanitizedBase = FileImportService.sanitizePathComponent(track.title)
                let preferredName = "\(sanitizedBase).m4a"
                delegateBridge.registerPreferredFileName(preferredName, forTempKey: track.videoID)

                let task = urlSession.downloadTask(with: request)
                task.taskDescription = track.videoID
                pendingTrackByTaskID[task.taskIdentifier] = (track, retryCount)
                activeTasksByVideoID[track.videoID] = task
                statesByVideoID[track.videoID] = .downloading(progress: 0.05)
                task.resume()
            } catch {
                guard !Task.isCancelled else { return }
                statesByVideoID[track.videoID] = .failed(message: error.localizedDescription)
                onDownloadCompleteToast?("Không thể tải \"\(track.title)\": \(error.localizedDescription)")
            }
            pendingResolveTasks.removeValue(forKey: track.videoID)
        }
    }

    private func handleProgress(taskID: Int, progress: Double) {
        guard let info = pendingTrackByTaskID[taskID] else { return }
        statesByVideoID[info.track.videoID] = .downloading(progress: progress)
    }

    private func handleCompletedMove(taskID: Int, savedFileURL: URL?, httpStatusCode: Int?) async {
        guard let info = pendingTrackByTaskID.removeValue(forKey: taskID) else { return }
        let track = info.track
        activeTasksByVideoID.removeValue(forKey: track.videoID)

        // Retry once with a fresh stream URL on HTTP 403 / 410 expiration
        if let status = httpStatusCode, !(200...299).contains(status) {
            if let savedFileURL {
                try? FileManager.default.removeItem(at: savedFileURL)
            }
            if info.retryCount < 1 {
                await YouTubeMusicService.shared.invalidateStreamCache(for: track.videoID)
                statesByVideoID[track.videoID] = .resolving
                launchStreamDownload(for: track, forceRefresh: true, retryCount: info.retryCount + 1)
                return
            }
            statesByVideoID[track.videoID] = .failed(message: "Máy chủ trả về lỗi HTTP \(status)")
            onDownloadCompleteToast?("Lỗi tải \"\(track.title)\" (HTTP \(status)).")
            return
        }

        guard let destinationURL = savedFileURL else {
            statesByVideoID[track.videoID] = .failed(message: "Không thể lưu tệp âm thanh.")
            return
        }

        statesByVideoID[track.videoID] = .saving

        do {
            let fileSize = (try? destinationURL.resourceValues(forKeys: [.fileSizeKey]).fileSize).map { Int64($0) } ?? 0
            guard fileSize > 8_192 else {
                try? FileManager.default.removeItem(at: destinationURL)
                throw YouTubeMusicError.invalidResponse
            }

            let hash = try await Task.detached(priority: .utility) {
                try FileImportService.computeSHA256(for: destinationURL)
            }.value

            // Probe exact duration from downloaded `.m4a` file
            let asset = AVURLAsset(url: destinationURL)
            var duration = track.duration
            if let loadedDuration = try? await asset.load(.duration),
               loadedDuration.isNumeric && loadedDuration.seconds.isFinite && loadedDuration.seconds > 1 {
                duration = loadedDuration.seconds
            }

            // Download high-resolution thumbnail and save into internal artwork storage
            var savedArtworkFileName: String?
            var optimizedArtworkData: Data?
            var colorPair = MuzicTheme.fallbackHexPair(for: track.videoID)

            if let thumbData = await downloadBestThumbnailData(for: track) {
                let fileName = "yt_\(track.videoID).jpg"
                if let optimized = ArtworkCache.saveInternalArtwork(thumbData, fileName: fileName) {
                    savedArtworkFileName = fileName
                    optimizedArtworkData = optimized
                    if let extracted = ColorExtractor.extractColors(from: optimized) {
                        colorPair = extracted
                    }
                }
            }

            let relativePath = FileImportService.computeRelativePathFromDocuments(for: destinationURL)
            let song = Song(
                title: track.title,
                artist: track.artist,
                album: "Tải về từ YouTube",
                duration: duration,
                relativePath: relativePath,
                folderPath: FileImportService.downloadsFolderRelativePath,
                fileName: destinationURL.lastPathComponent,
                fileExtension: destinationURL.pathExtension.lowercased(),
                fileSize: fileSize,
                contentHash: hash,
                youtubeVideoID: track.videoID,
                artworkFileName: savedArtworkFileName,
                artworkData: optimizedArtworkData,
                dominantColorHex: colorPair.0,
                secondaryColorHex: colorPair.1
            )

            if let context = attachedContext {
                // Guard against race-condition duplicates by videoID or contentHash
                let targetID: String? = track.videoID
                let existingByIDDescriptor = FetchDescriptor<Song>(
                    predicate: #Predicate<Song> { $0.youtubeVideoID == targetID }
                )
                if let existing = try? context.fetch(existingByIDDescriptor).first {
                    if existing.fileExists {
                        try? FileManager.default.removeItem(at: destinationURL)
                        statesByVideoID[track.videoID] = .completed
                        AudioPlayerManager.shared.upgradeOnlineTrackToLocal(existing)
                        return
                    } else {
                        context.delete(existing)
                    }
                }

                let existingByHashDescriptor = FetchDescriptor<Song>(
                    predicate: #Predicate<Song> { $0.contentHash == hash }
                )
                if let existingHashMatch = try? context.fetch(existingByHashDescriptor).first, existingHashMatch.fileExists {
                    existingHashMatch.youtubeVideoID = track.videoID
                    existingHashMatch.title = track.title
                    existingHashMatch.artist = track.artist
                    if let savedArtworkFileName {
                        existingHashMatch.artworkFileName = savedArtworkFileName
                    }
                    if let optimizedArtworkData {
                        existingHashMatch.artworkData = optimizedArtworkData
                        existingHashMatch.artworkVersion += 1
                    }
                    existingHashMatch.dominantColorHex = colorPair.0
                    existingHashMatch.secondaryColorHex = colorPair.1
                    existingHashMatch.rebuildSearchIndex()
                    try? context.save()
                    if existingHashMatch.fileURL.standardizedFileURL != destinationURL.standardizedFileURL {
                        try? FileManager.default.removeItem(at: destinationURL)
                    }
                    statesByVideoID[track.videoID] = .completed
                    AudioPlayerManager.shared.upgradeOnlineTrackToLocal(existingHashMatch)
                    onDownloadCompleteToast?("Đã tải xong \"\(track.title)\" để nghe Offline.")
                    return
                }

                context.insert(song)
                try? context.save()
                AudioPlayerManager.shared.upgradeOnlineTrackToLocal(song)
            }

            statesByVideoID[track.videoID] = .completed
            onDownloadCompleteToast?("Đã tải xong \"\(track.title)\" để nghe Offline.")
        } catch {
            try? FileManager.default.removeItem(at: destinationURL)
            statesByVideoID[track.videoID] = .failed(message: error.localizedDescription)
            onDownloadCompleteToast?("Lỗi lưu bài hát: \(error.localizedDescription)")
        }
    }

    private func handleTaskError(taskID: Int, error: Error) async {
        guard let info = pendingTrackByTaskID.removeValue(forKey: taskID) else { return }
        let track = info.track
        activeTasksByVideoID.removeValue(forKey: track.videoID)

        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled {
            statesByVideoID[track.videoID] = .idle
            return
        }

        if info.retryCount < 1 {
            await YouTubeMusicService.shared.invalidateStreamCache(for: track.videoID)
            statesByVideoID[track.videoID] = .resolving
            launchStreamDownload(for: track, forceRefresh: true, retryCount: info.retryCount + 1)
            return
        }

        statesByVideoID[track.videoID] = .failed(message: error.localizedDescription)
        onDownloadCompleteToast?("Tải thất bại \"\(track.title)\": \(error.localizedDescription)")
    }

    private func downloadBestThumbnailData(for track: OnlineTrack) async -> Data? {
        let candidateURLs: [URL] = [
            URL(string: "https://i.ytimg.com/vi/\(track.videoID)/maxresdefault.jpg"),
            track.thumbnailURL,
            URL(string: "https://i.ytimg.com/vi/\(track.videoID)/hqdefault.jpg")
        ].compactMap { $0 }

        for url in candidateURLs {
            if let (data, response) = try? await URLSession.shared.data(from: url),
               let http = response as? HTTPURLResponse,
               (200...299).contains(http.statusCode),
               data.count > 2_048 {
                return data
            }
        }
        return nil
    }
}

/// Thread-safe URLSessionDownloadDelegate bridge that synchronously relocates finished files
/// before iOS purges the temporary download path.
private final class DownloadSessionBridge: NSObject, URLSessionDownloadDelegate {
    private let lock = NSLock()
    private var preferredNamesByVideoID: [String: String] = [:]

    var onProgress: ((Int, Double) -> Void)?
    var onFinishedMovingFile: ((Int, URL?, Int?) -> Void)?
    var onError: ((Int, Error) -> Void)?

    func registerPreferredFileName(_ name: String, forTempKey videoID: String) {
        lock.lock()
        preferredNamesByVideoID[videoID] = name
        lock.unlock()
    }

    private func consumePreferredFileName(for videoID: String) -> String {
        lock.lock()
        defer { lock.unlock() }
        return preferredNamesByVideoID.removeValue(forKey: videoID) ?? "\(videoID).m4a"
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        guard totalBytesExpectedToWrite > 0 else { return }
        let ratio = Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)
        onProgress?(downloadTask.taskIdentifier, ratio)
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        let httpStatus = (downloadTask.response as? HTTPURLResponse)?.statusCode
        let videoID = downloadTask.taskDescription ?? UUID().uuidString
        let preferredName = consumePreferredFileName(for: videoID)

        if let httpStatus, !(200...299).contains(httpStatus) {
            onFinishedMovingFile?(downloadTask.taskIdentifier, nil, httpStatus)
            return
        }

        FileImportService.ensureMusicDirectoryExists()
        let destinationURL = FileImportService.uniqueDestinationURL(
            in: FileImportService.downloadsDirectory,
            preferredFileName: preferredName
        )

        do {
            try FileManager.default.moveItem(at: location, to: destinationURL)
            onFinishedMovingFile?(downloadTask.taskIdentifier, destinationURL, httpStatus)
        } catch {
            onFinishedMovingFile?(downloadTask.taskIdentifier, nil, httpStatus)
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let error else { return }
        onError?(task.taskIdentifier, error)
    }
}
