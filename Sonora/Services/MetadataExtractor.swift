import Foundation
import AVFoundation

struct ExtractedTrackMetadata: Sendable {
    let title: String
    let artist: String
    let album: String
    let duration: TimeInterval
    let artworkData: Data?
    let embeddedLyrics: String?
    let dominantColorHex: String
    let secondaryColorHex: String
}

enum MetadataExtractor {
    static func extract(from url: URL, folderHint: String? = nil) async -> ExtractedTrackMetadata {
        let asset = AVURLAsset(url: url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])

        var durationSeconds: TimeInterval = 0
        var title: String?
        var artist: String?
        var album: String?
        var rawArtworkData: Data?
        var embeddedLyrics: String?

        do {
            let (cmDuration, commonMetadata, allMetadata) = try await asset.load(.duration, .commonMetadata, .metadata)

            if cmDuration.isNumeric && cmDuration.seconds.isFinite && cmDuration.seconds > 0 {
                durationSeconds = cmDuration.seconds
            }

            for item in commonMetadata {
                guard let commonKey = item.commonKey else { continue }
                switch commonKey {
                case .commonKeyTitle:
                    if title == nil, let value = try? await item.load(.stringValue) {
                        let cleaned = value.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !cleaned.isEmpty { title = cleaned }
                    }
                case .commonKeyArtist:
                    if artist == nil, let value = try? await item.load(.stringValue) {
                        let cleaned = value.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !cleaned.isEmpty { artist = cleaned }
                    }
                case .commonKeyAlbumName:
                    if album == nil, let value = try? await item.load(.stringValue) {
                        let cleaned = value.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !cleaned.isEmpty { album = cleaned }
                    }
                case .commonKeyArtwork:
                    if rawArtworkData == nil, let data = try? await item.load(.dataValue), !data.isEmpty {
                        rawArtworkData = data
                    }
                default:
                    break
                }
            }

            // Fallback & deep scan across format-specific metadata (ID3, iTunes, Vorbis/FLAC, QuickTime)
            for item in allMetadata {
                let identifier = item.identifier
                let keyString = (item.key as? String)?.uppercased() ?? ""

                if artist == nil && (identifier == .id3MetadataOriginalArtist || identifier == .iTunesMetadataAlbumArtist) {
                    if let value = try? await item.load(.stringValue)?.trimmingCharacters(in: .whitespacesAndNewlines),
                       !value.isEmpty {
                        artist = value
                    }
                }

                if embeddedLyrics == nil {
                    let idRaw = identifier?.rawValue.lowercased() ?? ""
                    let isLyricsIdentifier =
                        identifier == .id3MetadataUnsynchronizedLyric ||
                        identifier == .iTunesMetadataLyrics ||
                        idRaw.contains("lyric") ||
                        keyString == "USLT" ||
                        keyString == "LYRICS" ||
                        keyString == "UNSYNCEDLYRICS" ||
                        keyString == "©LYR"

                    if isLyricsIdentifier,
                       let value = try? await item.load(.stringValue)?.trimmingCharacters(in: .whitespacesAndNewlines),
                       !value.isEmpty {
                        embeddedLyrics = value
                    }
                }

                if rawArtworkData == nil && (identifier == .id3MetadataAttachedPicture || identifier == .iTunesMetadataCoverArt) {
                    if let data = try? await item.load(.dataValue), !data.isEmpty {
                        rawArtworkData = data
                    }
                }
            }
        } catch {
            // Fall through gracefully to filename-based defaults if tags are malformed.
        }

        let fallbackTitle = url.deletingPathExtension().lastPathComponent
        let resolvedTitle = title ?? (fallbackTitle.isEmpty ? "Không có tiêu đề" : fallbackTitle)
        let resolvedArtist = artist ?? "Nghệ sĩ không xác định"

        let cleanedFolderAlbum: String? = {
            guard let folderHint, !folderHint.isEmpty, folderHint != "Music" else { return nil }
            let lastComponent = (folderHint as NSString).lastPathComponent
            return lastComponent.isEmpty ? nil : lastComponent
        }()
        let resolvedAlbum = album ?? cleanedFolderAlbum ?? "Album không xác định"

        let optimizedArtwork = rawArtworkData.flatMap { ArtworkCache.downscaleImageData($0) }
        let colorPair: (String, String)
        if let optimizedArtwork, let extracted = ColorExtractor.extractColors(from: optimizedArtwork) {
            colorPair = extracted
        } else {
            colorPair = SonoraTheme.fallbackHexPair(for: "\(resolvedTitle)-\(resolvedArtist)")
        }

        return ExtractedTrackMetadata(
            title: resolvedTitle,
            artist: resolvedArtist,
            album: resolvedAlbum,
            duration: durationSeconds,
            artworkData: optimizedArtwork,
            embeddedLyrics: embeddedLyrics,
            dominantColorHex: colorPair.0,
            secondaryColorHex: colorPair.1
        )
    }
}
