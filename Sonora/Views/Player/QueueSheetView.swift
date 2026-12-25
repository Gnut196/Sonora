import SwiftUI

struct QueueSheetView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AudioPlayerManager.self) private var player

    @State private var editMode: EditMode = .active

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if let current = player.currentSong {
                    currentSongHeader(current)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                }

                Divider().opacity(0.2)

                if player.upcomingSongs.isEmpty {
                    ContentUnavailableView(
                        "Không có bài hát tiếp theo",
                        systemImage: "text.line.first.and.arrowtriangle.forward",
                        description: Text("Vuốt sang phải trên bất kỳ bài hát nào trong Thư viện để thêm vào \"Phát tiếp theo\".")
                    )
                } else {
                    List {
                        Section {
                            ForEach(Array(player.upcomingSongs.enumerated()), id: \.element.id) { offset, song in
                                HStack(spacing: 12) {
                                    ArtworkImageView(song: song, cornerRadius: 8)
                                        .frame(width: 44, height: 44)

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(song.title)
                                            .font(.subheadline.weight(.medium))
                                            .lineLimit(1)
                                        Text(song.artist)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }

                                    Spacer()

                                    Text(TimeFormatter.format(song.duration))
                                        .font(.caption2.monospacedDigit())
                                        .foregroundStyle(.tertiary)
                                }
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    if let currentIdx = player.currentIndex {
                                        player.jumpToQueueIndex(currentIdx + 1 + offset)
                                    }
                                }
                            }
                            .onMove { source, destination in
                                player.moveUpcomingItem(fromOffsets: source, toOffset: destination)
                            }
                            .onDelete { offsets in
                                player.removeUpcomingItem(at: offsets)
                            }
                        } header: {
                            HStack {
                                Text("Tiếp theo (\(player.upcomingSongs.count))")
                                Spacer()
                                Button("Xóa danh sách") {
                                    player.clearUpcomingQueue()
                                }
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(SonoraTheme.accent)
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                    .environment(\.editMode, $editMode)
                }
            }
            .navigationTitle("Hàng đợi phát")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Xong") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func currentSongHeader(_ song: Song) -> some View {
        HStack(spacing: 12) {
            ArtworkImageView(song: song, cornerRadius: 10)
                .frame(width: 50, height: 50)

            VStack(alignment: .leading, spacing: 3) {
                Text("ĐANG PHÁT")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(SonoraTheme.accent)
                Text(song.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Text(song.artist)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            HStack(spacing: 8) {
                Button {
                    player.toggleShuffle()
                } label: {
                    Image(systemName: "shuffle")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(player.isShuffled ? .white : .secondary)
                        .frame(width: 34, height: 34)
                        .background(
                            player.isShuffled ? SonoraTheme.accent : Color.secondary.opacity(0.15),
                            in: Circle()
                        )
                }
                .buttonStyle(.plain)

                Button {
                    player.cycleRepeatMode()
                } label: {
                    Image(systemName: player.repeatMode.systemImage)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(player.repeatMode != .off ? .white : .secondary)
                        .frame(width: 34, height: 34)
                        .background(
                            player.repeatMode != .off ? SonoraTheme.accent : Color.secondary.opacity(0.15),
                            in: Circle()
                        )
                }
                .buttonStyle(.plain)
            }
        }
    }
}
