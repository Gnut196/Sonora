import SwiftUI

struct DynamicArtworkBackground: View {
    let song: Song?
    let isPlaying: Bool

    var body: some View {
        let primaryColor = Color(hex: song?.dominantColorHex ?? "#FF3F6D")
        let secondaryColor = Color(hex: song?.secondaryColorHex ?? "#1E1B4B")

        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !isPlaying)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate * 0.22
            GeometryReader { proxy in
                let w = proxy.size.width
                let h = proxy.size.height

                ZStack {
                    Color.black

                    if let song,
                       let uiImage = ArtworkCache.shared.image(forKey: song.artworkCacheKey, data: song.artworkData) {
                        Image(uiImage: uiImage)
                            .resizable()
                            .scaledToFill()
                            .frame(width: w * 1.4, height: h * 1.4)
                            .blur(radius: 75)
                            .opacity(0.48)
                            .scaleEffect(1.12 + 0.05 * sin(t))
                    }

                    // Fluid dynamic color orbs simulating an Apple Music mesh gradient on OLED
                    Circle()
                        .fill(primaryColor.opacity(0.75))
                        .frame(width: w * 0.95, height: w * 0.95)
                        .blur(radius: 95)
                        .offset(
                            x: CGFloat(sin(t * 1.1)) * w * 0.22 - w * 0.14,
                            y: CGFloat(cos(t * 0.8)) * h * 0.12 - h * 0.22
                        )

                    Circle()
                        .fill(secondaryColor.opacity(0.72))
                        .frame(width: w * 0.9, height: w * 0.9)
                        .blur(radius: 105)
                        .offset(
                            x: CGFloat(cos(t * 0.9)) * w * 0.24 + w * 0.16,
                            y: CGFloat(sin(t * 0.7)) * h * 0.14 + h * 0.18
                        )

                    Circle()
                        .fill(primaryColor.opacity(0.42))
                        .frame(width: w * 0.7, height: w * 0.7)
                        .blur(radius: 85)
                        .offset(
                            x: CGFloat(sin(t * 0.6 + 2.0)) * w * 0.18,
                            y: CGFloat(cos(t * 0.85 + 1.0)) * h * 0.16
                        )

                    // Subtle OLED contrast scrim ensuring crisp legibility of white controls
                    LinearGradient(
                        colors: [
                            Color.black.opacity(0.28),
                            Color.black.opacity(0.40),
                            Color.black.opacity(0.72)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
                .animation(.easeInOut(duration: 0.9), value: song?.id)
            }
        }
        .ignoresSafeArea()
    }
}
