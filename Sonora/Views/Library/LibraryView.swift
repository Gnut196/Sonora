import SwiftUI
import SwiftData

struct LibraryView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AudioPlayerManager.self) private var player
    @Environment(LibraryManager.self) private var libraryManager

    @AppStorage("sonora_appearance") private var appearanceRaw: String = AppAppearanceMode.dark.rawValue

    @Query(sort: \Song.dateAdded, order: .reverse)
    private var allSongs: [Song]

    @State private var selectedFilter: LibraryFilter = .recentlyAdded
    @State private var showFileImporter = false
    @State private var songToEdit: Song?
    @State private var songForPlaylist: Song?
    @State private var songPendingDelete: Song?
    @State private var swipeHapticTrigger = 0

    private var filteredSongs: [Song] {
        switch selectedFilter {
        case .recentlyAdded:
            return allSongs.sorted { $0.dateAdded > $1.dateAdded }
        case .titleAZ:
            return allSongs.sorted {
                $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending
            }
        case .artist:
            return allSongs.sorted {
                let artistOrder = $0.artist.localizedCaseInsensitiveCompare($1.artist)
                if artistOrder == .orderedSame {
                    return $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending
                }
                return artistOrder == .orderedAscending
            }
        case .favorites:
            return allSongs.filter(\.isFavorite).sorted { $0.dateAdded > $1.dateAdded }
        case .recentlyPlayed:
            return allSongs
                .filter { $0.lastPlayedAt != nil }
                .sorted { ($0.lastPlayedAt ?? .distantPast) > ($1.lastPlayedAt ?? .distantPast) }
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if allSongs.isEmpty {
                    emptyLibraryView
                } else {
                    songListView
                }
            }
            .background(SonoraTheme.background)
            .navigationTitle("Thư viện")
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        Task {
                            await libraryManager.scanAppDocuments(context: modelContext)
                        }
                    } label: {
                        Image(systemName: "arrow.triangle.2.circlepath")
                    }
                    .disabled(libraryManager.isBusy)
                    .accessibilityLabel("Quét thư mục App")

                    Button {
                        showFileImporter = true
                    } label: {
                        Image(systemName: "plus")
                            .fontWeight(.semibold)
                    }
                    .disabled(libraryManager.isBusy)
                    .accessibilityLabel("Nhập nhạc từ Tệp")

                    Menu {
                        Section("Giao diện") {
                            ForEach(AppAppearanceMode.allCases) { mode in
                                Button {
                                    appearanceRaw = mode.rawValue
                                } label: {
                                    HStack {
                                        Text(mode.rawValue)
                                        if appearanceRaw == mode.rawValue {
                                            Image(systemName: "checkmark")
                                        }
                                    }
                                }
                            }
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: FileImportService.supportedImportTypes,
                allowsMultipleSelection: true
            ) { result in
                switch result {
                case .success(let urls):
                    Task {
                        await libraryManager.importPickedURLs(urls, context: modelContext)
                    }
                case .failure(let error):
                    libraryManager.showToast("Lỗi chọn tệp: \(error.localizedDescription)")
                }
            }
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
            } message: {
                if let song = songPendingDelete {
                    Text("\"\(song.title)\" sẽ bị xóa vĩnh viễn khỏi thiết bị.")
                }
            }
            .sensoryFeedback(.impact(flexibility: .soft), trigger: swipeHapticTrigger)
        }
    }

    private var songListView: some View {
        List {
            // Filter Chips + Play / Shuffle Actions
            Section {
                VStack(spacing: 14) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(LibraryFilter.allCases) { filter in
                                let isSelected = selectedFilter == filter
                                Button {
                                    withAnimation(.snappy(duration: 0.25)) {
                                        selectedFilter = filter
                                    }
                                } label: {
                                    HStack(spacing: 6) {
                                        Image(systemName: filter.icon)
                                            .font(.caption.weight(.semibold))
                                        Text(filter.rawValue)
                                            .font(.subheadline.weight(.semibold))
                                    }
                                    .padding(.horizontal, 13)
                                    .padding(.vertical, 8)
                                    .foregroundStyle(isSelected ? .white : .primary)
                                    .background(
                                        isSelected ? SonoraTheme.accent : SonoraTheme.elevatedSurface,
                                        in: Capsule()
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                    .padding(.horizontal, -16)

                    HStack(spacing: 12) {
                        Button {
                            player.playAll(filteredSongs, shuffled: false)
                        } label: {
                            Label("Phát tất cả", systemImage: "play.fill")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(SonoraTheme.accent, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .foregroundStyle(.white)
                        }
                        .buttonStyle(.plain)
                        .disabled(filteredSongs.isEmpty)

                        Button {
                            player.playAll(filteredSongs, shuffled: true)
                        } label: {
                            Label("Trộn bài", systemImage: "shuffle")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(SonoraTheme.elevatedSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .foregroundStyle(SonoraTheme.accent)
                        }
                        .buttonStyle(.plain)
                        .disabled(filteredSongs.isEmpty)
                    }
                }
                .padding(.vertical, 4)
                .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 10, trailing: 16))
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }

            if filteredSongs.isEmpty {
                ContentUnavailableView(
                    selectedFilter == .favorites ? "Chưa có bài hát yêu thích" : "Chưa có lịch sử nghe",
                    systemImage: selectedFilter.icon,
                    description: Text(
                        selectedFilter == .favorites
                            ? "Chạm vào biểu tượng trái tim để lưu những bài hát bạn yêu thích."
                            : "Các bài hát bạn phát sẽ xuất hiện tại đây."
                    )
                )
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            } else {
                Section {
                    ForEach(filteredSongs) { song in
                        SongRowView(
                            song: song,
                            isCurrent: player.currentSong?.id == song.id,
                            isPlaying: player.isPlaying && player.currentSong?.id == song.id,
                            onTap: {
                                player.play(song: song, in: filteredSongs)
                            },
                            onPlayNext: {
                                swipeHapticTrigger += 1
                                player.playNext(song)
                                libraryManager.showToast("Sẽ phát tiếp theo: \"\(song.title)\"")
                            },
                            onAddToQueue: {
                                player.addToQueue(song)
                                libraryManager.showToast("Đã thêm vào cuối hàng đợi.")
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
                                swipeHapticTrigger += 1
                                player.playNext(song)
                                libraryManager.showToast("Phát tiếp theo: \"\(song.title)\"")
                            } label: {
                                Label("Phát tiếp theo", systemImage: "text.insert")
                            }
                            .tint(.indigo)
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) {
                                songPendingDelete = song
                            } label: {
                                Label("Xóa", systemImage: "trash")
                            }
                        }
                    }
                } header: {
                    let totalDuration = filteredSongs.reduce(0) { $0 + $1.duration }
                    Text("\(filteredSongs.count) bài hát • \(TimeFormatter.formatTotalDuration(totalDuration))")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .textCase(nil)
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .contentMargins(.bottom, player.currentSong != nil ? 86 : 16, for: .scrollContent)
        .refreshable {
            await libraryManager.scanAppDocuments(context: modelContext)
        }
    }

    private var emptyLibraryView: some View {
        VStack(spacing: 22) {
            Spacer()

            ZStack {
                Circle()
                    .fill(SonoraTheme.accent.opacity(0.14))
                    .frame(width: 108, height: 108)
                Image(systemName: "waveform.circle.fill")
                    .font(.system(size: 56))
                    .foregroundStyle(SonoraTheme.accent)
            }

            VStack(spacing: 8) {
                Text("Thư viện nhạc trống")
                    .font(.title2.weight(.bold))

                Text("Nhập file nhạc hoặc cả thư mục từ ứng dụng Tệp (hỗ trợ MP3, M4A, FLAC, WAV, AAC, ALAC), hoặc chép trực tiếp vào thư mục Sonora.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 30)
            }

            VStack(spacing: 12) {
                Button {
                    showFileImporter = true
                } label: {
                    Label("Nhập nhạc từ ứng dụng Tệp", systemImage: "folder.badge.plus")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(SonoraTheme.accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)

                Button {
                    Task {
                        await libraryManager.scanAppDocuments(context: modelContext)
                    }
                } label: {
                    Label("Quét thư mục App", systemImage: "arrow.triangle.2.circlepath")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(SonoraTheme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .foregroundStyle(.primary)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 28)

            Spacer()
        }
    }
}
