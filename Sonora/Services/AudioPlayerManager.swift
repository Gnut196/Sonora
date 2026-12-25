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

    private(set) var queue: [Song] = []
    private(set) var originalQueue: [Song] = []
    private(set) var currentIndex: Int?

    private(set) var isPlaying: Bool = false
    private(set) var currentTime: TimeInterval = 0
    private(set) var duration: TimeInterval = 0
    private(set) var isBufferingOrLoading: Bool = false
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

    var currentSong: Song? {
        guard let currentIndex, queue.indices.contains(currentIndex) else { return nil }
        return queue[currentIndex]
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

    var upcomingSongs: [Song] {
        guard let currentIndex, currentIndex + 1 < queue.count else { return [] }
        return Array(queue[(currentIndex + 1)...])
    }

    // MARK: - Non-Observed Internals

    @ObservationIgnored private let player = AVPlayer()
    @ObservationIgnored private var timeObserverToken: Any?
    @ObservationIgnored private var itemEndObserver: NSObjectProtocol?
    @ObservationIgnored private var interruptionObserver: NSObjectProtocol?
    @ObservationIgnored private var routeChangeObserver: NSObjectProtocol?
    @ObservationIgnored private var sleepCountdownTimer: Timer?
    @ObservationIgnored private var wasPlayingBeforeInterruption = false
    @ObservationIgnored private var attachedContext: ModelContext?
    @ObservationIgnored private var lastPersistedTimestamp: Date = .distantPast
    @ObservationIgnored private var cachedNowPlayingArtworkKey: String?
    @ObservationIgnored private var cachedNowPlayingArtwork: MPMediaItemArtwork?

    // MARK: - Lifecycle

    private init() {
        player.automaticallyWaitsToMinimizeStalling = false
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
            if abs(duration - itemDuration.seconds) > 0.2 {
                duration = itemDuration.seconds
            }
        }

        if !isScrubbing {
            currentTime = max(0, seconds)
            updateActiveLyricIndex(for: currentTime)
        }

        // Persist playback position every 5 seconds while playing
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
            // Pause immediately when headphones / AirPods are removed (Apple HIG)
            pause(persistImmediately: true)
        }
    }

    private func configureRemoteCommandCenter() {
        let commandCenter = MPRemoteCommandCenter.shared()

        commandCenter.playCommand.isEnabled = true
        commandCenter.playCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.resume()
            }
            return .success
        }

        commandCenter.pauseCommand.isEnabled = true
        commandCenter.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.pause(persistImmediately: true)
            }
            return .success
        }

        commandCenter.togglePlayPauseCommand.isEnabled = true
        commandCenter.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.togglePlayPause()
            }
            return .success
        }

        commandCenter.nextTrackCommand.isEnabled = true
        commandCenter.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.nextTrack(userInitiated: true)
            }
            return .success
        }

        commandCenter.previousTrackCommand.isEnabled = true
        commandCenter.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.previousTrack()
            }
            return .success
        }

        commandCenter.changePlaybackPositionCommand.isEnabled = true
        commandCenter.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let positionEvent = event as? MPChangePlaybackPositionCommandEvent else {
                return .commandFailed
            }
            let targetTime = positionEvent.positionTime
            Task { @MainActor [weak self] in
                self?.seek(to: targetTime)
            }
            return .success
        }
    }

    // MARK: - Playback Controls

    func play(song: Song, in contextSongs: [Song]) {
        let baseList = contextSongs.isEmpty ? [song] : contextSongs
        originalQueue = baseList

        if isShuffled {
            var remaining = baseList.filter { $0.id != song.id }
            remaining.shuffle()
            queue = [song] + remaining
            currentIndex = 0
        } else {
            queue = baseList
            if let idx = queue.firstIndex(where: { $0.id == song.id }) {
                currentIndex = idx
            } else {
                queue.insert(song, at: 0)
                originalQueue = queue
                currentIndex = 0
            }
        }

        loadAndPlayCurrentItem(autoPlay: true)
        persistQueue()
        persistPlaybackSession()
    }

    func playAll(_ songs: [Song], shuffled: Bool = false) {
        guard !songs.isEmpty else { return }
        originalQueue = songs
        isShuffled = shuffled
        if shuffled {
            queue = songs.shuffled()
        } else {
            queue = songs
        }
        currentIndex = 0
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
        guard let song = currentSong else { return }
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
        updateNowPlayingInfo(for: song)
    }

    func pause(persistImmediately: Bool = false) {
        player.pause()
        isPlaying = false
        if let song = currentSong {
            updateNowPlayingInfo(for: song)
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
            loadAndPlayCurrentItem(autoPlay: true)
        } else if repeatMode == .all {
            currentIndex = 0
            loadAndPlayCurrentItem(autoPlay: true)
        } else {
            pause(persistImmediately: true)
            seek(to: 0)
        }
        persistPlaybackSession()
    }

    func previousTrack() {
        guard !queue.isEmpty, let idx = currentIndex else { return }

        // Standard Apple Music behavior: if >3s into track, restart current track
        if currentTime > 3.0 {
            seek(to: 0)
            return
        }

        if idx > 0 {
            currentIndex = idx - 1
            loadAndPlayCurrentItem(autoPlay: true)
        } else if repeatMode == .all {
            currentIndex = queue.count - 1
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
                guard let self, let song = self.currentSong else { return }
                self.updateNowPlayingInfo(for: song)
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
        guard let activeSong = currentSong else {
            isShuffled.toggle()
            return
        }

        isShuffled.toggle()
        if isShuffled {
            var remaining = queue.filter { $0.id != activeSong.id }
            remaining.shuffle()
            queue = [activeSong] + remaining
            currentIndex = 0
        } else {
            let restored = originalQueue.isEmpty ? queue : originalQueue
            queue = restored
            currentIndex = queue.firstIndex(where: { $0.id == activeSong.id }) ?? 0
        }

        persistQueue()
        persistPlaybackSession()
    }

    func cycleRepeatMode() {
        repeatMode = repeatMode.next
        persistPlaybackSession()
    }

    // MARK: - Queue Operations

    func playNext(_ song: Song) {
        guard let idx = currentIndex, !queue.isEmpty else {
            play(song: song, in: [song])
            return
        }

        // Remove if already queued later so we don't duplicate unnecessarily
        if let existingUpcomingIndex = queue[(idx + 1)...].firstIndex(where: { $0.id == song.id }) {
            queue.remove(at: existingUpcomingIndex)
        }

        let insertionIndex = min(idx + 1, queue.count)
        queue.insert(song, at: insertionIndex)
        if !originalQueue.contains(where: { $0.id == song.id }) {
            originalQueue.append(song)
        }
        persistQueue()
    }

    func addToQueue(_ song: Song) {
        guard currentIndex != nil, !queue.isEmpty else {
            play(song: song, in: [song])
            return
        }
        queue.append(song)
        if !originalQueue.contains(where: { $0.id == song.id }) {
            originalQueue.append(song)
        }
        persistQueue()
    }

    func jumpToQueueIndex(_ index: Int) {
        guard queue.indices.contains(index) else { return }
        currentIndex = index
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

    func removeSongFromQueueIfPresent(songID: UUID) {
        let wasCurrent = currentSong?.id == songID
        let previousIndex = currentIndex ?? 0

        queue.removeAll { $0.id == songID }
        originalQueue.removeAll { $0.id == songID }

        if queue.isEmpty {
            stopAndReset()
        } else if wasCurrent {
            currentIndex = min(previousIndex, queue.count - 1)
            loadAndPlayCurrentItem(autoPlay: isPlaying)
        } else if let current = currentSong, let updatedIdx = queue.firstIndex(where: { $0.id == current.id }) {
            currentIndex = updatedIdx
        }

        persistQueue()
        persistPlaybackSession()
    }

    func stopAndReset() {
        player.pause()
        removeItemEndObserver()
        player.replaceCurrentItem(with: nil)
        isPlaying = false
        currentIndex = nil
        currentTime = 0
        duration = 0
        currentLyrics = ParsedLyrics(lines: [], isSynchronized: false, sourceLabel: "")
        activeLyricIndex = nil
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    func refreshMetadataForCurrentSong() {
        guard let song = currentSong else { return }
        cachedNowPlayingArtworkKey = nil
        cachedNowPlayingArtwork = nil
        currentLyrics = LRCParser.loadLyrics(for: song)
        updateActiveLyricIndex(for: currentTime)
        updateNowPlayingInfo(for: song)
    }

    // MARK: - Sleep Timer

    func setSleepTimer(_ option: SleepTimerOption) {
        sleepCountdownTimer?.invalidate()
        sleepCountdownTimer = nil
        player.volume = 1.0
        sleepTimerOption = option

        switch option {
        case .off:
            sleepTimerRemaining = nil
        case .endOfTrack:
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
            // Gentle fade-out during the final 2 seconds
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

    // MARK: - Item Loading & End Handling

    private func loadAndPlayCurrentItem(autoPlay: Bool, startAt initialPosition: TimeInterval = 0) {
        guard let song = currentSong else { return }
        playbackErrorMessage = nil
        removeItemEndObserver()

        let fileURL = song.fileURL
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            playbackErrorMessage = "Không tìm thấy tệp âm thanh cho \"\(song.title)\"."
            isPlaying = false
            return
        }

        activateAudioSessionIfNeeded()

        let asset = AVURLAsset(url: fileURL)
        let item = AVPlayerItem(asset: asset)
        player.replaceCurrentItem(with: item)
        player.volume = 1.0

        duration = song.duration
        currentTime = max(0, initialPosition)
        scrubPreviewTime = currentTime

        currentLyrics = LRCParser.loadLyrics(for: song)
        updateActiveLyricIndex(for: currentTime)

        itemEndObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleItemDidPlayToEnd()
            }
        }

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

        updateNowPlayingInfo(for: song)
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

    private func removeItemEndObserver() {
        if let itemEndObserver {
            NotificationCenter.default.removeObserver(itemEndObserver)
            self.itemEndObserver = nil
        }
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

    private func updateNowPlayingInfo(for song: Song) {
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: song.title,
            MPMediaItemPropertyArtist: song.artist,
            MPMediaItemPropertyAlbumTitle: song.album,
            MPMediaItemPropertyPlaybackDuration: max(duration, song.duration),
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
            MPNowPlayingInfoPropertyDefaultPlaybackRate: 1.0
        ]

        if let artwork = resolvedNowPlayingArtwork(for: song) {
            info[MPMediaItemPropertyArtwork] = artwork
        }

        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    private func resolvedNowPlayingArtwork(for song: Song) -> MPMediaItemArtwork? {
        let key = song.artworkCacheKey
        if cachedNowPlayingArtworkKey == key, let cached = cachedNowPlayingArtwork {
            return cached
        }

        let artworkImage: UIImage
        if let decoded = ArtworkCache.shared.image(forKey: key, data: song.artworkData) {
            artworkImage = decoded
        } else {
            let pair = (
                song.dominantColorHex ?? SonoraTheme.fallbackHexPair(for: song.title).0,
                song.secondaryColorHex ?? SonoraTheme.fallbackHexPair(for: song.title).1
            )
            artworkImage = ArtworkCache.renderPlaceholderArtwork(primaryHex: pair.0, secondaryHex: pair.1)
        }

        let mpArtwork = MPMediaItemArtwork(boundsSize: artworkImage.size) { _ in
            artworkImage
        }
        cachedNowPlayingArtworkKey = key
        cachedNowPlayingArtwork = mpArtwork
        return mpArtwork
    }

    // MARK: - SwiftData Queue & Session Persistence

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
        let restoredOriginal = persistedItems
            .filter { $0.isOriginalOrder }
            .compactMap { songsByID[$0.songID] }

        guard !restoredQueue.isEmpty else { return }

        queue = restoredQueue
        originalQueue = restoredOriginal.isEmpty ? restoredQueue : restoredOriginal
        isShuffled = session.isShuffled
        repeatMode = RepeatMode(rawValue: session.repeatModeRaw) ?? .off

        if let savedSongID = session.currentSongID,
           let matchedIdx = queue.firstIndex(where: { $0.id == savedSongID }) {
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

            for (index, song) in queue.enumerated() {
                context.insert(PersistedQueueItem(orderIndex: index, songID: song.id, isOriginalOrder: false))
            }
            for (index, song) in originalQueue.enumerated() {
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
