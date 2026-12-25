import Foundation
import Observation
import UIKit

@MainActor
@Observable
final class PersonalizationManager {
    static let shared = PersonalizationManager()

    private enum Keys {
        static let ambientEnabled = "muzic_personal_ambient_enabled"
        static let blurRadius = "muzic_personal_blur_radius"
        static let dimOpacity = "muzic_personal_dim_opacity"
        static let alwaysUseInNowPlaying = "muzic_personal_now_playing_always"
        static let useAsFallbackArtwork = "muzic_personal_fallback_artwork"
    }

    var isAmbientBackgroundEnabled: Bool {
        didSet { UserDefaults.standard.set(isAmbientBackgroundEnabled, forKey: Keys.ambientEnabled) }
    }

    var ambientBlurRadius: Double {
        didSet { UserDefaults.standard.set(ambientBlurRadius, forKey: Keys.blurRadius) }
    }

    var ambientDimOpacity: Double {
        didSet { UserDefaults.standard.set(ambientDimOpacity, forKey: Keys.dimOpacity) }
    }

    var alwaysUseInNowPlaying: Bool {
        didSet { UserDefaults.standard.set(alwaysUseInNowPlaying, forKey: Keys.alwaysUseInNowPlaying) }
    }

    var useAsFallbackArtwork: Bool {
        didSet { UserDefaults.standard.set(useAsFallbackArtwork, forKey: Keys.useAsFallbackArtwork) }
    }

    private(set) var customImageVersion: Int = 0
    private(set) var hasCustomPhoto: Bool = false

    @ObservationIgnored private var cachedPersonalImage: UIImage?

    private static var customPhotoURL: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = appSupport.appendingPathComponent("MuzicPersonalization", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir.appendingPathComponent("custom_personal_bg.jpg")
    }

    private init() {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: Keys.ambientEnabled) == nil {
            defaults.set(true, forKey: Keys.ambientEnabled)
        }
        if defaults.object(forKey: Keys.blurRadius) == nil {
            defaults.set(28.0, forKey: Keys.blurRadius)
        }
        if defaults.object(forKey: Keys.dimOpacity) == nil {
            defaults.set(0.68, forKey: Keys.dimOpacity)
        }
        if defaults.object(forKey: Keys.alwaysUseInNowPlaying) == nil {
            defaults.set(false, forKey: Keys.alwaysUseInNowPlaying)
        }
        if defaults.object(forKey: Keys.useAsFallbackArtwork) == nil {
            defaults.set(true, forKey: Keys.useAsFallbackArtwork)
        }

        self.isAmbientBackgroundEnabled = defaults.bool(forKey: Keys.ambientEnabled)
        self.ambientBlurRadius = defaults.double(forKey: Keys.blurRadius)
        self.ambientDimOpacity = defaults.double(forKey: Keys.dimOpacity)
        self.alwaysUseInNowPlaying = defaults.bool(forKey: Keys.alwaysUseInNowPlaying)
        self.useAsFallbackArtwork = defaults.bool(forKey: Keys.useAsFallbackArtwork)
        self.hasCustomPhoto = FileManager.default.fileExists(atPath: Self.customPhotoURL.path)
        reloadPersonalImage()
    }

    var personalUIImage: UIImage? {
        if let cachedPersonalImage {
            return cachedPersonalImage
        }
        reloadPersonalImage()
        return cachedPersonalImage
    }

    func setCustomPersonalPhoto(rawData: Data) {
        let optimized = ArtworkCache.downscaleImageData(rawData, maxPixelSize: 1600, compressionQuality: 0.90) ?? rawData
        do {
            try optimized.write(to: Self.customPhotoURL, options: .atomic)
            hasCustomPhoto = true
            reloadPersonalImage()
            customImageVersion += 1
        } catch {
            // Keep previous photo on failure
        }
    }

    func resetToDefaultPhoto() {
        try? FileManager.default.removeItem(at: Self.customPhotoURL)
        hasCustomPhoto = false
        reloadPersonalImage()
        customImageVersion += 1
    }

    private func reloadPersonalImage() {
        if FileManager.default.fileExists(atPath: Self.customPhotoURL.path),
           let data = try? Data(contentsOf: Self.customPhotoURL),
           let custom = UIImage(data: data) {
            cachedPersonalImage = custom
        } else {
            cachedPersonalImage = UIImage(named: "PersonalBackground")
        }
    }
}
