import SwiftUI
import SwiftData

struct RootTabView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Environment(AudioPlayerManager.self) private var player
    @Environment(LibraryManager.self) private var libraryManager

    @Query private var allSongs: [Song]

    @State private var selectedTab: SonoraTab = .library
    @State private var showNowPlaying = false
    @State private var hasCompletedStartup = false

    var body: some View {
        ZStack(alignment: .bottom) {
            TabView(selection: $selectedTab) {
                LibraryView()
                    .tabItem {
                        Label(SonoraTab.library.title, systemImage: SonoraTab.library.systemImage)
                    }
                    .tag(SonoraTab.library)

                PlaylistsView()
                    .tabItem {
                        Label(SonoraTab.playlists.title, systemImage: SonoraTab.playlists.systemImage)
                    }
                    .tag(SonoraTab.playlists)

                FoldersView()
                    .tabItem {
                        Label(SonoraTab.folders.title, systemImage: SonoraTab.folders.systemImage)
                    }
                    .tag(SonoraTab.folders)

                SearchView()
                    .tabItem {
                        Label(SonoraTab.search.title, systemImage: SonoraTab.search.systemImage)
                    }
                    .tag(SonoraTab.search)
            }
            .tint(SonoraTheme.accent)

            // Floating Mini-Player hovering cleanly above the native iOS Tab Bar
            if player.currentSong != nil {
                MiniPlayerBar {
                    showNowPlaying = true
                }
                .padding(.bottom, 56)
                .animation(.spring(response: 0.35, dampingFraction: 0.85), value: player.currentSong?.id)
            }
        }
        .overlay(alignment: .top) {
            VStack(spacing: 8) {
                if libraryManager.isBusy {
                    busyProgressBanner
                        .transition(.move(edge: .top).combined(with: .opacity))
                } else if let toast = libraryManager.toastMessage {
                    toastBanner(toast)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .padding(.top, 8)
            .padding(.horizontal, 16)
            .animation(.spring(response: 0.35, dampingFraction: 0.85), value: libraryManager.isBusy)
            .animation(.spring(response: 0.35, dampingFraction: 0.85), value: libraryManager.toastMessage)
        }
        .fullScreenCover(isPresented: $showNowPlaying) {
            NowPlayingView()
        }
        .task {
            guard !hasCompletedStartup else { return }
            hasCompletedStartup = true
            player.attachModelContext(modelContext)
            await libraryManager.scanAppDocuments(context: modelContext, silentIfUnchanged: true)
            let updatedSongs = (try? modelContext.fetch(FetchDescriptor<Song>())) ?? allSongs
            player.restorePersistedSession(allSongs: updatedSongs)
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active && hasCompletedStartup {
                Task {
                    await libraryManager.scanAppDocuments(context: modelContext, silentIfUnchanged: true)
                }
            }
        }
    }

    private var busyProgressBanner: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                    .tint(SonoraTheme.accent)
                Text(libraryManager.statusMessage.isEmpty ? "Đang xử lý..." : libraryManager.statusMessage)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                Spacer()
                Text("\(Int(libraryManager.progress * 100))%")
                    .font(.caption2.monospacedDigit().weight(.bold))
                    .foregroundStyle(.secondary)
            }

            ProgressView(value: libraryManager.progress)
                .tint(SonoraTheme.accent)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(SonoraTheme.subtleBorder, lineWidth: 0.8)
        }
        .shadow(color: .black.opacity(0.24), radius: 12, y: 5)
    }

    private func toastBanner(_ text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(SonoraTheme.accent)
                .font(.subheadline)
            Text(text)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(2)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay {
            Capsule()
                .strokeBorder(SonoraTheme.subtleBorder, lineWidth: 0.8)
        }
        .shadow(color: .black.opacity(0.22), radius: 10, y: 4)
    }
}
