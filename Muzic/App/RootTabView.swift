import SwiftUI
import SwiftData

struct RootTabView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Environment(AudioPlayerManager.self) private var player
    @Environment(LibraryManager.self) private var libraryManager
    @Environment(DownloadManager.self) private var downloadManager

    @Query private var allSongs: [Song]

    @State private var selectedTab: MuzicTab = .library
    @State private var showNowPlaying = false
    @State private var showSplash = true
    @State private var hasCompletedStartup = false

    var body: some View {
        ZStack {
            ZStack(alignment: .bottom) {
                TabView(selection: $selectedTab) {
                    LibraryView()
                        .tabItem {
                            Label(MuzicTab.library.title, systemImage: MuzicTab.library.systemImage)
                        }
                        .tag(MuzicTab.library)

                    PlaylistsView()
                        .tabItem {
                            Label(MuzicTab.playlists.title, systemImage: MuzicTab.playlists.systemImage)
                        }
                        .tag(MuzicTab.playlists)

                    FoldersView()
                        .tabItem {
                            Label(MuzicTab.folders.title, systemImage: MuzicTab.folders.systemImage)
                        }
                        .tag(MuzicTab.folders)

                    SearchView()
                        .tabItem {
                            Label(MuzicTab.search.title, systemImage: MuzicTab.search.systemImage)
                        }
                        .tag(MuzicTab.search)
                }
                .tint(MuzicTheme.accent)

                if player.currentTrack != nil {
                    MiniPlayerBar {
                        showNowPlaying = true
                    }
                    .padding(.bottom, 56)
                    .animation(.spring(response: 0.35, dampingFraction: 0.85), value: player.currentTrack?.id)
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

            // Personalized Muzic Splash Overlay fading smoothly into the main interface after ~1.2s
            if showSplash {
                SplashOverlayView()
                    .transition(.opacity)
                    .zIndex(10)
            }
        }
        .fullScreenCover(isPresented: $showNowPlaying) {
            NowPlayingView()
        }
        .task {
            if showSplash {
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(1.2))
                    withAnimation(.easeOut(duration: 0.45)) {
                        showSplash = false
                    }
                }
            }

            guard !hasCompletedStartup else { return }
            hasCompletedStartup = true
            player.attachModelContext(modelContext)
            downloadManager.attach(context: modelContext) { message in
                libraryManager.showToast(message)
            }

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
                    .tint(MuzicTheme.accent)
                Text(libraryManager.statusMessage.isEmpty ? "Đang xử lý..." : libraryManager.statusMessage)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                Spacer()
                Text("\(Int(libraryManager.progress * 100))%")
                    .font(.caption2.monospacedDigit().weight(.bold))
                    .foregroundStyle(.secondary)
            }

            ProgressView(value: libraryManager.progress)
                .tint(MuzicTheme.accent)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(MuzicTheme.subtleBorder, lineWidth: 0.8)
        }
        .shadow(color: .black.opacity(0.24), radius: 12, y: 5)
    }

    private func toastBanner(_ text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(MuzicTheme.accent)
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
                .strokeBorder(MuzicTheme.subtleBorder, lineWidth: 0.8)
        }
        .shadow(color: .black.opacity(0.22), radius: 10, y: 4)
    }
}
