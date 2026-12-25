import Foundation
import CryptoKit
import UniformTypeIdentifiers

struct PreparedSongImport: Sendable {
    let relativePath: String
    let folderPath: String
    let fileName: String
    let fileExtension: String
    let fileSize: Int64
    let contentHash: String
    let metadata: ExtractedTrackMetadata
}

struct FileImportResult: Sendable {
    let newSongs: [PreparedSongImport]
    let skippedDuplicates: Int
    let failedCount: Int
}

struct DocumentScanResult: Sendable {
    let newSongs: [PreparedSongImport]
    let relocatedPathsByHash: [String: (relativePath: String, folderPath: String, fileName: String)]
    let existingValidPaths: Set<String>
    let skippedDuplicates: Int
    let failedCount: Int
}

enum FileImportService {
    static let supportedExtensions: Set<String> = ["mp3", "m4a", "flac", "wav", "aac", "alac"]
    static let musicFolderName = "Music"

    static var documentsDirectory: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    static var musicDirectory: URL {
        documentsDirectory.appendingPathComponent(musicFolderName, isDirectory: true)
    }

    static var supportedImportTypes: [UTType] {
        var types: [UTType] = [.folder, .audio, .mp3, .mpeg4Audio, .wav]
        for ext in ["flac", "aac", "alac", "m4a"] {
            if let ut = UTType(filenameExtension: ext), !types.contains(ut) {
                types.append(ut)
            }
        }
        return types
    }

    /// Ensures `Documents/Music` exists so the app folder immediately appears in the iOS Files app.
    static func ensureMusicDirectoryExists() {
        let fm = FileManager.default
        if !fm.fileExists(atPath: musicDirectory.path) {
            try? fm.createDirectory(at: musicDirectory, withIntermediateDirectories: true)
        }
    }

    static func isSupportedAudioFile(_ url: URL) -> Bool {
        supportedExtensions.contains(url.pathExtension.lowercased())
    }

    /// Streaming SHA-256 hash using 64KB chunks so large lossless FLAC/WAV files never spike memory.
    static func computeSHA256(for url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }

        var hasher = SHA256()
        let chunkSize = 64 * 1024

        while true {
            var finished = false
            try autoreleasepool {
                let data = try handle.read(upToCount: chunkSize)
                if let data, !data.isEmpty {
                    hasher.update(data: data)
                } else {
                    finished = true
                }
            }
            if finished { break }
        }

        let digest = hasher.finalize()
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    /// Imports multiple files and/or folders picked through SwiftUI `fileImporter`.
    static func importPickedURLs(
        _ urls: [URL],
        existingHashes: Set<String>,
        onProgress: @escaping @Sendable (Double, String) -> Void
    ) async -> FileImportResult {
        ensureMusicDirectoryExists()

        var seenHashes = existingHashes
        var preparedSongs: [PreparedSongImport] = []
        var skippedDuplicates = 0
        var failedCount = 0

        // Discover all candidate files along with their security-scoped root URLs
        struct ImportCandidate {
            let fileURL: URL
            let targetSubfolder: String
            let scopedRootURL: URL
        }

        var candidates: [ImportCandidate] = []
        var activeScopedRoots: [URL] = []

        for url in urls {
            let granted = url.startAccessingSecurityScopedResource()
            if granted {
                activeScopedRoots.append(url)
            }

            let isDirectory = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            if isDirectory {
                let rootFolderName = sanitizeFolderComponent(url.lastPathComponent)
                let enumerator = FileManager.default.enumerator(
                    at: url,
                    includingPropertiesForKeys: [.isRegularFileKey, .isDirectoryKey],
                    options: [.skipsHiddenFiles, .skipsPackageDescendants]
                )
                while let childURL = enumerator?.nextObject() as? URL {
                    let isRegular = (try? childURL.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) ?? false
                    guard isRegular, isSupportedAudioFile(childURL) else { continue }

                    let relativeSubdir = computeRelativeSubdirectory(fileURL: childURL, rootDirectory: url)
                    let targetFolder = relativeSubdir.isEmpty
                        ? "\(musicFolderName)/\(rootFolderName)"
                        : "\(musicFolderName)/\(rootFolderName)/\(relativeSubdir)"

                    candidates.append(ImportCandidate(
                        fileURL: childURL,
                        targetSubfolder: targetFolder,
                        scopedRootURL: url
                    ))
                }
            } else if isSupportedAudioFile(url) {
                candidates.append(ImportCandidate(
                    fileURL: url,
                    targetSubfolder: musicFolderName,
                    scopedRootURL: url
                ))
            }
        }

        defer {
            for root in activeScopedRoots {
                root.stopAccessingSecurityScopedResource()
            }
        }

        let total = max(1, candidates.count)

        for (index, candidate) in candidates.enumerated() {
            let fileName = candidate.fileURL.lastPathComponent
            onProgress(Double(index) / Double(total), "Đang nhập: \(fileName)")

            do {
                let hash = try computeSHA256(for: candidate.fileURL)
                if seenHashes.contains(hash) {
                    skippedDuplicates += 1
                    continue
                }

                let destinationFolderURL = documentsDirectory.appendingPathComponent(candidate.targetSubfolder, isDirectory: true)
                try FileManager.default.createDirectory(at: destinationFolderURL, withIntermediateDirectories: true)

                let destinationURL = uniqueDestinationURL(in: destinationFolderURL, preferredFileName: fileName)
                try FileManager.default.copyItem(at: candidate.fileURL, to: destinationURL)

                // Automatically copy sibling .lrc lyrics file if it exists alongside the audio file
                copySiblingLRCIfPresent(sourceAudioURL: candidate.fileURL, destinationAudioURL: destinationURL)

                let fileSize = (try? destinationURL.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
                let relativePath = computeRelativePathFromDocuments(for: destinationURL)
                let folderPath = computeFolderPath(from: relativePath)
                let metadata = await MetadataExtractor.extract(from: destinationURL, folderHint: folderPath)

                seenHashes.insert(hash)
                preparedSongs.append(PreparedSongImport(
                    relativePath: relativePath,
                    folderPath: folderPath,
                    fileName: destinationURL.lastPathComponent,
                    fileExtension: destinationURL.pathExtension.lowercased(),
                    fileSize: fileSize,
                    contentHash: hash,
                    metadata: metadata
                ))
            } catch {
                failedCount += 1
            }
        }

        onProgress(1.0, "Hoàn tất nhập nhạc")
        return FileImportResult(
            newSongs: preparedSongs,
            skippedDuplicates: skippedDuplicates,
            failedCount: failedCount
        )
    }

    /// Recursively scans the app's entire `Documents/` directory to discover files copied via iOS Files app.
    static func scanAppDocuments(
        existingHashesToRelativePath: [String: String],
        onProgress: @escaping @Sendable (Double, String) -> Void
    ) async -> DocumentScanResult {
        ensureMusicDirectoryExists()

        let fm = FileManager.default
        let rootURL = documentsDirectory.standardizedFileURL
        var discoveredAudioURLs: [URL] = []

        if let enumerator = fm.enumerator(
            at: rootURL,
            includingPropertiesForKeys: [.isRegularFileKey, .isDirectoryKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) {
            while let fileURL = enumerator.nextObject() as? URL {
                let isRegular = (try? fileURL.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) ?? false
                if isRegular && isSupportedAudioFile(fileURL) {
                    discoveredAudioURLs.append(fileURL)
                }
            }
        }

        var knownHashes = Set(existingHashesToRelativePath.keys)
        var existingValidPaths = Set<String>()
        var relocatedPathsByHash: [String: (relativePath: String, folderPath: String, fileName: String)] = [:]
        var newSongs: [PreparedSongImport] = []
        var skippedDuplicates = 0
        var failedCount = 0

        let existingPathSet = Set(existingHashesToRelativePath.values)
        let total = max(1, discoveredAudioURLs.count)

        for (index, fileURL) in discoveredAudioURLs.enumerated() {
            let relativePath = computeRelativePathFromDocuments(for: fileURL)
            existingValidPaths.insert(relativePath)

            // Fast path: already tracked at this exact path
            if existingPathSet.contains(relativePath) {
                continue
            }

            onProgress(Double(index) / Double(total), "Đang quét: \(fileURL.lastPathComponent)")

            do {
                let hash = try computeSHA256(for: fileURL)
                let folderPath = computeFolderPath(from: relativePath)

                if let previousPath = existingHashesToRelativePath[hash] {
                    let previousURL = documentsDirectory.appendingPathComponent(previousPath)
                    if !fm.fileExists(atPath: previousURL.path) {
                        // User moved or renamed the file inside Files app: keep metadata, favorites, playlists!
                        relocatedPathsByHash[hash] = (relativePath, folderPath, fileURL.lastPathComponent)
                    } else {
                        skippedDuplicates += 1
                    }
                    continue
                }

                if knownHashes.contains(hash) {
                    skippedDuplicates += 1
                    continue
                }

                let fileSize = (try? fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
                let metadata = await MetadataExtractor.extract(from: fileURL, folderHint: folderPath)

                knownHashes.insert(hash)
                newSongs.append(PreparedSongImport(
                    relativePath: relativePath,
                    folderPath: folderPath,
                    fileName: fileURL.lastPathComponent,
                    fileExtension: fileURL.pathExtension.lowercased(),
                    fileSize: fileSize,
                    contentHash: hash,
                    metadata: metadata
                ))
            } catch {
                failedCount += 1
            }
        }

        onProgress(1.0, "Hoàn tất quét thư mục")
        return DocumentScanResult(
            newSongs: newSongs,
            relocatedPathsByHash: relocatedPathsByHash,
            existingValidPaths: existingValidPaths,
            skippedDuplicates: skippedDuplicates,
            failedCount: failedCount
        )
    }

    static func deleteDiskFile(at relativePath: String) {
        let url = documentsDirectory.appendingPathComponent(relativePath)
        try? FileManager.default.removeItem(at: url)
    }

    // MARK: - Helpers

    private static func copySiblingLRCIfPresent(sourceAudioURL: URL, destinationAudioURL: URL) {
        let sourceLRC = sourceAudioURL.deletingPathExtension().appendingPathExtension("lrc")
        guard FileManager.default.fileExists(atPath: sourceLRC.path) else { return }
        let destLRC = destinationAudioURL.deletingPathExtension().appendingPathExtension("lrc")
        if !FileManager.default.fileExists(atPath: destLRC.path) {
            try? FileManager.default.copyItem(at: sourceLRC, to: destLRC)
        }
    }

    private static func uniqueDestinationURL(in directory: URL, preferredFileName: String) -> URL {
        let fm = FileManager.default
        let candidate = directory.appendingPathComponent(preferredFileName)
        if !fm.fileExists(atPath: candidate.path) {
            return candidate
        }

        let stem = candidate.deletingPathExtension().lastPathComponent
        let ext = candidate.pathExtension
        var counter = 1
        while true {
            let nextName = ext.isEmpty ? "\(stem) (\(counter))" : "\(stem) (\(counter)).\(ext)"
            let nextURL = directory.appendingPathComponent(nextName)
            if !fm.fileExists(atPath: nextURL.path) {
                return nextURL
            }
            counter += 1
        }
    }

    static func computeRelativePathFromDocuments(for fileURL: URL) -> String {
        let docsPath = documentsDirectory.standardizedFileURL.path
        let filePath = fileURL.standardizedFileURL.path
        if filePath.hasPrefix(docsPath + "/") {
            return String(filePath.dropFirst(docsPath.count + 1))
        }
        return fileURL.lastPathComponent
    }

    private static func computeRelativeSubdirectory(fileURL: URL, rootDirectory: URL) -> String {
        let rootPath = rootDirectory.standardizedFileURL.path
        let parentPath = fileURL.deletingLastPathComponent().standardizedFileURL.path
        guard parentPath.hasPrefix(rootPath + "/") else { return "" }
        return String(parentPath.dropFirst(rootPath.count + 1))
    }

    private static func computeFolderPath(from relativePath: String) -> String {
        let folder = (relativePath as NSString).deletingLastPathComponent
        return folder == "." ? "" : folder
    }

    private static func sanitizeFolderComponent(_ name: String) -> String {
        let cleaned = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? "Imported" : cleaned
    }
}
