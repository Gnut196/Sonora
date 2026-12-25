import SwiftUI
import UIKit

enum MuzicTheme {
    // Signature warm film palette inspired by personal_bg.jpg
    static let oledDarkHex = "#0D110F"
    static let mossGreenHex = "#24342C"
    static let warmCreamHex = "#EDE5D5"
    static let warmBrownHex = "#4A3528"
    static let warmGoldHex = "#D7B47A"

    static let mossGreen = Color(hex: mossGreenHex)
    static let warmCream = Color(hex: warmCreamHex)
    static let warmBrown = Color(hex: warmBrownHex)
    static let warmGold = Color(hex: warmGoldHex)

    /// Primary interactive accent tuned for both OLED Dark and Light modes.
    static let accent = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(hex: "#E4C590")
            : UIColor(hex: "#24342C")
    })

    static let onAccent = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(hex: "#0D110F")
            : UIColor(hex: "#EDE5D5")
    })

    static let background = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(hex: "#0D110F")
            : UIColor(hex: "#F6F2EA")
    })

    static let surface = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.11, green: 0.145, blue: 0.125, alpha: 0.88)
            : UIColor(red: 0.99, green: 0.975, blue: 0.945, alpha: 0.92)
    })

    static let elevatedSurface = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(hex: "#24342C").withAlphaComponent(0.75)
            : UIColor(hex: "#E6DDD0").withAlphaComponent(0.85)
    })

    static let subtleBorder = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(hex: "#EDE5D5").withAlphaComponent(0.12)
            : UIColor(hex: "#4A3528").withAlphaComponent(0.10)
    })

    /// Curated warm film & botanical palettes harmonized with personal_bg.jpg.
    static let fallbackPalettes: [(String, String)] = [
        ("#24342C", "#4A3528"),
        ("#354A3E", "#221914"),
        ("#5A4232", "#1C2922"),
        ("#6B523E", "#2C3D34"),
        ("#2E4438", "#5C4030"),
        ("#463529", "#1E2B24"),
        ("#7A5F47", "#26362E"),
        ("#3B4E43", "#4E382B")
    ]

    static func fallbackHexPair(for seed: String) -> (String, String) {
        var hash: UInt64 = 5381
        for byte in seed.utf8 {
            hash = ((hash << 5) &+ hash) &+ UInt64(byte)
        }
        let index = Int(hash % UInt64(fallbackPalettes.count))
        return fallbackPalettes[index]
    }

    static var timeBasedGreeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 5..<12:
            return "Chào buổi sáng"
        case 12..<18:
            return "Chào buổi chiều"
        default:
            return "Chào buổi tối"
        }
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
            r = 0.14
            g = 0.20
            b = 0.17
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
