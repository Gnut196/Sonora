import SwiftUI
import UIKit

enum SonoraTheme {
    static let accent = Color(red: 0.98, green: 0.247, blue: 0.427)

    static let background = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark ? .black : .systemGroupedBackground
    })

    static let surface = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.085, green: 0.085, blue: 0.095, alpha: 1.0)
            : .secondarySystemGroupedBackground
    })

    static let elevatedSurface = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.13, green: 0.13, blue: 0.145, alpha: 1.0)
            : .tertiarySystemGroupedBackground
    })

    static let subtleBorder = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor.white.withAlphaComponent(0.09)
            : UIColor.black.withAlphaComponent(0.06)
    })

    /// Curated OLED-friendly aesthetic gradients for tracks without embedded artwork.
    static let fallbackPalettes: [(String, String)] = [
        ("#FF3F6D", "#3A1C71"),
        ("#00C6FB", "#005BEA"),
        ("#F857A6", "#FF5858"),
        ("#7F00FF", "#E100FF"),
        ("#11998E", "#38EF7D"),
        ("#FC466B", "#3F5EFB"),
        ("#F7971E", "#FFD200"),
        ("#4776E6", "#8E54E9"),
        ("#00B4DB", "#0083B0"),
        ("#ED213A", "#93291E"),
        ("#667EEA", "#764BA2"),
        ("#FF512F", "#DD2476")
    ]

    static func fallbackHexPair(for seed: String) -> (String, String) {
        var hash: UInt64 = 5381
        for byte in seed.utf8 {
            hash = ((hash << 5) &+ hash) &+ UInt64(byte)
        }
        let index = Int(hash % UInt64(fallbackPalettes.count))
        return fallbackPalettes[index]
    }
}

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        let r, g, b: Double
        switch cleaned.count {
        case 6:
            r = Double((value >> 16) & 0xFF) / 255.0
            g = Double((value >> 8) & 0xFF) / 255.0
            b = Double(value & 0xFF) / 255.0
        default:
            r = 0.25
            g = 0.25
            b = 0.35
        }
        self.init(red: r, green: g, blue: b)
    }
}

extension UIColor {
    var hexString: String {
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(
            format: "#%02X%02X%02X",
            Int(max(0, min(255, round(r * 255)))),
            Int(max(0, min(255, round(g * 255)))),
            Int(max(0, min(255, round(b * 255))))
        )
    }

    convenience init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        let r = CGFloat((value >> 16) & 0xFF) / 255.0
        let g = CGFloat((value >> 8) & 0xFF) / 255.0
        let b = CGFloat(value & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b, alpha: 1.0)
    }
}
