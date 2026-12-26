import Foundation
import AVFoundation
import MediaPlayer
import Observation
import SwiftData
import SwiftUI
import UIKit

@MainActor
@Observable
final class AudioPlayerManager {
    static let shared = AudioPlayerManager()

    // MARK: - Observable Playback State

    private(set) var queue: [PlaybackTrack] = []
    private(set) var originalQueue: [PlaybackTrack] = []
    private(set) var currentIndex: Int?

    private(set) var isPlaying: Bool = false
    private(set) var isLoadingStream: Bool = false
    private(set) var currentTime: TimeInterval = 0
    private(set) var duration: TimeInterval = 0
    private(set) var playbackErrorMessage: String?

    var isScrubbing: Bool = false
    var scrubPreviewTime: TimeInterval = 0

    private(set) var isShuffled: Bool = false
    private(set) var repeatMode: RepeatMode = .off

    // Sleep Timer State
    private(set) var sleepTimerOption: SleepTimerOption = .off
    private(set) var sleepTimerRemaining: TimeInterval?

    // Lyrics State
    private(set) var currentLyrics: ParsedLyrics = ParsedLyrics(lines: [], isSynchronized: false, sourceLabel: "")
    private(set) var activeLyricIndex: Int?

    // MARK: - Computed Helpers

    var currentTrack: PlaybackTrack? {
        guard let currentIndex, queue.indices.contains(currentIndex) else { return nil }
        return queue[currentIndex]
    }

    var currentSong: Song? {
        currentTrack?.localSong
    }

    var displayedTime: TimeInterval {
        isScrubbing ? scrubPreviewTime : currentTime
    }

    var progress: Double {
        guard duration > 0 else { return 0 }
        return min(1.0, max(0.0, displayedTime / duration))
    }

    var isSleepTimerActive: Bool {
        sleepTimerOption != .off
    }

    var upcomingTracks: [PlaybackTrack] {
        guard let currentIndex, currentIndex + 1 < queue.count else { return [] }
        return Array(queue[(currentIndex + 1)...])
    }

    // MARK: - Non-Observed Internals

    @ObservationIgnored private let player = AVPlayer()
    @ObservationIgnored private var timeObserverToken: Any?
    @ObservationIgnored private var itemEndObserver: NSObjectProtocol?
    @ObservationIgnored private var itemFailedObserver: NSObjectProtocol?
    @ObservationIgnored private var itemStatusObservation: NSKeyValueObservation?
    @ObservationIgnored private var interruptionObserver: NSObjectProtocol?
    @ObservationIgnored private var routeChangeObserver: NSObjectProtocol?
    @ObservationIgnored private var sleepCountdownTimer: Timer?
    @ObservationIgnored private var streamLoadTask: Task<Void, Never>?
    @ObservationIgnored private var remoteArtworkTask: Task<Void, Never>?
    @ObservationIgnored private var wasPlayingBeforeInterruption = false
    @ObservationIgnored private var attachedContext: ModelContext?
    @ObservationIgnored private var lastPersistedTimestamp: Date = .distantPast
    @ObservationIgnored private var cachedNowPlayingArtworkKey: String?
    @ObservationIgnored private var cachedNowPlayingArtwork: MPMediaItemArtwork?
    @ObservationIgnored private var currentStreamRetryCount: Int = 0

    // MARK: - Lifecycle

    private init() {
        player.automaticallyWaitsToMinimizeStalling = true
        configureAudioSession()
        configurePeriodicTimeObserver()
        configureSystemNotifications()
        configureRemoteCommandCenter()
    }

    func attachModelContext(_ context: ModelContext) {
        attachedContext = context
    }

    // MARK: - Audio Session & System Integration

    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .default, options: [])
            try session.setActive(true)
        } catch {
            playbackErrorMessage = "Không thể khởi tạo phiên âm thanh nền: \(error.localizedDescription)"
        }
    }

    private func activateAudioSessionIfNeeded() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .default, options: [])
            try session.setActive(true)
        } catch {
            // Non-fatal if already active
        }
    }

    private func configurePeriodicTimeObserver() {
        let interval = CMTime(seconds: 0.1, preferredTimescale: CMTimeScale(NSEC_PER_SEC))
        timeObserverToken = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] cmTime in
            let seconds = cmTime.seconds
            Task { @MainActor [weak self] in
                self?.handlePeriodicTick(seconds: seconds)
            }
        }
    }

    private func handlePeriodicTick(seconds: Double) {
        guard seconds.isFinite && !seconds.isNaN else { return }

        if let itemDuration = player.currentItem?.duration,
           itemDuration.isNumeric && itemDuration.seconds.isFinite && itemDuration.seconds > 0 {
            if abs(duration - itemDuration.seconds) > 0.25 {
                duration = itemDuration.seconds
            }
        }

        if !isScrubbing {
            currentTime = max(0, seconds)
            updateActiveLyricIndex(for: currentTime)
        }

        if isPlaying && Date().timeIntervalSince(lastPersistedTimestamp) >= 5.0 {
            persistPlaybackSession()
        }
    }

    private func configureSystemNotifications() {
        let center = NotificationCenter.default

        interruptionObserver = center.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] notification in
            let typeRaw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            let optionsRaw = notification.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt
            Task { @MainActor [weak self] in
                self?.handleAudioInterruption(typeRaw: typeRaw, optionsRaw: optionsRaw)
            }
        }

        routeChangeObserver = center.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] notification in
            let reasonRaw = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
            Task { @MainActor [weak self] in
                self?.handleAudioRouteChange(reasonRaw: reasonRaw)
            }
        }
    }

    private func handleAudioInterruption(typeRaw: UInt?, optionsRaw: UInt?) {
        guard let typeRaw, let type = AVAudioSession.InterruptionType(rawValue: typeRaw) else { return }

        switch type {
        case .began:
            wasPlayingBeforeInterruption = isPlaying
            if isPlaying {
                pause(persistImmediately: true)
            }
        case .ended:
            let options = AVAudioSession.InterruptionOptions(rawValue: optionsRaw ?? 0)
            if options.contains(.shouldResume) && wasPlayingBeforeInterruption {
                activateAudioSessionIfNeeded()
                resume()
            }
            wasPlayingBeforeInterruption = false
        @unknown default:
            break
        }
    }

    private func handleAudioRouteChange(reasonRaw: UInt?) {
        guard let reasonRaw, let reason = AVAudioSession.RouteChangeReason(rawValue: reasonRaw) else { return }
        if reason == .oldDeviceUnavailable && isPlaying {
            pause(persistImmediately: true)
        }
    }

    private func configureRemoteCommandCenter() {
        let commandCenter = MPRemoteCommandCenter.shared()

        commandCenter.playCommand.isEnabled = true
        commandCenter.playCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.resume() }
            return .success
        }

        commandCenter.pauseCommand.isEnabled = true
        commandCenter.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.pause(persistImmediately: true) }
            return .success
        }

        commandCenter.togglePlayPauseCommand.isEnabled = true
        commandCenter.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.togglePlayPause() }
            return .success
        }

        commandCenter.nextTrackCommand.isEnabled = true
        commandCenter.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.nextTrack(userInitiated: true) }
            return .success
        }

        commandCenter.previousTrackCommand.isEnabled = true
        commandCenter.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.previousTrack() }
            return .success
        }

        commandCenter.changePlaybackPositionCommand.isEnabled = true
        commandCenter.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let positionEvent = event as? MPChangePlaybackPositionCommandEvent else {
                return .commandFailed
            }
            let targetTime = positionEvent.positionTime
            Task { @MainActor [weak self] in self?.seek(to: targetTime) }
            return .success
        }
    }

    // MARK: - Playback Controls (Offline + Online Unified)

    func play(song: Song, in contextSongs: [Song]) {
        let track = PlaybackTrack.local(song)
        let contextTracks = (contextSongs.isEmpty ? [song] : contextSongs).map { PlaybackTrack.local($0) }
        play(track: track, in: contextTracks)
    }

    func play(onlineTrack: OnlineTrack, in contextOnlineTracks: [OnlineTrack], existingLocalSongs: [Song]) {
        let localByVideoID: [String: Song] = Dictionary(
            existingLocalSongs.compactMap { song in
                guard let vid = song.youtubeVideoID, song.fileExists else { return nil }
                return (vid, song)
            },
            uniquingKeysWith: { first, _ in first }
        )

        func resolvedTrack(_ item: OnlineTrack) -> PlaybackTrack {
            if let local = localByVideoID[item.videoID] {
                return .local(local)
            }
            return .online(item)
        }

        let target = resolvedTrack(onlineTrack)
        let baseContext = (contextOnlineTracks.isEmpty ? [onlineTrack] : contextOnlineTracks).map(resolvedTrack)
        play(track: target, in: baseContext)
    }

    func play(track: PlaybackTrack, in contextTracks: [PlaybackTrack]) {
        let baseList = contextTracks.isEmpty ? [track] : contextTracks
        originalQueue = baseList

        if isShuffled {
            var remaining = baseList.filter { $0.id != track.id }
            remaining.shuffle()
            queue = [track] + remaining
            currentIndex = 0
        } else {
            queue = baseList
            if let idx = queue.firstIndex(where: { $0.id == track.id }) {
                currentIndex = idx
            } else {
                queue.insert(track, at: 0)
                originalQueue = queue
                currentIndex = 0
            }
        }

        currentStreamRetryCount = 0
        loadAndPlayCurrentItem(autoPlay: true)
        persistQueue()
        persistPlaybackSession()
    }

    func playAll(_ songs: [Song], shuffled: Bool = false) {
        guard !songs.isEmpty else { return }
        let tracks = songs.map { PlaybackTrack.local($0) }
        originalQueue = tracks
        isShuffled = shuffled
        queue = shuffled ? tracks.shuffled() : tracks
        currentIndex = 0
        currentStreamRetryCount = 0
        loadAndPlayCurrentItem(autoPlay: true)
        persistQueue()
        persistPlaybackSession()
    }

    func togglePlayPause() {
        if isPlaying {
            pause(persistImmediately: true)
        } else {
            resume()
        }
    }

    func resume() {
        guard let track = currentTrack else { return }
        playbackErrorMessage = nil
        activateAudioSessionIfNeeded()

        if player.currentItem == nil {
            loadAndPlayCurrentItem(autoPlay: true, startAt: currentTime)
            return
        }

        if duration > 0 && currentTime >= duration - 0.25 {
            seek(to: 0)
        }

        player.volume = 1.0
        player.play()
        isPlaying = true
        updateNowPlayingInfo(for: track)
    }

    func pause(persistImmediately: Bool = false) {
        player.pause()
        isPlaying = false
        if let track = currentTrack {
            updateNowPlayingInfo(for: track)
        }
        if persistImmediately {
            persistPlaybackSession()
        }
    }

    func nextTrack(userInitiated: Bool = false) {
        guard !queue.isEmpty, let idx = currentIndex else { return }

        if !userInitiated && repeatMode == .one {
            seek(to: 0)
            resume()
            return
        }

        let nextIndex = idx + 1
        if nextIndex < queue.count {
            currentIndex = nextIndex
            currentStreamRetryCount = 0
            loadAndPlayCurrentItem(autoPlay: true)
        } else if repeatMode == .all {
            currentIndex = 0
            currentStreamRetryCount = 0
            loadAndPlayCurrentItem(autoPlay: true)
        } else {
            pause(persistImmediately: true)
            seek(to: 0)
        }
        persistPlaybackSession()
    }

    func previousTrack() {
        guard !queue.isEmpty, let idx = currentIndex else { return }

        if currentTime > 3.0 {
            seek(to: 0)
            return
        }

        if idx > 0 {
            currentIndex = idx - 1
            currentStreamRetryCount = 0
            loadAndPlayCurrentItem(autoPlay: true)
        } else if repeatMode == .all {
            currentIndex = queue.count - 1
            currentStreamRetryCount = 0
            loadAndPlayCurrentItem(autoPlay: true)
        } else {
            seek(to: 0)
        }
        persistPlaybackSession()
    }

    func seek(to time: TimeInterval) {
        let clamped = max(0, min(time, max(duration, 0)))
        currentTime = clamped
        scrubPreviewTime = clamped
        updateActiveLyricIndex(for: clamped)

        let target = CMTime(seconds: clamped, preferredTimescale: 600)
        player.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, let track = self.currentTrack else { return }
                self.updateNowPlayingInfo(for: track)
                self.persistPlaybackSession()
            }
        }
    }

    func beginScrubbing() {
        isScrubbing = true
        scrubPreviewTime = currentTime
    }

    func updateScrubbing(to time: TimeInterval) {
        scrubPreviewTime = max(0, min(time, max(duration, 0)))
    }

    func endScrubbing() {
        let target = scrubPreviewTime
        isScrubbing = false
        seek(to: target)
    }

    // MARK: - Shuffle & Repeat

    func toggleShuffle() {
        guard let activeTrack = currentTrack else {
            isShuffled.toggle()
            return
        }

        isShuffled.toggle()
        if isShuffled {
            var remaining = queue.filter { $0.id != activeTrack.id }
            remaining.shuffle()
            queue = [activeTrack] + remaining
            currentIndex = 0
        } else {
            let restored = originalQueue.isEmpty ? queue : originalQueue
            queue = restored
            currentIndex = queue.firstIndex(where: { $0.id == activeTrack.id }) ?? 0
        }

        persistQueue()
        persistPlaybackSession()
    }

    func cycleRepeatMode() {
        repeatMode = repeatMode.next
        persistPlaybackSession()
    }

    // MARK: - Mixed Offline + Online Queue Operations

    func playNext(_ song: Song) {
        playNext(track: .local(song))
    }

    func addToQueue(_ song: Song) {
        addToQueue(track: .local(song))
    }

    func playNext(track: PlaybackTrack) {
        guard let idx = currentIndex, !queue.isEmpty else {
            play(track: track, in: [track])
            return
        }

        if idx + 1 < queue.count,
           let existingUpcomingIndex = queue[(idx + 1)...].firstIndex(where: { $0.id == track.id }) {
            queue.remove(at: existingUpcomingIndex)
        }

        let insertionIndex = min(idx + 1, queue.count)
        queue.insert(track, at: insertionIndex)
        if !originalQueue.contains(where: { $0.id == track.id }) {
            originalQueue.append(track)
        }
        persistQueue()
    }

    func addToQueue(track: PlaybackTrack) {
        guard currentIndex != nil, !queue.isEmpty else {
            play(track: track, in: [track])
            return
        }
        queue.append(track)
        if !originalQueue.contains(where: { $0.id == track.id }) {
            originalQueue.append(track)
        }
        persistQueue()
    }

    func jumpToQueueIndex(_ index: Int) {
        guard queue.indices.contains(index) else { return }
        currentIndex = index
        currentStreamRetryCount = 0
        loadAndPlayCurrentItem(autoPlay: true)
        persistPlaybackSession()
    }

    func moveUpcomingItem(fromOffsets source: IndexSet, toOffset destination: Int) {
        guard let idx = currentIndex else { return }
        let baseOffset = idx + 1
        guard baseOffset < queue.count else { return }

        var upcoming = Array(queue[baseOffset...])
        upcoming.move(fromOffsets: source, toOffset: destination)
        queue = Array(queue[0...idx]) + upcoming

        if !isShuffled {
            originalQueue = queue
        }
        persistQueue()
    }

    func removeUpcomingItem(at upcomingOffsets: IndexSet) {
        guard let idx = currentIndex else { return }
        let baseOffset = idx + 1
        let absoluteIndices = upcomingOffsets.map { $0 + baseOffset }.sorted(by: >)
        for absIndex in absoluteIndices where queue.indices.contains(absIndex) {
            queue.remove(at: absIndex)
        }
        if !isShuffled {
            originalQueue = queue
        }
        persistQueue()
    }

    func clearUpcomingQueue() {
        guard let idx = currentIndex, queue.indices.contains(idx) else { return }
        queue = Array(queue[0...idx])
        if !isShuffled {
            originalQueue = queue
        }
        persistQueue()
    }

    /// Seamlessly upgrades any queued online references to the newly downloaded local SwiftData Song.
    func upgradeOnlineTrackToLocal(_ song: Song) {
        guard let videoID = song.youtubeVideoID else { return }
        let onlineID = "online_\(videoID)"
        let localTrack = PlaybackTrack.local(song)
        let upgradedCurrent = currentTrack?.id == onlineID

        for idx in queue.indices where queue[idx].id == onlineID {
            queue[idx] = localTrack
        }
        for idx in originalQueue.indices where originalQueue[idx].id == onlineID {
            originalQueue[idx] = localTrack
        }
        if upgradedCurrent {
            cachedNowPlayingArtworkKey = nil
            cachedNowPlayingArtwork = nil
            updateNowPlayingInfo(for: localTrack)
            persistPlaybackSession()
        }
        persistQueue()
    }

    func removeSongFromQueueIfPresent(songID: UUID) {
        let targetID = "local_\(songID.uuidString)"
        let previousCurrentTrackID = currentTrack?.id
        let wasCurrent = previousCurrentTrackID == targetID
        let previousIndex = currentIndex ?? 0

        queue.removeAll { $0.id == targetID }
        originalQueue.removeAll { $0.id == targetID }

        if queue.isEmpty {
            stopAndReset()
        } else if wasCurrent {
            currentIndex = min(previousIndex, queue.count - 1)
            loadAndPlayCurrentItem(autoPlay: isPlaying)
        } else if let previousCurrentTrackID,
                  let updatedIdx = queue.firstIndex(where: { $0.id == previousCurrentTrackID }) {
            currentIndex = updatedIdx
        }

        persistQueue()
        persistPlaybackSession()
    }

    func stopAndReset() {
        streamLoadTask?.cancel()
        remoteArtworkTask?.cancel()
        player.pause()
        clearItemObservers()
        player.replaceCurrentItem(with: nil)
        isPlaying = false
        isLoadingStream = false
        currentIndex = nil
        currentTime = 0
        duration = 0
        currentLyrics = ParsedLyrics(lines: [], isSynchronized: false, sourceLabel: "")
        activeLyricIndex = nil
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    func refreshMetadataForCurrentSong() {
        guard let track = currentTrack else { return }
        cachedNowPlayingArtworkKey = nil
        cachedNowPlayingArtwork = nil
        if let song = track.localSong {
            currentLyrics = LRCParser.loadLyrics(for: song)
            updateActiveLyricIndex(for: currentTime)
        }
        updateNowPlayingInfo(for: track)
    }

    // MARK: - Sleep Timer

    func setSleepTimer(_ option: SleepTimerOption) {
        sleepCountdownTimer?.invalidate()
        sleepCountdownTimer = nil
        player.volume = 1.0
        sleepTimerOption = option

        switch option {
        case .off, .endOfTrack:
            sleepTimerRemaining = nil
        case .minutes(let minutes):
            let totalSeconds = TimeInterval(minutes * 60)
            sleepTimerRemaining = totalSeconds
            sleepCountdownTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.tickSleepTimer()
                }
            }
        }
    }

    private func tickSleepTimer() {
        guard let remaining = sleepTimerRemaining else { return }
        let nextValue = remaining - 1.0

        if nextValue <= 2.0 && nextValue > 0 {
            player.volume = Float(max(0.15, nextValue / 2.0))
        }

        if nextValue <= 0 {
            sleepCountdownTimer?.invalidate()
            sleepCountdownTimer = nil
            sleepTimerRemaining = nil
            sleepTimerOption = .off
            pause(persistImmediately: true)
            player.volume = 1.0
        } else {
            sleepTimerRemaining = nextValue
        }
    }

    // MARK: - Item Loading & 403/Expiration Auto-Recovery

    private func loadAndPlayCurrentItem(autoPlay: Bool, startAt initialPosition: TimeInterval = 0, forceStreamRefresh: Bool = false) {
        guard let track = currentTrack else { return }
        streamLoadTask?.cancel()
        playbackErrorMessage = nil
        clearItemObservers()

        switch track {
        case .local(let song):
            isLoadingStream = false
            let fileURL = song.fileURL
            guard FileManager.default.fileExists(atPath: fileURL.path) else {
                playbackErrorMessage = "Không tìm thấy tệp âm thanh cho \"\(song.title)\"."
                isPlaying = false
                return
            }

            activateAudioSessionIfNeeded()
            let asset = AVURLAsset(url: fileURL)
            let item = AVPlayerItem(asset: asset)
            attachItemObservers(for: item, track: track)
            player.replaceCurrentItem(with: item)
            player.volume = 1.0

            duration = song.duration
            currentTime = max(0, initialPosition)
            scrubPreviewTime = currentTime
            currentLyrics = LRCParser.loadLyrics(for: song)
            updateActiveLyricIndex(for: currentTime)

            if initialPosition > 0.25 {
                let seekTime = CMTime(seconds: initialPosition, preferredTimescale: 600)
                player.seek(to: seekTime, toleranceBefore: .zero, toleranceAfter: .zero)
            }

            if autoPlay {
                song.lastPlayedAt = .now
                song.playCount += 1
                try? attachedContext?.save()
                player.play()
                isPlaying = true
            } else {
                player.pause()
                isPlaying = false
            }

            updateNowPlayingInfo(for: track)

        case .online(let onlineTrack):
            player.pause()
            player.replaceCurrentItem(with: nil)
            isPlaying = false
            isLoadingStream = true
            duration = onlineTrack.duration
            currentTime = max(0, initialPosition)
            scrubPreviewTime = currentTime
            currentLyrics = ParsedLyrics(lines: [], isSynchronized: false, sourceLabel: "")
            activeLyricIndex = nil
            updateNowPlayingInfo(for: track)
            prefetchOnlineArtworkForNowPlaying(onlineTrack)

            let expectedTrackID = track.id
            streamLoadTask = Task { [weak self] in
                guard let self else { return }
                do {
                    let resolved = try await YouTubeMusicService.shared.resolveAudioStream(
                        videoID: onlineTrack.videoID,
                        forceRefresh: forceStreamRefresh
                    )
                    guard !Task.isCancelled, self.currentTrack?.id == expectedTrackID else { return }

                    self.activateAudioSessionIfNeeded()
                    let headers = [
                        "User-Agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 17_4 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.4 Mobile/15E148 Safari/604.1"
                    ]
                    let asset = AVURLAsset(url: resolved.url, options: ["AVURLAssetHTTPHeaderFieldsKey": headers])
                    let item = AVPlayerItem(asset: asset)
                    item.preferredForwardBufferDuration = 12
                    self.attachItemObservers(for: item, track: track)
                    self.player.replaceCurrentItem(with: item)
                    self.player.volume = 1.0
                    self.isLoadingStream = false

                    if initialPosition > 0.25 {
                        let seekTime = CMTime(seconds: initialPosition, preferredTimescale: 600)
                        self.player.seek(to: seekTime, toleranceBefore: .zero, toleranceAfter: .zero)
                    }

                    if autoPlay {
                        self.player.play()
                        self.isPlaying = true
                    }
                    self.updateNowPlayingInfo(for: track)
                } catch {
                    guard !Task.isCancelled, self.currentTrack?.id == expectedTrackID else { return }
                    self.isLoadingStream = false
                    self.isPlaying = false
                    self.playbackErrorMessage = "Không thể phát trực tuyến: \(error.localizedDescription)"
                }
            }
        }
    }

    private func attachItemObservers(for item: AVPlayerItem, track: PlaybackTrack) {
        itemEndObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleItemDidPlayToEnd()
            }
        }

        itemFailedObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemFailedToPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.recoverOnlineStreamIfNeeded(for: track)
            }
        }

        itemStatusObservation = item.observe(\.status, options: [.new]) { [weak self] observedItem, _ in
            if observedItem.status == .failed {
                let errMessage = observedItem.error?.localizedDescription ?? "Lỗi luồng phát"
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    if track.isOnline {
                        await self.recoverOnlineStreamIfNeeded(for: track)
                    } else {
                        self.playbackErrorMessage = errMessage
                        self.isPlaying = false
                    }
                }
            }
        }
    }

    private func recoverOnlineStreamIfNeeded(for track: PlaybackTrack) async {
        guard case .online(let onlineTrack) = track,
              currentTrack?.id == track.id else { return }

        guard currentStreamRetryCount < 2 else {
            isLoadingStream = false
            isPlaying = false
            playbackErrorMessage = "Luồng âm thanh YouTube đã hết hạn hoặc bị gián đoạn. Chạm Play để thử lại."
            return
        }

        currentStreamRetryCount += 1
        let resumeAt = currentTime
        await YouTubeMusicService.shared.invalidateStreamCache(for: onlineTrack.videoID)
        loadAndPlayCurrentItem(autoPlay: true, startAt: resumeAt, forceStreamRefresh: true)
    }

    private func handleItemDidPlayToEnd() {
        if sleepTimerOption == .endOfTrack {
            sleepTimerOption = .off
            sleepTimerRemaining = nil
            pause(persistImmediately: true)
            seek(to: 0)
            return
        }
        nextTrack(userInitiated: false)
    }

    private func clearItemObservers() {
        if let itemEndObserver {
            NotificationCenter.default.removeObserver(itemEndObserver)
            self.itemEndObserver = nil
        }
        if let itemFailedObserver {
            NotificationCenter.default.removeObserver(itemFailedObserver)
            self.itemFailedObserver = nil
        }
        itemStatusObservation?.invalidate()
        itemStatusObservation = nil
    }

    // MARK: - Lyrics Sync

    private func updateActiveLyricIndex(for time: TimeInterval) {
        guard currentLyrics.isSynchronized, !currentLyrics.lines.isEmpty else {
            activeLyricIndex = nil
            return
        }

        var matchedIndex: Int?
        for (idx, line) in currentLyrics.lines.enumerated() {
            guard let lineTime = line.time else { continue }
            if lineTime <= time + 0.12 {
                matchedIndex = idx
            } else {
                break
            }
        }

        if activeLyricIndex != matchedIndex {
            activeLyricIndex = matchedIndex
        }
    }

    // MARK: - Lock Screen / Control Center / Dynamic Island

    private func updateNowPlayingInfo(for track: PlaybackTrack) {
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: track.title,
            MPMediaItemPropertyArtist: track.artist,
            MPMediaItemPropertyAlbumTitle: track.album,
            MPMediaItemPropertyPlaybackDuration: max(duration, track.duration),
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
            MPNowPlayingInfoPropertyDefaultPlaybackRate: 1.0
        ]

        if let artwork = resolvedNowPlayingArtwork(for: track) {
            info[MPMediaItemPropertyArtwork] = artwork
        }

        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    private func resolvedNowPlayingArtwork(for track: PlaybackTrack) -> MPMediaItemArtwork? {
        let key: String
        switch track {
        case .local(let song):
            key = "\(song.artworkCacheKey)_p\(PersonalizationManager.shared.customImageVersion)_\(PersonalizationManager.shared.useAsFallbackArtwork)"
        case .online(let online):
            key = "online_thumb_\(online.videoID)"
        }

        if cachedNowPlayingArtworkKey == key, let cached = cachedNowPlayingArtwork {
            return cached
        }

        let artworkImage: UIImage
        switch track {
        case .local(let song):
            if let decoded = ArtworkCache.shared.image(forKey: song.artworkCacheKey, data: song.resolvedArtworkData) {
                artworkImage = decoded
            } else if PersonalizationManager.shared.useAsFallbackArtwork,
                      let personal = PersonalizationManager.shared.personalUIImage {
                artworkImage = personal
            } else {
                artworkImage = ArtworkCache.renderPlaceholderArtwork(
                    primaryHex: track.dominantColorHex,
                    secondaryHex: track.secondaryColorHex
                )
            }
        case .online(let online):
            if let cachedRemote = ArtworkCache.shared.cachedImage(forKey: "online_thumb_\(online.videoID)") {
                artworkImage = cachedRemote
            } else if let personal = PersonalizationManager.shared.personalUIImage {
                artworkImage = personal
            } else {
                artworkImage = ArtworkCache.renderPlaceholderArtwork(
                    primaryHex: track.dominantColorHex,
                    secondaryHex: track.secondaryColorHex
                )
            }
        }

        let mpArtwork = MPMediaItemArtwork(boundsSize: artworkImage.size) { _ in
            artworkImage
        }
        cachedNowPlayingArtworkKey = key
        cachedNowPlayingArtwork = mpArtwork
        return mpArtwork
    }

    private func prefetchOnlineArtworkForNowPlaying(_ onlineTrack: OnlineTrack) {
        let cacheKey = "online_thumb_\(onlineTrack.videoID)"
        if ArtworkCache.shared.cachedImage(forKey: cacheKey) != nil {
            return
        }
        guard let url = onlineTrack.bestThumbnailURL else { return }

        remoteArtworkTask?.cancel()
        remoteArtworkTask = Task { [weak self] in
            guard let (data, _) = try? await URLSession.shared.data(from: url),
                  let image = UIImage(data: data) else { return }
            ArtworkCache.shared.store(image, forKey: cacheKey)
            await MainActor.run { [weak self] in
                guard let self, let current = self.currentTrack, current.youtubeVideoID == onlineTrack.videoID else { return }
                self.cachedNowPlayingArtworkKey = nil
                self.cachedNowPlayingArtwork = nil
                self.updateNowPlayingInfo(for: current)
            }
        }
    }

    // MARK: - SwiftData Queue & Session Persistence (Offline Tracks)

    func restorePersistedSession(allSongs: [Song]) {
        guard let context = attachedContext, queue.isEmpty else { return }

        let songsByID = Dictionary(uniqueKeysWithValues: allSongs.map { ($0.id, $0) })

        let sessionDescriptor = FetchDescriptor<PlaybackSession>(
            predicate: #Predicate { $0.sessionKey == "primary" }
        )
        let queueDescriptor = FetchDescriptor<PersistedQueueItem>(
            sortBy: [SortDescriptor(\.orderIndex, order: .forward)]
        )

        guard let session = try? context.fetch(sessionDescriptor).first else { return }
        let persistedItems = (try? context.fetch(queueDescriptor)) ?? []

        let restoredQueue = persistedItems
            .filter { !$0.isOriginalOrder }
            .compactMap { songsByID[$0.songID] }
            .map { PlaybackTrack.local($0) }
        let restoredOriginal = persistedItems
            .filter { $0.isOriginalOrder }
            .compactMap { songsByID[$0.songID] }
            .map { PlaybackTrack.local($0) }

        guard !restoredQueue.isEmpty else { return }

        queue = restoredQueue
        originalQueue = restoredOriginal.isEmpty ? restoredQueue : restoredOriginal
        isShuffled = session.isShuffled
        repeatMode = RepeatMode(rawValue: session.repeatModeRaw) ?? .off

        if let savedSongID = session.currentSongID,
           let matchedIdx = queue.firstIndex(where: { $0.localSong?.id == savedSongID }) {
            currentIndex = matchedIdx
        } else {
            currentIndex = 0
        }

        loadAndPlayCurrentItem(autoPlay: false, startAt: session.currentTime)
    }

    private func persistQueue() {
        guard let context = attachedContext else { return }

        do {
            let existing = try context.fetch(FetchDescriptor<PersistedQueueItem>())
            for item in existing {
                context.delete(item)
            }

            let localQueue = queue.compactMap(\.localSong)
            let localOriginal = originalQueue.compactMap(\.localSong)

            for (index, song) in localQueue.enumerated() {
                context.insert(PersistedQueueItem(orderIndex: index, songID: song.id, isOriginalOrder: false))
            }
            for (index, song) in localOriginal.enumerated() {
                context.insert(PersistedQueueItem(orderIndex: index, songID: song.id, isOriginalOrder: true))
            }
            try context.save()
        } catch {
            // Non-fatal persistence error
        }
    }

    private func persistPlaybackSession() {
        guard let context = attachedContext else { return }
        lastPersistedTimestamp = .now

        do {
            let descriptor = FetchDescriptor<PlaybackSession>(
                predicate: #Predicate { $0.sessionKey == "primary" }
            )
            let session: PlaybackSession
            if let existing = try context.fetch(descriptor).first {
                session = existing
            } else {
                session = PlaybackSession(sessionKey: "primary")
                context.insert(session)
            }

            session.currentSongID = currentSong?.id
            session.currentTime = currentTime
            session.isShuffled = isShuffled
            session.repeatModeRaw = repeatMode.rawValue
            session.updatedAt = .now

            try context.save()
        } catch {
            // Non-fatal persistence error
        }
    }
}
