import SwiftUI
import SwiftData

struct AddToPlaylistPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(LibraryManager.self) private var libraryManager

    @Query(sort: \Playlist.dateModified, order: .reverse)
    private var playlists: [Playlist]

    let songsToAdd: [Song]

    @State private var showCreateAlert = false
    @State private var newPlaylistName = ""

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        newPlaylistName = ""
                        showCreateAlert = true
                    } label: {
                        Label("Tạo Playlist mới...", systemImage: "plus.circle.fill")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(SonoraTheme.accent)
                    }
                }

                if playlists.isEmpty {
                    ContentUnavailableView(
                        "Chưa có Playlist nào",
                        systemImage: "music.note.list",
                        description: Text("Tạo Playlist đầu tiên để phân loại nhạc theo tâm trạng của bạn.")
                    )
                    .listRowBackground(Color.clear)
                } else {
                    Section("Chọn Playlist") {
                        ForEach(playlists) { playlist in
                            Button {
                                libraryManager.addSongs(songsToAdd, to: playlist, context: modelContext)
                                dismiss()
                            } label: {
                                HStack(spacing: 12) {
                                    PlaylistArtworkView(playlist: playlist, cornerRadius: 8)
                                        .frame(width: 48, height: 48)

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(playlist.name)
                                            .font(.body.weight(.medium))
                                            .foregroundStyle(.primary)
                                        Text("\(playlist.entries.count) bài hát")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }

                                    Spacer()

                                    Image(systemName: "plus")
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Thêm vào Playlist")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
            .alert("Playlist mới", isPresented: $showCreateAlert) {
                TextField("Tên Playlist", text: $newPlaylistName)
                Button("Hủy", role: .cancel) {}
                Button("Tạo & Thêm") {
                    if let created = libraryManager.createPlaylist(name: newPlaylistName, context: modelContext) {
                        libraryManager.addSongs(songsToAdd, to: created, context: modelContext)
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}
