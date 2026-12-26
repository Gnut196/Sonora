import SwiftUI
import UIKit

struct ArtworkImageView: View {
    @Environment(PersonalizationManager.self) private var personalization

    let song: Song
    var cornerRadius: CGFloat = 10
    var showBorder: Bool = true

    var body: some View {
        Color.clear
            .overlay {
                if let uiImage = ArtworkCache.shared.image(forKey: song.artworkCacheKey, data: song.resolvedArtworkData) {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFill()
                } else if personalization.useAsFallbackArtwork, let personalImage = personalization.personalUIImage {
                    Color.clear
                        .overlay(alignment: .top) {
                            Image(uiImage: personalImage)
                                .resizable()
                                .scaledToFill()
                        }
                        .overlay {
                            LinearGradient(
                                colors: [Color.clear, Color(hex: MuzicTheme.oledDarkHex).opacity(0.38)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        }
                } else {
                    fallbackGradient
                }
            }
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay {
                if showBorder {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(MuzicTheme.warmCream.opacity(0.14), lineWidth: 0.6)
                }
            }
            .id("\(song.artworkCacheKey)_\(personalization.customImageVersion)_\(personalization.useAsFallbackArtwork)")
    }

    private var fallbackGradient: some View {
        let pair = (
            song.dominantColorHex ?? MuzicTheme.fallbackHexPair(for: song.title).0,
            song.secondaryColorHex ?? MuzicTheme.fallbackHexPair(for: song.title).1
        )
        return GeometryReader { proxy in
            ZStack {
                LinearGradient(
                    colors: [Color(hex: pair.0), Color(hex: pair.1)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                Image(systemName: "music.note")
                    .font(.system(size: min(proxy.size.width, proxy.size.height) * 0.36, weight: .semibold))
                    .foregroundStyle(MuzicTheme.warmCream.opacity(0.9))
                    .shadow(color: .black.opacity(0.25), radius: 6, y: 3)
            }
        }
    }
}

struct TrackArtworkView: View {
    let track: PlaybackTrack
    var cornerRadius: CGFloat = 10
    var showBorder: Bool = true

    var body: some View {
        switch track {
        case .local(let song):
            ArtworkImageView(song: song, cornerRadius: cornerRadius, showBorder: showBorder)
        case .online(let onlineTrack):
            OnlineThumbnailView(url: onlineTrack.bestThumbnailURL, seed: onlineTrack.videoID, cornerRadius: cornerRadius, showBorder: showBorder)
        }
    }
}

struct OnlineThumbnailView: View {
    let url: URL?
    let seed: String
    var cornerRadius: CGFloat = 10
    var showBorder: Bool = true

    var body: some View {
        Color.clear
            .overlay {
                if let cached = ArtworkCache.shared.cachedImage(forKey: "online_thumb_\(seed)") {
                    Image(uiImage: cached)
                        .resizable()
                        .scaledToFill()
                } else if let url {
                    AsyncImage(url: url, transaction: Transaction(animation: .easeInOut(duration: 0.2))) { phase in
                        switch phase {
                        case .success(let image):
                            image
                                .resizable()
                                .scaledToFill()
                        default:
                            placeholder
                        }
                    }
                } else {
                    placeholder
                }
            }
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay {
                if showBorder {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(MuzicTheme.warmCream.opacity(0.14), lineWidth: 0.6)
                }
            }
    }

    private var placeholder: some View {
        let pair = MuzicTheme.fallbackHexPair(for: seed)
        return ZStack {
            LinearGradient(
                colors: [Color(hex: pair.0), Color(hex: pair.1)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Image(systemName: "play.rectangle.fill")
                .font(.title3)
                .foregroundStyle(MuzicTheme.warmCream.opacity(0.75))
        }
    }
}

struct PlaylistArtworkView: View {
    let playlist: Playlist
    var cornerRadius: CGFloat = 14

    var body: some View {
        Color.clear
            .overlay {
                if let uiImage = ArtworkCache.shared.image(forKey: playlist.coverCacheKey, data: playlist.coverArtworkData) {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFill()
                } else {
                    mosaicOrPlaceholder
                }
            }
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(MuzicTheme.warmCream.opacity(0.14), lineWidth: 0.6)
            }
    }

    @ViewBuilder
    private var mosaicOrPlaceholder: some View {
        let songs = playlist.orderedSongs
        if songs.count >= 4 {
            VStack(spacing: 1) {
                HStack(spacing: 1) {
                    ArtworkImageView(song: songs[0], cornerRadius: 0, showBorder: false)
                    ArtworkImageView(song: songs[1], cornerRadius: 0, showBorder: false)
                }
                HStack(spacing: 1) {
                    ArtworkImageView(song: songs[2], cornerRadius: 0, showBorder: false)
                    ArtworkImageView(song: songs[3], cornerRadius: 0, showBorder: false)
                }
            }
        } else if let first = songs.first {
            ArtworkImageView(song: first, cornerRadius: 0, showBorder: false)
        } else {
            let pair = MuzicTheme.fallbackHexPair(for: playlist.name)
            GeometryReader { proxy in
                ZStack {
                    LinearGradient(
                        colors: [Color(hex: pair.0), Color(hex: pair.1)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    Image(systemName: "music.note.list")
                        .font(.system(size: min(proxy.size.width, proxy.size.height) * 0.34, weight: .semibold))
                        .foregroundStyle(MuzicTheme.warmCream.opacity(0.88))
                }
            }
        }
    }
}

struct NowPlayingEqualizerBars: View {
    let isPlaying: Bool
    var color: Color = MuzicTheme.warmCream

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !isPlaying)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            HStack(alignment: .bottom, spacing: 2.5) {
                bar(height: isPlaying ? 0.35 + 0.65 * abs(sin(t * 5.2)) : 0.25)
                bar(height: isPlaying ? 0.30 + 0.70 * abs(sin(t * 6.8 + 1.1)) : 0.45)
                bar(height: isPlaying ? 0.35 + 0.65 * abs(sin(t * 4.5 + 2.3)) : 0.30)
            }
        }
        .frame(width: 15, height: 14, alignment: .bottom)
    }

    private func bar(height fraction: Double) -> some View {
        Capsule(style: .continuous)
            .fill(color)
            .frame(width: 3, height: max(3, 14 * fraction))
    }
}
