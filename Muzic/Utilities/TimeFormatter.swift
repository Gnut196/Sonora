import Foundation

enum TimeFormatter {
    static func format(_ seconds: TimeInterval) -> String {
        guard seconds.isFinite && !seconds.isNaN else { return "0:00" }
        let clamped = max(0, Int(seconds.rounded(.down)))
        let hours = clamped / 3600
        let minutes = (clamped % 3600) / 60
        let secs = clamped % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%d:%02d", minutes, secs)
    }

    static func formatRemaining(current: TimeInterval, duration: TimeInterval) -> String {
        let remaining = max(0, duration - current)
        return "-\(format(remaining))"
    }

    static func formatTotalDuration(_ seconds: TimeInterval) -> String {
        let clamped = max(0, Int(seconds))
        let hours = clamped / 3600
        let minutes = (clamped % 3600) / 60
        if hours > 0 {
            return "\(hours) giờ \(minutes) phút"
        }
        return "\(max(1, minutes)) phút"
    }

    static func formatFileSize(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    /// Parses YouTube duration labels such as "3:45" or "1:04:12" into seconds.
    /// Returns nil for empty strings or live labels ("LIVE", "SHORTS").
    static func parseDurationText(_ text: String?) -> TimeInterval? {
        guard let text else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.contains(":") else { return nil }
        let parts = trimmed.split(separator: ":").compactMap { Int($0) }
        switch parts.count {
        case 2:
            let total = parts[0] * 60 + parts[1]
            return total > 0 ? TimeInterval(total) : nil
        case 3:
            let total = parts[0] * 3600 + parts[1] * 60 + parts[2]
            return total > 0 ? TimeInterval(total) : nil
        default:
            return nil
        }
    }
}
