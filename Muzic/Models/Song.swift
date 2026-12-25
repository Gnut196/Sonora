import Foundation
import SwiftData

@Model
final class Song {
    var id: UUID
    var title: String
    var artist: String
    var album: String
    var duration: TimeInterval

    /// Path relative to the app's Documents directory (e.g., "Music/Downloads/track.m4a").
    var relativePath: String

    /// Relative folder path inside Documents (e.g., "Music/Downloads" or "").
    var folderPath: String

    var fileName: String
    var fileExtension: String
    var fileSize: Int64
    var contentHash: String

    /// Populated when downloaded from YouTube for instant deduplication and offline-first playback.
    var youtubeVideoID: String?

    /// Optional internal artwork filename saved under Application Support/MuzicArtwork/.
    var artworkFileName: String?

    var dateAdded: Date
    var lastPlayedAt: Date?
    var playCount: Int
    var isFavorite: Bool

    var embeddedLyrics: String?

    @Attribute(.externalStorage)
    var artworkData: Data?

    /// Incremented whenever artwork changes to bust NSCache entries cleanly.
    var artworkVersion: Int

    var dominantColorHex: String?
    var secondaryColorHex: String?

    /// Precomputed Vietnamese diacritic-stripped lowercase index for instant search.
    var searchNormalizedText: String

    @Relationship(deleteRule: .cascade, inverse: \PlaylistEntry.song)
    var playlistEntries: [PlaylistEntry] = []

    init(
        id: UUID = UUID(),
        title: String,
        artist: String = "Nghệ sĩ không xác định",
        album: String = "Album không xác định",
        duration: TimeInterval = 0,
        relativePath: String,
        folderPath: String,
        fileName: String,
        fileExtension: String,
        fileSize: Int64 = 0,
        contentHash: String,
        youtubeVideoID: String? = nil,
        artworkFileName: String? = nil,
        dateAdded: Date = .now,
        lastPlayedAt: Date? = nil,
        playCount: Int = 0,
        isFavorite: Bool = false,
        embeddedLyrics: String? = nil,
        artworkData: Data? = nil,
        artworkVersion: Int = 0,
        dominantColorHex: String? = nil,
        secondaryColorHex: String? = nil
    ) {
        self.id = id
        self.title = title
        self.artist = artist
        self.album = album
        self.duration = duration
        self.relativePath = relativePath
        self.folderPath = folderPath
        self.fileName = fileName
        self.fileExtension = fileExtension.lowercased()
        self.fileSize = fileSize
        self.contentHash = contentHash
        self.youtubeVideoID = youtubeVideoID
        self.artworkFileName = artworkFileName
        self.dateAdded = dateAdded
        self.lastPlayedAt = lastPlayedAt
        self.playCount = playCount
        self.isFavorite = isFavorite
        self.embeddedLyrics = embeddedLyrics
        self.artworkData = artworkData
        self.artworkVersion = artworkVersion
        self.dominantColorHex = dominantColorHex
        self.secondaryColorHex = secondaryColorHex
        self.searchNormalizedText = VietnameseSearchHelper.makeSearchIndex(
            title: title,
            artist: artist,
            album: album,
            fileName: fileName
        )
    }

    var fileURL: URL {
        FileImportService.documentsDirectory.appendingPathComponent(relativePath)
    }

    var fileExists: Bool {
        FileManager.default.fileExists(atPath: fileURL.path)
    }

    var internalArtworkURL: URL? {
        guard let artworkFileName, !artworkFileName.isEmpty else { return nil }
        return ArtworkCache.artworkStorageDirectory.appendingPathComponent(artworkFileName)
    }

    var resolvedArtworkData: Data? {
        if let artworkData { return artworkData }
        if let url = internalArtworkURL {
            return try? Data(contentsOf: url)
        }
        return nil
    }

    var hasEmbeddedOrSavedArtwork: Bool {
        if artworkData != nil { return true }
        if let url = internalArtworkURL {
            return FileManager.default.fileExists(atPath: url.path)
        }
        return false
    }

    var formatBadge: String {
        fileExtension.uppercased()
    }

    var isLossless: Bool {
        ["flac", "wav", "alac"].contains(fileExtension.lowercased())
    }

    var artworkCacheKey: String {
        "\(id.uuidString)_v\(artworkVersion)"
    }

    func rebuildSearchIndex() {
        searchNormalizedText = VietnameseSearchHelper.makeSearchIndex(
            title: title,
            artist: artist,
            album: album,
            fileName: fileName
        )
    }
}
