import Foundation
import SwiftUI

enum RepeatMode: String, CaseIterable, Codable, Identifiable {
    case off
    case all
    case one

    var id: String { rawValue }

    var next: RepeatMode {
        switch self {
        case .off: return .all
        case .all: return .one
        case .one: return .off
        }
    }

    var systemImage: String {
        switch self {
        case .off: return "repeat"
        case .all: return "repeat"
        case .one: return "repeat.1"
        }
    }

    var label: String {
        switch self {
        case .off: return "Tắt lặp lại"
        case .all: return "Lặp danh sách"
        case .one: return "Lặp 1 bài"
        }
    }
}

enum LibraryFilter: String, CaseIterable, Identifiable {
    case recentlyAdded = "Mới thêm"
    case titleAZ = "Tên A-Z"
    case artist = "Nghệ sĩ"
    case favorites = "Yêu thích"
    case recentlyPlayed = "Nghe gần đây"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .recentlyAdded: return "clock.arrow.circlepath"
        case .titleAZ: return "textformat.abc"
        case .artist: return "music.mic"
        case .favorites: return "heart.fill"
        case .recentlyPlayed: return "play.circle"
        }
    }
}

enum SleepTimerOption: Hashable, Identifiable {
    case off
    case minutes(Int)
    case endOfTrack

    var id: String {
        switch self {
        case .off: return "off"
        case .minutes(let mins): return "min_\(mins)"
        case .endOfTrack: return "end_of_track"
        }
    }

    var title: String {
        switch self {
        case .off: return "Tắt hẹn giờ"
        case .minutes(let mins): return "\(mins) phút"
        case .endOfTrack: return "Hết bài này"
        }
    }

    static var presets: [SleepTimerOption] {
        [.minutes(15), .minutes(30), .minutes(45), .minutes(60), .endOfTrack]
    }
}

enum AppAppearanceMode: String, CaseIterable, Identifiable {
    case dark = "Tối (OLED)"
    case system = "Hệ thống"
    case light = "Sáng"

    var id: String { rawValue }

    var colorScheme: ColorScheme? {
        switch self {
        case .dark: return .dark
        case .system: return nil
        case .light: return .light
        }
    }
}

struct LyricLine: Identifiable, Hashable {
    let id: UUID
    let time: TimeInterval?
    let text: String

    init(id: UUID = UUID(), time: TimeInterval?, text: String) {
        self.id = id
        self.time = time
        self.text = text
    }
}

struct ParsedLyrics: Equatable {
    let lines: [LyricLine]
    let isSynchronized: Bool
    let sourceLabel: String

    var isEmpty: Bool {
        lines.isEmpty
    }
}

struct FolderNode: Identifiable, Hashable {
    let id: String
    let name: String
    let relativePath: String
    let songCount: Int
    let directSongCount: Int
    let subfolderCount: Int
}

struct ImportSummary: Equatable {
    let addedCount: Int
    let skippedDuplicateCount: Int
    let failedCount: Int
    let removedMissingCount: Int

    var message: String {
        var parts: [String] = []
        if addedCount > 0 {
            parts.append("Đã thêm \(addedCount) bài hát")
        }
        if skippedDuplicateCount > 0 {
            parts.append("bỏ qua \(skippedDuplicateCount) trùng lặp")
        }
        if removedMissingCount > 0 {
            parts.append("dọn \(removedMissingCount) file đã xóa")
        }
        if failedCount > 0 {
            parts.append("\(failedCount) file lỗi")
        }
        return parts.isEmpty ? "Thư viện đã được đồng bộ mới nhất." : parts.joined(separator: ", ") + "."
    }
}

enum SonoraTab: Int, CaseIterable, Hashable {
    case library = 0
    case playlists = 1
    case folders = 2
    case search = 3

    var title: String {
        switch self {
        case .library: return "Thư viện"
        case .playlists: return "Playlist"
        case .folders: return "Thư mục"
        case .search: return "Tìm kiếm"
        }
    }

    var systemImage: String {
        switch self {
        case .library: return "music.note.list"
        case .playlists: return "square.stack.fill"
        case .folders: return "folder.fill"
        case .search: return "magnifyingglass"
        }
    }
}
