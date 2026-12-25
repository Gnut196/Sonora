import SwiftUI

struct ArtworkImageView: View {
    let song: Song
    var cornerRadius: CGFloat = 10
    var showBorder: Bool = true

    var body: some View {
        Group {
            if let uiImage = ArtworkCache.shared.image(forKey: song.artworkCacheKey, data: song.artworkData) {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFill()
            } else {
                fallbackGradient
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay {
            if showBorder {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.1), lineWidth: 0.6)
            }
        }
    }

    private var fallbackGradient: some View {
        let pair = (
            song.dominantColorHex ?? SonoraTheme.fallbackHexPair(for: song.title).0,
            song.secondaryColorHex ?? SonoraTheme.fallbackHexPair(for: song.title).1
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
                    .foregroundStyle(.white.opacity(0.88))
                    .shadow(color: .black.opacity(0.22), radius: 6, y: 3)
            }
        }
    }
}

struct PlaylistArtworkView: View {
    let playlist: Playlist
    var cornerRadius: CGFloat = 14

    var body: some View {
        Group {
            if let uiImage = ArtworkCache.shared.image(forKey: playlist.coverCacheKey, data: playlist.coverArtworkData) {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFill()
            } else {
                mosaicOrPlaceholder
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(Color.white.opacity(0.1), lineWidth: 0.6)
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
            let pair = SonoraTheme.fallbackHexPair(for: playlist.name)
            GeometryReader { proxy in
                ZStack {
                    LinearGradient(
                        colors: [Color(hex: pair.0).opacity(0.9), Color(hex: pair.1)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    Image(systemName: "music.note.list")
                        .font(.system(size: min(proxy.size.width, proxy.size.height) * 0.34, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.88))
                }
            }
        }
    }
}

struct NowPlayingEqualizerBars: View {
    let isPlaying: Bool
    var color: Color = .white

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
