import UIKit
import ImageIO

final class ArtworkCache {
    static let shared = ArtworkCache()

    private let cache = NSCache<NSString, UIImage>()

    private init() {
        cache.countLimit = 220
        cache.totalCostLimit = 64 * 1024 * 1024 // 64 MB
    }

    func image(forKey key: String, data: Data?) -> UIImage? {
        let nsKey = key as NSString
        if let cached = cache.object(forKey: nsKey) {
            return cached
        }
        guard let data, let decoded = UIImage(data: data) else {
            return nil
        }
        let cost = Int(decoded.size.width * decoded.size.height * decoded.scale * decoded.scale * 4)
        cache.setObject(decoded, forKey: nsKey, cost: cost)
        return decoded
    }

    func invalidate(key: String) {
        cache.removeObject(forKey: key as NSString)
    }

    func clearAll() {
        cache.removeAllObjects()
    }

    /// Memory-safe downscaling via ImageIO without decoding full-resolution bitmaps into RAM.
    static func downscaleImageData(_ data: Data, maxPixelSize: Int = 640, compressionQuality: CGFloat = 0.84) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            return nil
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        return UIImage(cgImage: cgImage).jpegData(compressionQuality: compressionQuality)
    }

    /// Renders a clean gradient artwork image for Lock Screen / Dynamic Island when a song has no embedded cover.
    static func renderPlaceholderArtwork(
        primaryHex: String,
        secondaryHex: String,
        size: CGSize = CGSize(width: 600, height: 600)
    ) -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { context in
            let cgContext = context.cgContext

            let colors = [UIColor(hex: primaryHex).cgColor, UIColor(hex: secondaryHex).cgColor] as CFArray
            if let gradient = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: colors,
                locations: [0.0, 1.0]
            ) {
                cgContext.drawLinearGradient(
                    gradient,
                    start: CGPoint(x: 0, y: 0),
                    end: CGPoint(x: size.width, y: size.height),
                    options: []
                )
            }

            let config = UIImage.SymbolConfiguration(pointSize: size.width * 0.34, weight: .semibold)
            if let note = UIImage(systemName: "music.note", withConfiguration: config)?
                .withTintColor(.white.withAlphaComponent(0.9), renderingMode: .alwaysOriginal) {
                let noteSize = note.size
                let drawRect = CGRect(
                    x: (size.width - noteSize.width) / 2,
                    y: (size.height - noteSize.height) / 2,
                    width: noteSize.width,
                    height: noteSize.height
                )
                note.draw(in: drawRect)
            }
        }
    }
}

enum ColorExtractor {
    /// Extracts vibrant primary and secondary hex colors from artwork for dynamic OLED backgrounds.
    static func extractColors(from imageData: Data) -> (primary: String, secondary: String)? {
        guard let uiImage = UIImage(data: imageData), let cgImage = uiImage.cgImage else {
            return nil
        }

        let width = 16
        let height = 16
        let bytesPerPixel = 4
        let bytesPerRow = width * bytesPerPixel
        var pixelBuffer = [UInt8](repeating: 0, count: width * height * bytesPerPixel)

        guard let context = CGContext(
            data: &pixelBuffer,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }

        context.interpolationQuality = .low
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

        struct Candidate {
            let r: CGFloat
            let g: CGFloat
            let b: CGFloat
            let saturation: CGFloat
            let brightness: CGFloat
            let hue: CGFloat
            let score: CGFloat
        }

        var topCandidates: [Candidate] = []
        var bottomCandidates: [Candidate] = []

        for y in 0..<height {
            for x in 0..<width {
                let offset = (y * width + x) * bytesPerPixel
                let r = CGFloat(pixelBuffer[offset]) / 255.0
                let g = CGFloat(pixelBuffer[offset + 1]) / 255.0
                let b = CGFloat(pixelBuffer[offset + 2]) / 255.0

                var h: CGFloat = 0
                var s: CGFloat = 0
                var v: CGFloat = 0
                var a: CGFloat = 0
                UIColor(red: r, green: g, blue: b, alpha: 1.0).getHue(&h, saturation: &s, brightness: &v, alpha: &a)

                // Favor vibrant mid-bright colors that look rich on OLED dark backdrops
                let brightnessPenalty: CGFloat = (v < 0.14 || v > 0.94) ? 0.25 : 1.0
                let score = (s * 0.72 + v * 0.28) * brightnessPenalty

                let candidate = Candidate(r: r, g: g, b: b, saturation: s, brightness: v, hue: h, score: score)
                if y < height / 2 {
                    topCandidates.append(candidate)
                } else {
                    bottomCandidates.append(candidate)
                }
            }
        }

        let allSorted = (topCandidates + bottomCandidates).sorted { $0.score > $1.score }
        guard let bestPrimary = allSorted.first else { return nil }

        // Choose a contrasting secondary color with distinct hue if possible
        let bestSecondary = allSorted.first { candidate in
            let hueDistance = min(abs(candidate.hue - bestPrimary.hue), 1.0 - abs(candidate.hue - bestPrimary.hue))
            return hueDistance > 0.12 && candidate.brightness > 0.15
        } ?? bottomCandidates.max(by: { $0.score < $1.score }) ?? bestPrimary

        let primaryColor = adjustForOLED(r: bestPrimary.r, g: bestPrimary.g, b: bestPrimary.b)
        let secondaryColor = adjustForOLED(r: bestSecondary.r, g: bestSecondary.g, b: bestSecondary.b)

        return (primaryColor.hexString, secondaryColor.hexString)
    }

    private static func adjustForOLED(r: CGFloat, g: CGFloat, b: CGFloat) -> UIColor {
        var h: CGFloat = 0
        var s: CGFloat = 0
        var v: CGFloat = 0
        var a: CGFloat = 0
        UIColor(red: r, green: g, blue: b, alpha: 1).getHue(&h, saturation: &s, brightness: &v, alpha: &a)

        let tunedS = min(1.0, max(s, 0.28))
        let tunedV = min(0.78, max(v, 0.28))
        return UIColor(hue: h, saturation: tunedS, brightness: tunedV, alpha: 1.0)
    }
}
