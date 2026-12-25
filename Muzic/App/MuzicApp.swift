import SwiftUI
import SwiftData

@main
struct MuzicApp: App {
    @AppStorage("muzic_appearance") private var appearanceRaw: String = AppAppearanceMode.dark.rawValue

    @State private var playerManager = AudioPlayerManager.shared
    @State private var libraryManager = LibraryManager()
    @State private var downloadManager = DownloadManager.shared
    @State private var personalizationManager = PersonalizationManager.shared

    private let modelContainer: ModelContainer

    init() {
        FileImportService.ensureMusicDirectoryExists()

        do {
            let schema = Schema([
                Song.self,
                Playlist.self,
                PlaylistEntry.self,
                PlaybackSession.self,
                PersistedQueueItem.self
            ])
            let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
            modelContainer = try ModelContainer(for: schema, configurations: [configuration])
        } catch {
            fatalError("Không thể khởi tạo cơ sở dữ liệu SwiftData: \(error)")
        }
    }

    private var preferredColorScheme: ColorScheme? {
        (AppAppearanceMode(rawValue: appearanceRaw) ?? .dark).colorScheme
    }

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environment(playerManager)
                .environment(libraryManager)
                .environment(downloadManager)
                .environment(personalizationManager)
                .preferredColorScheme(preferredColorScheme)
                .onOpenURL { url in
                    Task { @MainActor in
                        await libraryManager.handleOpenedFileURL(url, context: modelContainer.mainContext)
                    }
                }
        }
        .modelContainer(modelContainer)
    }
}
