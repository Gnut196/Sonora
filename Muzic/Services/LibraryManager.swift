import Foundation
import Observation
import SwiftData
import SwiftUI

@MainActor
@Observable
final class LibraryManager {
    private(set) var isBusy: Bool = false
    private(set) var progress: Double = 0
    private(set) var statusMessage: String = ""
    var toastMessage: String?

    @ObservationIgnored private var toastDismissTask: Task<Void, Never>?

    init() {
        FileImportService.ensureMusicDirectoryExists()
    }

    // MARK: - Import & Documents Scanning

    func importPickedURLs(_ urls: [URL], context: ModelContext) async {
        guard !urls.isEmpty, !isBusy else { return }
        isBusy = true
        progress = 0.05
        statusMessage = "Đang chuẩn bị nhập nhạc..."

        let existingSongs = (try? context.fetch(FetchDescriptor<Song>())) ?? []
        let existingHashes = Set(existingSongs.map(\.contentHash))

        let result = await Task.detached(priority: .userInitiated) { [weak self] in
            await FileImportService.importPickedURLs(urls, existingHashes: existingHashes) { value, text in
                Task { @MainActor [weak self] in
                    self?.progress = value
                    self?.statusMessage = text
                }
            }
        }.value

        for prepared in result.newSongs {
            let song = makeSongModel(from: prepared)
            context.insert(song)
        }

        try? context.save()

        let summary = ImportSummary(
            addedCount: result.newSongs.count,
            skippedDuplicateCount: result.skippedDuplicates,
            failedCount: result.failedCount,
            removedMissingCount: 0
        )

        isBusy = false
        progress = 0
        statusMessage = ""
        showToast(summary.message)
    }

    func scanAppDocuments(context: ModelContext, silentIfUnchanged: Bool = false) async {
        guard !isBusy else { return }
        isBusy = true
        progress = 0.05
        statusMessage = "Đang quét thư mục Muzic..."

        let existingSongs = (try? context.fetch(FetchDescriptor<Song>())) ?? []
        var hashesToPaths: [String: String] = [:]
        for song in existingSongs {
            hashesToPaths[song.contentHash] = song.relativePath
        }

        let scanResult = await Task.detached(priority: .userInitiated) { [weak self] in
            await FileImportService.scanAppDocuments(existingHashesToRelativePath: hashesToPaths) { value, text in
                Task { @MainActor [weak self] in
                    self?.progress = value
                    self?.statusMessage = text
                }
            }
        }.value

        for song in existingSongs {
            if let relocated = scanResult.relocatedPathsByHash[song.contentHash] {
                song.relativePath = relocated.relativePath
                song.folderPath = relocated.folderPath
                song.fileName = relocated.fileName
                song.rebuildSearchIndex()
            }
        }

        var removedCount = 0
        for song in existingSongs {
            if !FileManager.default.fileExists(atPath: song.fileURL.path) {
                AudioPlayerManager.shared.removeSongFromQueueIfPresent(songID: song.id)
                DownloadManager.shared.resetState(for: song.youtubeVideoID)
                ArtworkCache.deleteInternalArtwork(fileName: song.artworkFileName)
                context.delete(song)
                removedCount += 1
            }
        }

        for prepared in scanResult.newSongs {
            let song = makeSongModel(from: prepared)
            context.insert(song)
        }

        try? context.save()

        let summary = ImportSummary(
            addedCount: scanResult.newSongs.count,
            skippedDuplicateCount: scanResult.skippedDuplicates,
            failedCount: scanResult.failedCount,
            removedMissingCount: removedCount
        )

        isBusy = false
        progress = 0
        statusMessage = ""

        if !silentIfUnchanged || summary.addedCount > 0 || summary.removedMissingCount > 0 {
            showToast(summary.message)
        }
    }

    func handleOpenedFileURL(_ url: URL, context: ModelContext) async {
        let docsPath = FileImportService.documentsDirectory.standardizedFileURL.path
        if url.standardizedFileURL.path.hasPrefix(docsPath) {
            await scanAppDocuments(context: context)
        } else {
            await importPickedURLs([url], context: context)
        }
    }

    // MARK: - Song Operations

    func downloadedSong(forVideoID videoID: String, in songs: [Song]) -> Song? {
        songs.first { $0.youtubeVideoID == videoID && $0.fileExists }
    }

    func toggleFavorite(_ song: Song, context: ModelContext) {
        song.isFavorite.toggle()
        try? context.save()
    }

    func updateSongMetadata(
        _ song: Song,
        title: String,
        artist: String,
        album: String,
        newArtworkRawData: Data?,
        removeArtwork: Bool,
        context: ModelContext
    ) {
        let cleanedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanedArtist = artist.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanedAlbum = album.trimmingCharacters(in: .whitespacesAndNewlines)

        song.title = cleanedTitle.isEmpty ? song.title : cleanedTitle
        song.artist = cleanedArtist.isEmpty ? "Nghệ sĩ không xác định" : cleanedArtist
        song.album = cleanedAlbum.isEmpty ? "Album không xác định" : cleanedAlbum

        if removeArtwork {
            ArtworkCache.shared.invalidate(key: song.artworkCacheKey)
            ArtworkCache.deleteInternalArtwork(fileName: song.artworkFileName)
            song.artworkFileName = nil
            song.artworkData = nil
            song.artworkVersion += 1
            let fallback = MuzicTheme.fallbackHexPair(for: "\(song.title)-\(song.artist)")
            song.dominantColorHex = fallback.0
            song.secondaryColorHex = fallback.1
        } else if let newArtworkRawData {
            ArtworkCache.shared.invalidate(key: song.artworkCacheKey)
            let optimized = ArtworkCache.downscaleImageData(newArtworkRawData) ?? newArtworkRawData
            song.artworkData = optimized
            song.artworkVersion += 1
            if let extracted = ColorExtractor.extractColors(from: optimized) {
                song.dominantColorHex = extracted.primary
                song.secondaryColorHex = extracted.secondary
            }
        }

        song.rebuildSearchIndex()
        try? context.save()

        if AudioPlayerManager.shared.currentSong?.id == song.id {
            AudioPlayerManager.shared.refreshMetadataForCurrentSong()
        }
        showToast("Đã cập nhật thông tin bài hát.")
    }

    func deleteSong(_ song: Song, deleteFileFromDisk: Bool = true, context: ModelContext) {
        let relativePath = song.relativePath
        let songID = song.id
        let videoID = song.youtubeVideoID
        let cacheKey = song.artworkCacheKey
        let artworkFileName = song.artworkFileName

        AudioPlayerManager.shared.removeSongFromQueueIfPresent(songID: songID)
        DownloadManager.shared.resetState(for: videoID)
        ArtworkCache.shared.invalidate(key: cacheKey)
        ArtworkCache.deleteInternalArtwork(fileName: artworkFileName)

        context.delete(song)
        try? context.save()

        if deleteFileFromDisk {
            FileImportService.deleteDiskFile(at: relativePath)
        }
        showToast("Đã xóa bài hát khỏi thư viện.")
    }

    // MARK: - Playlist Operations

    @discardableResult
    func createPlaylist(name: String, coverRawData: Data? = nil, context: ModelContext) -> Playlist? {
        let cleaned = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return nil }

        let optimizedCover = coverRawData.flatMap { ArtworkCache.downscaleImageData($0) }
        let playlist = Playlist(name: cleaned, coverArtworkData: optimizedCover)
        context.insert(playlist)
        try? context.save()
        showToast("Đã tạo Playlist \"\(cleaned)\".")
        return playlist
    }

    func renamePlaylist(
        _ playlist: Playlist,
        name: String,
        newCoverRawData: Data?,
        removeCover: Bool,
        context: ModelContext
    ) {
        let cleaned = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleaned.isEmpty {
            playlist.name = cleaned
        }

        if removeCover {
            ArtworkCache.shared.invalidate(key: playlist.coverCacheKey)
            playlist.coverArtworkData = nil
            playlist.coverVersion += 1
        } else if let newCoverRawData {
            ArtworkCache.shared.invalidate(key: playlist.coverCacheKey)
            playlist.coverArtworkData = ArtworkCache.downscaleImageData(newCoverRawData) ?? newCoverRawData
            playlist.coverVersion += 1
        }

        playlist.dateModified = .now
        try? context.save()
    }

    func deletePlaylist(_ playlist: Playlist, context: ModelContext) {
        ArtworkCache.shared.invalidate(key: playlist.coverCacheKey)
        context.delete(playlist)
        try? context.save()
        showToast("Đã xóa Playlist.")
    }

    func addSongs(_ songs: [Song], to playlist: Playlist, context: ModelContext) {
        let existingSongIDs = Set(playlist.entries.compactMap { $0.song?.id })
        var nextIndex = (playlist.entries.map(\.orderIndex).max() ?? -1) + 1
        var addedCount = 0

        for song in songs where !existingSongIDs.contains(song.id) {
            let entry = PlaylistEntry(orderIndex: nextIndex, playlist: playlist, song: song)
            playlist.entries.append(entry)
            context.insert(entry)
            nextIndex += 1
            addedCount += 1
        }

        playlist.dateModified = .now
        try? context.save()

        if addedCount > 0 {
            showToast("Đã thêm \(addedCount) bài vào \"\(playlist.name)\".")
        } else {
            showToast("Các bài hát đã có trong \"\(playlist.name)\".")
        }
    }

    func removeEntries(at offsets: IndexSet, from playlist: Playlist, context: ModelContext) {
        let sorted = playlist.sortedEntries
        var removedIDs: [UUID] = []
        for offset in offsets where sorted.indices.contains(offset) {
            let entry = sorted[offset]
            removedIDs.append(entry.id)
            context.delete(entry)
        }
        reindexPlaylistEntries(playlist, excluding: removedIDs)
        playlist.dateModified = .now
        try? context.save()
    }

    func moveEntries(in playlist: Playlist, fromOffsets source: IndexSet, toOffset destination: Int, context: ModelContext) {
        var sorted = playlist.sortedEntries
        sorted.move(fromOffsets: source, toOffset: destination)
        for (idx, entry) in sorted.enumerated() {
            entry.orderIndex = idx
        }
        playlist.dateModified = .now
        try? context.save()
    }

    // MARK: - Folder Tree Helpers

    func childFolders(in songs: [Song], parentPath: String) -> [FolderNode] {
        var directSubfolderNames: Set<String> = []

        for song in songs {
            let folder = song.folderPath
            if parentPath.isEmpty {
                guard !folder.isEmpty else { continue }
                let firstComponent = folder.split(separator: "/").first.map(String.init) ?? folder
                directSubfolderNames.insert(firstComponent)
            } else {
                let prefix = parentPath + "/"
                guard folder.hasPrefix(prefix) else { continue }
                let remainder = String(folder.dropFirst(prefix.count))
                if let firstComponent = remainder.split(separator: "/").first.map(String.init), !firstComponent.isEmpty {
                    directSubfolderNames.insert(firstComponent)
                }
            }
        }

        return directSubfolderNames.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }.map { name in
            let fullPath = parentPath.isEmpty ? name : "\(parentPath)/\(name)"
            let prefix = fullPath + "/"
            let matchingSongs = songs.filter { $0.folderPath == fullPath || $0.folderPath.hasPrefix(prefix) }
            let directSongs = songs.filter { $0.folderPath == fullPath }
            let nestedFolders = Set(matchingSongs.compactMap { song -> String? in
                guard song.folderPath.hasPrefix(prefix) else { return nil }
                return song.folderPath.dropFirst(prefix.count).split(separator: "/").first.map(String.init)
            })

            return FolderNode(
                id: fullPath,
                name: name,
                relativePath: fullPath,
                songCount: matchingSongs.count,
                directSongCount: directSongs.count,
                subfolderCount: nestedFolders.count
            )
        }
    }

    func directSongs(in songs: [Song], folderPath: String) -> [Song] {
        songs
            .filter { $0.folderPath == folderPath }
            .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }

    func allSongsRecursive(in songs: [Song], folderPath: String) -> [Song] {
        if folderPath.isEmpty { return songs }
        let prefix = folderPath + "/"
        return songs
            .filter { $0.folderPath == folderPath || $0.folderPath.hasPrefix(prefix) }
            .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }

    // MARK: - Toast & Private Helpers

    func showToast(_ message: String) {
        toastDismissTask?.cancel()
        toastMessage = message
        toastDismissTask = Task {
            try? await Task.sleep(for: .seconds(3.2))
            if !Task.isCancelled {
                toastMessage = nil
            }
        }
    }

    private func makeSongModel(from prepared: PreparedSongImport) -> Song {
        Song(
            title: prepared.metadata.title,
            artist: prepared.metadata.artist,
            album: prepared.metadata.album,
            duration: prepared.metadata.duration,
            relativePath: prepared.relativePath,
            folderPath: prepared.folderPath,
            fileName: prepared.fileName,
            fileExtension: prepared.fileExtension,
            fileSize: prepared.fileSize,
            contentHash: prepared.contentHash,
            embeddedLyrics: prepared.metadata.embeddedLyrics,
            artworkData: prepared.metadata.artworkData,
            dominantColorHex: prepared.metadata.dominantColorHex,
            secondaryColorHex: prepared.metadata.secondaryColorHex
        )
    }

    private func reindexPlaylistEntries(_ playlist: Playlist, excluding removedIDs: [UUID]) {
        let excluded = Set(removedIDs)
        let remaining = playlist.sortedEntries.filter { !excluded.contains($0.id) }
        for (idx, entry) in remaining.enumerated() {
            entry.orderIndex = idx
        }
    }
}
