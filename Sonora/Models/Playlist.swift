import Foundation
import SwiftData

@Model
final class Playlist {
    var id: UUID
    var name: String
    var dateCreated: Date
    var dateModified: Date

    @Attribute(.externalStorage)
    var coverArtworkData: Data?

    var coverVersion: Int

    @Relationship(deleteRule: .cascade, inverse: \PlaylistEntry.playlist)
    var entries: [PlaylistEntry] = []

    init(
        id: UUID = UUID(),
        name: String,
        dateCreated: Date = .now,
        dateModified: Date = .now,
        coverArtworkData: Data? = nil,
        coverVersion: Int = 0
    ) {
        self.id = id
        self.name = name
        self.dateCreated = dateCreated
        self.dateModified = dateModified
        self.coverArtworkData = coverArtworkData
        self.coverVersion = coverVersion
    }

    var sortedEntries: [PlaylistEntry] {
        entries.sorted { $0.orderIndex < $1.orderIndex }
    }

    var orderedSongs: [Song] {
        sortedEntries.compactMap(\.song)
    }

    var totalDuration: TimeInterval {
        orderedSongs.reduce(0) { $0 + $1.duration }
    }

    var coverCacheKey: String {
        "playlist_\(id.uuidString)_v\(coverVersion)"
    }
}

@Model
final class PlaylistEntry {
    var id: UUID
    var orderIndex: Int
    var dateAdded: Date

    var playlist: Playlist?
    var song: Song?

    init(
        id: UUID = UUID(),
        orderIndex: Int,
        dateAdded: Date = .now,
        playlist: Playlist? = nil,
        song: Song? = nil
    ) {
        self.id = id
        self.orderIndex = orderIndex
        self.dateAdded = dateAdded
        self.playlist = playlist
        self.song = song
    }
}
