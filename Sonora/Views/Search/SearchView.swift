import SwiftUI
import SwiftData

struct SearchView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AudioPlayerManager.self) private var player
    @Environment(LibraryManager.self) private var libraryManager

    @Query(sort: \Song.dateAdded, order: .reverse)
    private var allSongs: [Song]

    @Query(sort: \Playlist.dateModified, order: .reverse)
    private var allPlaylists: [Playlist]

    @State private var query = ""
    @State private var songToEdit: Song?
    @State private var songForPlaylist: Song?
    @State private var songPendingDelete: Song?

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var matchedSongs: [Song] {
        guard !trimmedQuery.isEmpty else { return [] }
        return allSongs.filter {
            VietnameseSearchHelper.matches(normalizedTarget: $0.searchNormalizedText, query: trimmedQuery)
        }
    }

    private var matchedPlaylists: [Playlist] {
        guard !trimmedQuery.isEmpty else { return [] }
        return allPlaylists.filter {
            VietnameseSearchHelper.matches(
                normalizedTarget: VietnameseSearchHelper.normalize($0.name),
                query: trimmedQuery
            )
        }
    }

    private var losslessSongs: [Song] {
        allSongs.filter(\.isLossless)
    }

    private var favoriteSongs: [Song] {
        allSongs.filter(\.isFavorite)
    }

    private var mostPlayedSongs: [Song] {
        allSongs.filter { $0.playCount > 0 }.sorted { $0.playCount > $1.playCount }
    }

    private var topArtists: [(name: String, songs: [Song])] {
        let grouped = Dictionary(grouping: allSongs, by: \.artist)
        return grouped
            .map { (name: $0.key, songs: $0.value) }
            .sorted { $0.songs.count > $1.songs.count }
            .prefix(8)
            .map { $0 }
    }

    var body: some View {
        NavigationStack {
            Group {
                if trimmedQuery.isEmpty {
                    discoverQuickCollections
                } else if matchedSongs.isEmpty && matchedPlaylists.isEmpty {
                    ContentUnavailableView.search(text: query)
                } else {
                    searchResultsList
                }
            }
            .background(SonoraTheme.background)
            .navigationTitle("Tìm kiếm")
            .searchable(
                text: $query,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: "Bài hát, nghệ sĩ, album, tên tệp (không dấu)..."
            )
            .sheet(item: $songToEdit) { song in
                EditSongView(song: song)
            }
            .sheet(item: $songForPlaylist) { song in
                AddToPlaylistPickerSheet(songsToAdd: [song])
            }
            .confirmationDialog(
                "Xóa bài hát?",
                isPresented: Binding(
                    get: { songPendingDelete != nil },
                    set: { if !$0 { songPendingDelete = nil } }
                ),
                titleVisibility: .visible
            ) {
                if let song = songPendingDelete {
                    Button("Xóa khỏi thư viện & xóa tệp", role: .destructive) {
                        libraryManager.deleteSong(song, deleteFileFromDisk: true, context: modelContext)
                        songPendingDelete = nil
                    }
                    Button("Hủy", role: .cancel) {
                        songPendingDelete = nil
                    }
                }
            }
        }
    }

    private var discoverQuickCollections: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    quickCollectionCard(
                        title: "Yêu thích",
                        subtitle: "\(favoriteSongs.count) bài hát",
                        icon: "heart.fill",
                        colors: [Color(hex: "#FF3F6D"), Color(hex: "#8E2DE2")]
                    ) {
                        if !favoriteSongs.isEmpty {
                            player.playAll(favoriteSongs, shuffled: false)
                        } else {
                            libraryManager.showToast("Chưa có bài hát yêu thích nào.")
                        }
                    }

                    quickCollectionCard(
                        title: "Lossless",
                        subtitle: "\(losslessSongs.count) bài FLAC/WAV/ALAC",
                        icon: "waveform",
                        colors: [Color(hex: "#00B4DB"), Color(hex: "#005BEA")]
                    ) {
                        if !losslessSongs.isEmpty {
                            player.playAll(losslessSongs, shuffled: false)
                        } else {
                            libraryManager.showToast("Chưa có tệp nhạc Lossless nào.")
                        }
                    }

                    quickCollectionCard(
                        title: "Nghe nhiều nhất",
                        subtitle: "\(mostPlayedSongs.count) bài hát",
                        icon: "flame.fill",
                        colors: [Color(hex: "#F7971E"), Color(hex: "#DD2476")]
                    ) {
                        if !mostPlayedSongs.isEmpty {
                            player.playAll(mostPlayedSongs, shuffled: false)
                        } else {
                            libraryManager.showToast("Chưa có dữ liệu nghe nhiều.")
                        }
                    }

                    quickCollectionCard(
                        title: "Trộn toàn thư viện",
                        subtitle: "\(allSongs.count) bài hát",
                        icon: "shuffle",
                        colors: [Color(hex: "#11998E"), Color(hex: "#38EF7D")]
                    ) {
                        if !allSongs.isEmpty {
                            player.playAll(allSongs, shuffled: true)
                        } else {
                            libraryManager.showToast("Thư viện hiện đang trống.")
                        }
                    }
                }

                if !topArtists.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Nghệ sĩ trong thư viện")
                            .font(.headline)

                        ForEach(topArtists, id: \.name) { entry in
                            Button {
                                query = entry.name
                            } label: {
                                HStack(spacing: 12) {
                                    if let sample = entry.songs.first {
                                        ArtworkImageView(song: sample, cornerRadius: 22)
                                            .frame(width: 44, height: 44)
                                    }

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(entry.name)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)
                                        Text("\(entry.songs.count) bài hát")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }

                                    Spacer()

                                    Image(systemName: "chevron.right")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.tertiary)
                                }
                                .padding(.vertical, 6)
                                .padding(.horizontal, 12)
                                .background(SonoraTheme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
        }
        .contentMargins(.bottom, player.currentSong != nil ? 88 : 20, for: .scrollContent)
    }

    private func quickCollectionCard(
        title: String,
        subtitle: String,
        icon: String,
        colors: [Color],
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: icon)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.white)

                Spacer(minLength: 4)

                Text(title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)

                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.84))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 100, alignment: .leading)
            .padding(14)
            .background(
                LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing),
                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
            )
        }
        .buttonStyle(.plain)
    }

    private var searchResultsList: some View {
        List {
            if !matchedPlaylists.isEmpty {
                Section("Playlist (\(matchedPlaylists.count))") {
                    ForEach(matchedPlaylists) { playlist in
                        NavigationLink {
                            PlaylistDetailView(playlist: playlist)
                        } label: {
                            HStack(spacing: 12) {
                                PlaylistArtworkView(playlist: playlist, cornerRadius: 8)
                                    .frame(width: 46, height: 46)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(playlist.name)
                                        .font(.subheadline.weight(.semibold))
                                    Text("\(playlist.entries.count) bài hát")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .listRowBackground(SonoraTheme.background)
                    }
                }
            }

            if !matchedSongs.isEmpty {
                Section("Bài hát (\(matchedSongs.count))") {
                    ForEach(matchedSongs) { song in
                        SongRowView(
                            song: song,
                            isCurrent: player.currentSong?.id == song.id,
                            isPlaying: player.isPlaying && player.currentSong?.id == song.id,
                            onTap: {
                                player.play(song: song, in: matchedSongs)
                            },
                            onPlayNext: {
                                player.playNext(song)
                                libraryManager.showToast("Phát tiếp theo: \"\(song.title)\"")
                            },
                            onAddToQueue: {
                                player.addToQueue(song)
                                libraryManager.showToast("Đã thêm vào hàng đợi.")
                            },
                            onAddToPlaylist: {
                                songForPlaylist = song
                            },
                            onToggleFavorite: {
                                libraryManager.toggleFavorite(song, context: modelContext)
                            },
                            onEdit: {
                                songToEdit = song
                            },
                            onDelete: {
                                songPendingDelete = song
                            }
                        )
                        .listRowBackground(SonoraTheme.background)
                        .listRowInsets(EdgeInsets(top: 7, leading: 16, bottom: 7, trailing: 12))
                        .swipeActions(edge: .leading, allowsFullSwipe: true) {
                            Button {
                                player.playNext(song)
                                libraryManager.showToast("Phát tiếp theo: \"\(song.title)\"")
                            } label: {
                                Label("Phát tiếp theo", systemImage: "text.insert")
                            }
                            .tint(.indigo)
                        }
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .contentMargins(.bottom, player.currentSong != nil ? 86 : 16, for: .scrollContent)
    }
}
