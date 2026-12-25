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
}
