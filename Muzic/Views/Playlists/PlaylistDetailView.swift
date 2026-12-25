import SwiftUI
import SwiftData

struct PlaylistDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AudioPlayerManager.self) private var player
    @Environment(LibraryManager.self) private var libraryManager

    let playlist: Playlist

    @State private var editMode: EditMode = .inactive
    @State private var showAddSongsSheet = false
    @State private var showEditPlaylistSheet = false
    @State private var songToEdit: Song?
    @State private var songForOtherPlaylist: Song?

    private var sortedEntries: [PlaylistEntry] {
        playlist.sortedEntries
    }

    private var orderedSongs: [Song] {
        sortedEntries.compactMap(\.song)
    }

    var body: some View {
        ZStack {
            PersonalAmbientBackground()

            List {
                Section {
                    VStack(spacing: 16) {
                        PlaylistArtworkView(playlist: playlist, cornerRadius: 20)
                            .frame(width: 210, height: 210)
                            .shadow(color: .black.opacity(0.38), radius: 22, y: 12)

                        VStack(spacing: 4) {
                            Text(playlist.name)
                                .font(.title2.weight(.bold))
                                .multilineTextAlignment(.center)

                            Text("\(orderedSongs.count) bài hát • \(TimeFormatter.formatTotalDuration(playlist.totalDuration))")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }

                        HStack(spacing: 12) {
                            Button {
                                player.playAll(orderedSongs, shuffled: false)
                            } label: {
                                Label("Phát", systemImage: "play.fill")
                                    .font(.subheadline.weight(.semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(MuzicTheme.accent, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .foregroundStyle(MuzicTheme.onAccent)
                            }
                            .buttonStyle(.plain)
                            .disabled(orderedSongs.isEmpty)

                            Button {
                                player.playAll(orderedSongs, shuffled: true)
                            } label: {
                                Label("Trộn bài", systemImage: "shuffle")
                                    .font(.subheadline.weight(.semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .foregroundStyle(MuzicTheme.accent)
                            }
                            .buttonStyle(.plain)
                            .disabled(orderedSongs.isEmpty)
                        }

                        Button {
                            showAddSongsSheet = true
                        } label: {
                            Label("Thêm bài hát vào Playlist", systemImage: "plus.circle.fill")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(MuzicTheme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .foregroundStyle(.primary)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.vertical, 8)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }

                if orderedSongs.isEmpty {
                    ContentUnavailableView(
                        "Playlist chưa có bài hát",
                        systemImage: "music.note",
                        description: Text("Chạm nút \"Thêm bài hát vào Playlist\" để chọn nhiều bài cùng lúc.")
                    )
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                } else {
                    Section {
                        ForEach(sortedEntries) { entry in
                            if let song = entry.song {
                                SongRowView(
                                    song: song,
                                    isCurrent: player.currentSong?.id == song.id,
                                    isPlaying: player.isPlaying && player.currentSong?.id == song.id,
                                    onTap: {
                                        player.play(song: song, in: orderedSongs)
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
                                        songForOtherPlaylist = song
                                    },
                                    onToggleFavorite: {
                                        libraryManager.toggleFavorite(song, context: modelContext)
                                    },
                                    onEdit: {
                                        songToEdit = song
                                    },
                                    onDelete: {
                                        if let idx = sortedEntries.firstIndex(where: { $0.id == entry.id }) {
                                            libraryManager.removeEntries(at: IndexSet(integer: idx), from: playlist, context: modelContext)
                                        }
                                    }
                                )
                                .listRowBackground(Color.clear)
                                .listRowInsets(EdgeInsets(top: 7, leading: 16, bottom: 7, trailing: 12))
                            }
                        }
                        .onMove { source, destination in
                            libraryManager.moveEntries(in: playlist, fromOffsets: source, toOffset: destination, context: modelContext)
                        }
                        .onDelete { offsets in
                            libraryManager.removeEntries(at: offsets, from: playlist, context: modelContext)
                        }
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .environment(\.editMode, $editMode)
            .contentMargins(.bottom, player.currentTrack != nil ? 86 : 16, for: .scrollContent)
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if !orderedSongs.isEmpty {
                    Button(editMode == .active ? "Xong" : "Sắp xếp") {
                        withAnimation {
                            editMode = editMode == .active ? .inactive : .active
                        }
                    }
                    .fontWeight(editMode == .active ? .semibold : .regular)
                }

                Menu {
                    Button {
                        showAddSongsSheet = true
                    } label: {
                        Label("Thêm bài hát", systemImage: "plus")
                    }

                    Button {
                        showEditPlaylistSheet = true
                    } label: {
                        Label("Đổi tên & ảnh bìa", systemImage: "pencil")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .sheet(isPresented: $showAddSongsSheet) {
            AddSongsToPlaylistSheet(playlist: playlist)
        }
        .sheet(isPresented: $showEditPlaylistSheet) {
            PlaylistEditorSheet(playlist: playlist)
        }
        .sheet(item: $songToEdit) { song in
            EditSongView(song: song)
        }
        .sheet(item: $songForOtherPlaylist) { song in
            AddToPlaylistPickerSheet(songsToAdd: [song])
        }
    }
}
