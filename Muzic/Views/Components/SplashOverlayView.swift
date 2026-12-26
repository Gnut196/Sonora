import SwiftUI
import UIKit

struct SplashOverlayView: View {
    @Environment(PersonalizationManager.self) private var personalization

    var body: some View {
        ZStack {
            Color(hex: MuzicTheme.oledDarkHex)

            if let uiImage = personalization.personalUIImage {
                GeometryReader { proxy in
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFill()
                        .frame(width: proxy.size.width, height: proxy.size.height, alignment: .top)
                        .clipped()
                }
            }

            // Warm dark cinematic film overlay keeping faces visible at upper center
            LinearGradient(
                stops: [
                    .init(color: Color(hex: MuzicTheme.oledDarkHex).opacity(0.45), location: 0.0),
                    .init(color: Color(hex: MuzicTheme.oledDarkHex).opacity(0.18), location: 0.35),
                    .init(color: Color(hex: MuzicTheme.oledDarkHex).opacity(0.58), location: 0.68),
                    .init(color: Color(hex: MuzicTheme.oledDarkHex).opacity(0.94), location: 1.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            VStack(spacing: 12) {
                Spacer()

                HStack(spacing: 10) {
                    Image(systemName: "waveform")
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(MuzicTheme.warmGold)

                    Text("Muzic")
                        .font(.system(size: 42, weight: .bold, design: .serif))
                        .tracking(1.6)
                        .foregroundStyle(MuzicTheme.warmCream)
                }
                .shadow(color: .black.opacity(0.5), radius: 14, y: 6)

                Text("Âm thanh của riêng bạn")
                    .font(.subheadline.weight(.medium))
                    .tracking(0.8)
                    .foregroundStyle(MuzicTheme.warmCream.opacity(0.76))

                Spacer().frame(height: 82)
            }
            .padding(.horizontal, 28)
        }
        .ignoresSafeArea()
    }
}
