import SwiftUI
import SwiftData

struct AddSongsToPlaylistSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(LibraryManager.self) private var libraryManager

    @Query(sort: \Song.title, order: .forward)
    private var allSongs: [Song]

    let playlist: Playlist

    @State private var searchText = ""
    @State private var selectedSongIDs: Set<UUID> = []

    private var alreadyInPlaylistIDs: Set<UUID> {
        Set(playlist.entries.compactMap { $0.song?.id })
    }

    private var availableSongs: [Song] {
        allSongs.filter { song in
            !alreadyInPlaylistIDs.contains(song.id) &&
            VietnameseSearchHelper.matches(normalizedTarget: song.searchNormalizedText, query: searchText)
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if availableSongs.isEmpty {
                    ContentUnavailableView(
                        allSongs.isEmpty ? "Chưa có bài hát nào" : "Tất cả bài hát đã ở trong Playlist",
                        systemImage: "checkmark.circle",
                        description: Text("Bạn có thể nhập thêm nhạc trong tab Thư viện hoặc tải về từ tab Tìm kiếm.")
                    )
                } else {
                    List(availableSongs) { song in
                        let isSelected = selectedSongIDs.contains(song.id)
                        Button {
                            if isSelected {
                                selectedSongIDs.remove(song.id)
                            } else {
                                selectedSongIDs.insert(song.id)
                            }
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                    .font(.title3)
                                    .foregroundStyle(isSelected ? MuzicTheme.accent : .secondary)

                                ArtworkImageView(song: song, cornerRadius: 8)
                                    .frame(width: 44, height: 44)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(song.title)
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    Text(song.artist)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }

                                Spacer()
                            }
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .searchable(text: $searchText, prompt: "Tìm bài hát để thêm...")
            .navigationTitle("Chọn bài hát")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hủy") { dismiss() }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    if !availableSongs.isEmpty {
                        Button(selectedSongIDs.count == availableSongs.count ? "Bỏ chọn" : "Chọn tất cả") {
                            if selectedSongIDs.count == availableSongs.count {
                                selectedSongIDs.removeAll()
                            } else {
                                selectedSongIDs = Set(availableSongs.map(\.id))
                            }
                        }
                        .font(.subheadline)
                    }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Thêm (\(selectedSongIDs.count))") {
                        let chosen = availableSongs.filter { selectedSongIDs.contains($0.id) }
                        libraryManager.addSongs(chosen, to: playlist, context: modelContext)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(selectedSongIDs.isEmpty)
                }
            }
        }
    }
}
