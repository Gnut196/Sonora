import Foundation

enum LRCParser {
    /// Loads lyrics for a song by first checking a sibling `.lrc` file in the same directory,
    /// then falling back to embedded ID3/iTunes lyrics stored on the song.
    static func loadLyrics(for song: Song) -> ParsedLyrics {
        let audioURL = song.fileURL
        let lrcURL = audioURL.deletingPathExtension().appendingPathExtension("lrc")

        if FileManager.default.fileExists(atPath: lrcURL.path),
           let rawLRC = readTextFile(at: lrcURL) {
            let parsed = parse(rawLRC, sourceLabel: "Tệp .lrc")
            if !parsed.isEmpty {
                return parsed
            }
        }

        if let embedded = song.embeddedLyrics, !embedded.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return parse(embedded, sourceLabel: "Metadata bài hát")
        }

        return ParsedLyrics(lines: [], isSynchronized: false, sourceLabel: "")
    }

    static func parse(_ content: String, sourceLabel: String) -> ParsedLyrics {
        let normalized = content
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let rawLines = normalized.components(separatedBy: "\n")

        var offsetSeconds: TimeInterval = 0
        var timedLines: [LyricLine] = []
        var plainLines: [LyricLine] = []

        // Matches [mm:ss], [mm:ss.xx], [mm:ss.xxx], or [mm:ss:xx]
        let timestampPattern = #"\[(\d{1,3}):(\d{2})(?:[\.:](\d{1,3}))?\]"#
        let offsetPattern = #"^\[offset:\s*([+-]?\d+)\s*\]$"#
        let metadataTagPattern = #"^\[(ti|ar|al|au|by|re|ve|length):.*\]$"#

        let timestampRegex = try? NSRegularExpression(pattern: timestampPattern)
        let offsetRegex = try? NSRegularExpression(pattern: offsetPattern, options: [.caseInsensitive])
        let metadataRegex = try? NSRegularExpression(pattern: metadataTagPattern, options: [.caseInsensitive])

        for rawLine in rawLines {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty { continue }

            let fullRange = NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)

            if let offsetMatch = offsetRegex?.firstMatch(in: trimmed, range: fullRange),
               let valueRange = Range(offsetMatch.range(at: 1), in: trimmed),
               let milliseconds = Double(trimmed[valueRange]) {
                offsetSeconds = milliseconds / 1000.0
                continue
            }

            if metadataRegex?.firstMatch(in: trimmed, range: fullRange) != nil {
                continue
            }

            let matches = timestampRegex?.matches(in: trimmed, range: fullRange) ?? []
            if !matches.isEmpty {
                let textOnly = timestampRegex?.stringByReplacingMatches(
                    in: trimmed,
                    range: fullRange,
                    withTemplate: ""
                ).trimmingCharacters(in: .whitespaces) ?? ""

                guard !textOnly.isEmpty else { continue }

                for match in matches {
                    guard
                        let minRange = Range(match.range(at: 1), in: trimmed),
                        let secRange = Range(match.range(at: 2), in: trimmed),
                        let minutes = Double(trimmed[minRange]),
                        let seconds = Double(trimmed[secRange])
                    else { continue }

                    var fraction: Double = 0
                    if match.range(at: 3).location != NSNotFound,
                       let fracRange = Range(match.range(at: 3), in: trimmed) {
                        let fracString = String(trimmed[fracRange])
                        if let rawFrac = Double(fracString) {
                            switch fracString.count {
                            case 1: fraction = rawFrac / 10.0
                            case 2: fraction = rawFrac / 100.0
                            default: fraction = rawFrac / 1000.0
                            }
                        }
                    }

                    let totalTime = max(0, minutes * 60.0 + seconds + fraction + offsetSeconds)
                    timedLines.append(LyricLine(time: totalTime, text: textOnly))
                }
            } else {
                plainLines.append(LyricLine(time: nil, text: trimmed))
            }
        }

        if !timedLines.isEmpty {
            timedLines.sort { ($0.time ?? 0) < ($1.time ?? 0) }
            return ParsedLyrics(lines: timedLines, isSynchronized: true, sourceLabel: sourceLabel)
        }

        return ParsedLyrics(lines: plainLines, isSynchronized: false, sourceLabel: sourceLabel)
    }

    private static func readTextFile(at url: URL) -> String? {
        if let utf8 = try? String(contentsOf: url, encoding: .utf8) {
            return utf8
        }
        if let utf16 = try? String(contentsOf: url, encoding: .utf16) {
            return utf16
        }
        if let latin = try? String(contentsOf: url, encoding: .isoLatin1) {
            return latin
        }
        return nil
    }
}
