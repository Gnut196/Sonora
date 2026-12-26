import SwiftUI
import UIKit

struct PersonalAmbientBackground: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(PersonalizationManager.self) private var personalization

    var body: some View {
        ZStack {
            MuzicTheme.background

            if personalization.isAmbientBackgroundEnabled,
               let uiImage = personalization.personalUIImage {
                GeometryReader { proxy in
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFill()
                        .frame(width: proxy.size.width, height: proxy.size.height, alignment: .top)
                        .blur(radius: personalization.ambientBlurRadius)
                        .scaleEffect(1.12)
                        .clipped()
                }

                // Warm OLED film veil preserving legibility across both Dark & Light modes
                if colorScheme == .dark {
                    LinearGradient(
                        colors: [
                            Color(hex: MuzicTheme.oledDarkHex).opacity(min(0.92, personalization.ambientDimOpacity)),
                            Color(hex: MuzicTheme.mossGreenHex).opacity(min(0.88, personalization.ambientDimOpacity * 0.85)),
                            Color(hex: MuzicTheme.oledDarkHex).opacity(min(0.96, personalization.ambientDimOpacity + 0.16))
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                } else {
                    Color(hex: "#F6F2EA")
                        .opacity(min(0.90, max(0.72, personalization.ambientDimOpacity + 0.12)))
                }
            }
        }
        .ignoresSafeArea()
        .id("ambient_\(personalization.customImageVersion)")
    }
}
