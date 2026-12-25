import Foundation
import SwiftData

@Model
final class PlaybackSession {
    var sessionKey: String
    var currentSongID: UUID?
    var currentTime: TimeInterval
    var isShuffled: Bool
    var repeatModeRaw: String
    var updatedAt: Date

    init(
        sessionKey: String = "primary",
        currentSongID: UUID? = nil,
        currentTime: TimeInterval = 0,
        isShuffled: Bool = false,
        repeatModeRaw: String = RepeatMode.off.rawValue,
        updatedAt: Date = .now
    ) {
        self.sessionKey = sessionKey
        self.currentSongID = currentSongID
        self.currentTime = currentTime
        self.isShuffled = isShuffled
        self.repeatModeRaw = repeatModeRaw
        self.updatedAt = updatedAt
    }
}

@Model
final class PersistedQueueItem {
    var id: UUID
    var orderIndex: Int
    var songID: UUID
    var isOriginalOrder: Bool

    init(
        id: UUID = UUID(),
        orderIndex: Int,
        songID: UUID,
        isOriginalOrder: Bool = false
    ) {
        self.id = id
        self.orderIndex = orderIndex
        self.songID = songID
        self.isOriginalOrder = isOriginalOrder
    }
}
