import SwiftUI
import SwiftData
import PhotosUI
import UIKit

struct PlaylistsView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AudioPlayerManager.self) private var player
    @Environment(LibraryManager.self) private var libraryManager

    @Query(sort: \Playlist.dateModified, order: .reverse)
    private var playlists: [Playlist]

    @State private var showCreateSheet = false
    @State private var playlistToEdit: Playlist?
    @State private var playlistPendingDelete: Playlist?

    private let columns = [
        GridItem(.flexible(), spacing: 16),
        GridItem(.flexible(), spacing: 16)
    ]

    var body: some View {
        NavigationStack {
            ZStack {
                PersonalAmbientBackground()

                if playlists.isEmpty {
                    emptyView
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 20) {
                            ForEach(playlists) { playlist in
                                NavigationLink {
                                    PlaylistDetailView(playlist: playlist)
                                } label: {
                                    playlistCard(playlist)
                                }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    Button {
                                        let songs = playlist.orderedSongs
                                        if !songs.isEmpty {
                                            player.playAll(songs, shuffled: false)
                                        }
                                    } label: {
                                        Label("Phát Playlist", systemImage: "play.fill")
                                    }

                                    Button {
                                        playlistToEdit = playlist
                                    } label: {
                                        Label("Đổi tên & ảnh bìa", systemImage: "pencil")
                                    }

                                    Divider()

                                    Button(role: .destructive) {
                                        playlistPendingDelete = playlist
                                    } label: {
                                        Label("Xóa Playlist", systemImage: "trash")
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 12)
                    }
                    .contentMargins(.bottom, player.currentTrack != nil ? 88 : 20, for: .scrollContent)
                }
            }
            .navigationTitle("Playlist")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showCreateSheet = true
                    } label: {
                        Image(systemName: "plus")
                            .fontWeight(.semibold)
                    }
                    .accessibilityLabel("Tạo Playlist mới")
                }
            }
            .sheet(isPresented: $showCreateSheet) {
                PlaylistEditorSheet(playlist: nil)
            }
            .sheet(item: $playlistToEdit) { playlist in
                PlaylistEditorSheet(playlist: playlist)
            }
            .confirmationDialog(
                "Xóa Playlist?",
                isPresented: Binding(
                    get: { playlistPendingDelete != nil },
                    set: { if !$0 { playlistPendingDelete = nil } }
                ),
                titleVisibility: .visible
            ) {
                if let playlist = playlistPendingDelete {
                    Button("Xóa Playlist", role: .destructive) {
                        libraryManager.deletePlaylist(playlist, context: modelContext)
                        playlistPendingDelete = nil
                    }
                    Button("Hủy", role: .cancel) {
                        playlistPendingDelete = nil
                    }
                }
            } message: {
                Text("Các file bài hát trong thư viện vẫn được giữ nguyên.")
            }
        }
    }

    private func playlistCard(_ playlist: Playlist) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            PlaylistArtworkView(playlist: playlist, cornerRadius: 16)
                .aspectRatio(1, contentMode: .fit)
                .shadow(color: .black.opacity(0.28), radius: 10, y: 5)

            VStack(alignment: .leading, spacing: 2) {
                Text(playlist.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Text("\(playlist.entries.count) bài hát")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var emptyView: some View {
        VStack(spacing: 18) {
            Spacer()
            Image(systemName: "square.stack.fill")
                .font(.system(size: 52))
                .foregroundStyle(MuzicTheme.accent)

            Text("Chưa có Playlist")
                .font(.title3.weight(.bold))

            Text("Tạo Playlist theo chủ đề, thêm nhiều bài hát cùng lúc và tự do kéo thả sắp xếp thứ tự phát.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 36)

            Button {
                showCreateSheet = true
            } label: {
                Label("Tạo Playlist đầu tiên", systemImage: "plus")
                    .font(.headline)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 13)
                    .background(MuzicTheme.accent, in: Capsule())
                    .foregroundStyle(MuzicTheme.onAccent)
            }
            .buttonStyle(.plain)
            Spacer()
        }
    }
}

struct PlaylistEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(LibraryManager.self) private var libraryManager

    let playlist: Playlist?

    @State private var name: String
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var newCoverData: Data?
    @State private var removeCover = false

    init(playlist: Playlist?) {
        self.playlist = playlist
        _name = State(initialValue: playlist?.name ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(spacing: 14) {
                        coverPreview
                            .frame(width: 160, height: 160)
                            .shadow(color: .black.opacity(0.3), radius: 14, y: 8)

                        HStack(spacing: 12) {
                            PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                                Label("Chọn ảnh bìa", systemImage: "photo")
                                    .font(.subheadline.weight(.semibold))
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .background(MuzicTheme.mossGreen, in: Capsule())
                                    .foregroundStyle(MuzicTheme.warmCream)
                            }
                            .buttonStyle(.plain)

                            if hasCover {
                                Button(role: .destructive) {
                                    newCoverData = nil
                                    removeCover = true
                                } label: {
                                    Text("Xóa ảnh")
                                        .font(.subheadline.weight(.medium))
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 8)
                                        .background(Color.red.opacity(0.14), in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .listRowBackground(Color.clear)
                }

                Section("Tên Playlist") {
                    TextField("Ví dụ: Chill đêm khuya, Acoustic...", text: $name)
                }
            }
            .navigationTitle(playlist == nil ? "Tạo Playlist mới" : "Chỉnh sửa Playlist")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hủy") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(playlist == nil ? "Tạo" : "Lưu") {
                        if let playlist {
                            libraryManager.renamePlaylist(
                                playlist,
                                name: name,
                                newCoverRawData: newCoverData,
                                removeCover: removeCover,
                                context: modelContext
                            )
                        } else {
                            libraryManager.createPlaylist(name: name, coverRawData: newCoverData, context: modelContext)
                        }
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onChange(of: selectedPhotoItem) { _, newItem in
                guard let newItem else { return }
                Task {
                    if let loaded = try? await newItem.loadTransferable(type: Data.self) {
                        newCoverData = loaded
                        removeCover = false
                    }
                }
            }
        }
    }

    private var hasCover: Bool {
        if removeCover { return false }
        return newCoverData != nil || playlist?.coverArtworkData != nil
    }

    @ViewBuilder
    private var coverPreview: some View {
        if let newCoverData, let uiImage = UIImage(data: newCoverData) {
            Color.clear
                .overlay {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFill()
                }
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        } else if let playlist, !removeCover {
            PlaylistArtworkView(playlist: playlist, cornerRadius: 18)
        } else {
            let pair = MuzicTheme.fallbackHexPair(for: name.isEmpty ? "Playlist" : name)
            ZStack {
                LinearGradient(
                    colors: [Color(hex: pair.0), Color(hex: pair.1)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                Image(systemName: "music.note.list")
                    .font(.system(size: 48, weight: .semibold))
                    .foregroundStyle(MuzicTheme.warmCream.opacity(0.9))
            }
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
    }
}
