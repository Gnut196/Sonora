import SwiftUI
import SwiftData

struct FoldersView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(LibraryManager.self) private var libraryManager

    @State private var showFileImporter = false

    var body: some View {
        NavigationStack {
            FolderDirectoryView(
                folderPath: "",
                displayTitle: "Thư mục",
                isRoot: true,
                onRequestImport: { showFileImporter = true }
            )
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
        }
    }
}

struct FolderDirectoryView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AudioPlayerManager.self) private var player
    @Environment(LibraryManager.self) private var libraryManager

    @Query(sort: \Song.title, order: .forward)
    private var allSongs: [Song]

    let folderPath: String
    let displayTitle: String
    let isRoot: Bool
    var onRequestImport: (() -> Void)?

    @State private var songToEdit: Song?
    @State private var songForPlaylist: Song?
    @State private var songPendingDelete: Song?

    private var childFolders: [FolderNode] {
        libraryManager.childFolders(in: allSongs, parentPath: folderPath)
    }

    private var directSongs: [Song] {
        libraryManager.directSongs(in: allSongs, folderPath: folderPath)
    }

    private var recursiveSongs: [Song] {
        libraryManager.allSongsRecursive(in: allSongs, folderPath: folderPath)
    }

    var body: some View {
        List {
            if isRoot {
                rootQuickActionsSection
            } else if !recursiveSongs.isEmpty {
                folderPlayActionsSection
            }

            if !childFolders.isEmpty {
                Section("Thư mục con (\(childFolders.count))") {
                    ForEach(childFolders) { folder in
                        NavigationLink {
                            FolderDirectoryView(
                                folderPath: folder.relativePath,
                                displayTitle: folder.name,
                                isRoot: false,
                                onRequestImport: onRequestImport
                            )
                        } label: {
                            HStack(spacing: 13) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(SonoraTheme.accent.opacity(0.16))
                                        .frame(width: 44, height: 44)
                                    Image(systemName: "folder.fill")
                                        .font(.title3)
                                        .foregroundStyle(SonoraTheme.accent)
                                }

                                VStack(alignment: .leading, spacing: 3) {
                                    Text(folder.name)
                                        .font(.body.weight(.semibold))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)

                                    HStack(spacing: 6) {
                                        Text("\(folder.songCount) bài hát")
                                        if folder.subfolderCount > 0 {
                                            Text("• \(folder.subfolderCount) thư mục con")
                                        }
                                    }
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                        .listRowBackground(SonoraTheme.background)
                    }
                }
            }

            if !directSongs.isEmpty {
                Section(isRoot ? "Tệp nhạc ở thư mục gốc (\(directSongs.count))" : "Bài hát trong thư mục (\(directSongs.count))") {
                    ForEach(directSongs) { song in
                        SongRowView(
                            song: song,
                            isCurrent: player.currentSong?.id == song.id,
                            isPlaying: player.isPlaying && player.currentSong?.id == song.id,
                            onTap: {
                                player.play(song: song, in: directSongs)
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
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) {
                                songPendingDelete = song
                            } label: {
                                Label("Xóa", systemImage: "trash")
                            }
                        }
                    }
                }
            } else if childFolders.isEmpty {
                ContentUnavailableView(
                    "Thư mục trống",
                    systemImage: "folder",
                    description: Text("Chọn \"Nhập từ Tệp\" hoặc sao chép nhạc vào Trên iPhone của tôi → Sonora rồi bấm \"Quét thư mục App\".")
                )
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(SonoraTheme.background)
        .navigationTitle(displayTitle)
        .navigationBarTitleDisplayMode(isRoot ? .large : .inline)
        .contentMargins(.bottom, player.currentSong != nil ? 86 : 16, for: .scrollContent)
        .refreshable {
            await libraryManager.scanAppDocuments(context: modelContext)
        }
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

                if let onRequestImport {
                    Button {
                        onRequestImport()
                    } label: {
                        Image(systemName: "folder.badge.plus")
                    }
                    .disabled(libraryManager.isBusy)
                }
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
        }
    }

    private var rootQuickActionsSection: some View {
        Section {
            VStack(spacing: 12) {
                HStack(spacing: 10) {
                    Button {
                        onRequestImport?()
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            Image(systemName: "square.and.arrow.down.on.square.fill")
                                .font(.title2)
                                .foregroundStyle(.white)
                            Text("Nhập từ Tệp")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.white)
                            Text("Chọn nhiều file / thư mục")
                                .font(.caption2)
                                .foregroundStyle(.white.opacity(0.8))
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                        .background(
                            LinearGradient(
                                colors: [SonoraTheme.accent, Color(red: 0.72, green: 0.16, blue: 0.45)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(libraryManager.isBusy)

                    Button {
                        Task {
                            await libraryManager.scanAppDocuments(context: modelContext)
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            Image(systemName: "arrow.triangle.2.circlepath.circle.fill")
                                .font(.title2)
                                .foregroundStyle(SonoraTheme.accent)
                            Text("Quét thư mục App")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.primary)
                            Text("Đồng bộ từ Files iPhone")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                        .background(SonoraTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .strokeBorder(SonoraTheme.subtleBorder, lineWidth: 0.8)
                        }
                    }
                    .buttonStyle(.plain)
                    .disabled(libraryManager.isBusy)
                }

                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "info.circle.fill")
                        .foregroundStyle(.secondary)
                        .font(.subheadline)
                        .padding(.top, 1)

                    Text("Thư mục **Sonora** hiển thị trực tiếp trong ứng dụng **Tệp (Files) → Trên iPhone của tôi → Sonora**. Kéo thả thư mục nhạc vào đó và nhấn **Quét thư mục App** để đồng bộ tức thì.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(SonoraTheme.surface.opacity(0.8), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 10, trailing: 16))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
        }
    }

    private var folderPlayActionsSection: some View {
        Section {
            HStack(spacing: 12) {
                Button {
                    player.playAll(recursiveSongs, shuffled: false)
                } label: {
                    Label("Phát thư mục (\(recursiveSongs.count))", systemImage: "play.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(SonoraTheme.accent, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)

                Button {
                    player.playAll(recursiveSongs, shuffled: true)
                } label: {
                    Label("Trộn bài", systemImage: "shuffle")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(SonoraTheme.elevatedSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .foregroundStyle(SonoraTheme.accent)
                }
                .buttonStyle(.plain)
            }
            .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
        }
    }
}
