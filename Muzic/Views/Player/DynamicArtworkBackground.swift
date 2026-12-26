import SwiftUI
import UIKit

struct DynamicArtworkBackground: View {
    @Environment(PersonalizationManager.self) private var personalization

    let track: PlaybackTrack?
    let isPlaying: Bool

    private var shouldUsePersonalBackdrop: Bool {
        if personalization.alwaysUseInNowPlaying {
            return personalization.personalUIImage != nil
        }
        guard let track else { return personalization.personalUIImage != nil }
        switch track {
        case .local(let song):
            return !song.hasEmbeddedOrSavedArtwork && personalization.personalUIImage != nil
        case .online:
            return false
        }
    }

    var body: some View {
        let primaryColor = Color(hex: track?.dominantColorHex ?? MuzicTheme.mossGreenHex)
        let secondaryColor = Color(hex: track?.secondaryColorHex ?? MuzicTheme.warmBrownHex)

        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !isPlaying)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate * 0.20
            GeometryReader { proxy in
                let w = proxy.size.width
                let h = proxy.size.height

                ZStack {
                    Color(hex: MuzicTheme.oledDarkHex)

                    if shouldUsePersonalBackdrop, let personalImage = personalization.personalUIImage {
                        Image(uiImage: personalImage)
                            .resizable()
                            .scaledToFill()
                            .frame(width: w, height: h, alignment: .top)
                            .blur(radius: max(18, personalization.ambientBlurRadius))
                            .scaleEffect(1.12 + 0.03 * sin(t))
                            .clipped()
                    } else if let backdropImage = trackBackdropUIImage {
                        Image(uiImage: backdropImage)
                            .resizable()
                            .scaledToFill()
                            .frame(width: w * 1.35, height: h * 1.35)
                            .blur(radius: 72)
                            .opacity(0.52)
                            .scaleEffect(1.10 + 0.04 * sin(t))
                    }

                    Circle()
                        .fill(primaryColor.opacity(shouldUsePersonalBackdrop ? 0.32 : 0.68))
                        .frame(width: w * 0.92, height: w * 0.92)
                        .blur(radius: 95)
                        .offset(
                            x: CGFloat(sin(t * 1.1)) * w * 0.20 - w * 0.14,
                            y: CGFloat(cos(t * 0.8)) * h * 0.10 - h * 0.20
                        )

                    Circle()
                        .fill(secondaryColor.opacity(shouldUsePersonalBackdrop ? 0.28 : 0.65))
                        .frame(width: w * 0.88, height: w * 0.88)
                        .blur(radius: 105)
                        .offset(
                            x: CGFloat(cos(t * 0.9)) * w * 0.22 + w * 0.16,
                            y: CGFloat(sin(t * 0.7)) * h * 0.12 + h * 0.18
                        )

                    LinearGradient(
                        colors: [
                            Color(hex: MuzicTheme.oledDarkHex).opacity(0.36),
                            Color(hex: MuzicTheme.oledDarkHex).opacity(0.48),
                            Color(hex: MuzicTheme.oledDarkHex).opacity(0.82)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
                .frame(width: w, height: h)
                .clipped()
                .animation(.easeInOut(duration: 0.85), value: track?.id)
            }
        }
        .ignoresSafeArea()
    }

    private var trackBackdropUIImage: UIImage? {
        guard let track else { return nil }
        switch track {
        case .local(let song):
            return ArtworkCache.shared.image(forKey: song.artworkCacheKey, data: song.resolvedArtworkData)
        case .online(let online):
            return ArtworkCache.shared.cachedImage(forKey: "online_thumb_\(online.videoID)")
        }
    }
}
