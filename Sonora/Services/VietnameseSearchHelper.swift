import Foundation

enum VietnameseSearchHelper {
    /// Normalizes Vietnamese text into lowercase ASCII-friendly form without diacritics.
    /// Example: "Sơn Tùng M-TP - Lạc Trôi" -> "son tung m-tp - lac troi"
    static func normalize(_ input: String) -> String {
        guard !input.isEmpty else { return "" }
        let replacedD = input
            .replacingOccurrences(of: "đ", with: "d")
            .replacingOccurrences(of: "Đ", with: "d")

        return replacedD
            .folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: Locale(identifier: "vi_VN"))
            .lowercased()
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func makeSearchIndex(title: String, artist: String, album: String, fileName: String) -> String {
        normalize("\(title) \(artist) \(album) \(fileName)")
    }

    static func matches(normalizedTarget: String, query: String) -> Bool {
        let normalizedQuery = normalize(query)
        guard !normalizedQuery.isEmpty else { return true }
        let tokens = normalizedQuery.split(whereSeparator: \.isWhitespace)
        return tokens.allSatisfy { normalizedTarget.contains($0) }
    }
}
