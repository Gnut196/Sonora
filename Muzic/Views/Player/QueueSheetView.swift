import SwiftUI

struct QueueSheetView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AudioPlayerManager.self) private var player

    @State private var editMode: EditMode = .active

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if let current = player.currentTrack {
                    currentTrackHeader(current)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                }

                Divider().opacity(0.2)

                if player.upcomingTracks.isEmpty {
                    ContentUnavailableView(
                        "Không có bài hát tiếp theo",
                        systemImage: "text.line.first.and.arrowtriangle.forward",
                        description: Text("Vuốt sang phải trên bất kỳ bài hát Offline hoặc kết quả YouTube nào để thêm vào \"Phát tiếp theo\".")
                    )
                } else {
                    List {
                        Section {
                            ForEach(Array(player.upcomingTracks.enumerated()), id: \.element.id) { offset, track in
                                HStack(spacing: 12) {
                                    TrackArtworkView(track: track, cornerRadius: 8)
                                        .frame(width: 44, height: 44)

                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack(spacing: 5) {
                                            Text(track.title)
                                                .font(.subheadline.weight(.medium))
                                                .lineLimit(1)
                                            if track.isOnline {
                                                Text("ONLINE")
                                                    .font(.system(size: 8, weight: .bold, design: .rounded))
                                                    .foregroundStyle(MuzicTheme.warmCream)
                                                    .padding(.horizontal, 4.5)
                                                    .padding(.vertical, 1.5)
                                                    .background(MuzicTheme.mossGreen, in: Capsule())
                                            }
                                        }
                                        Text(track.artist)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }

                                    Spacer()

                                    Text(TimeFormatter.format(track.duration))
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
                                Text("Tiếp theo (\(player.upcomingTracks.count))")
                                Spacer()
                                Button("Xóa danh sách") {
                                    player.clearUpcomingQueue()
                                }
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(MuzicTheme.accent)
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

    private func currentTrackHeader(_ track: PlaybackTrack) -> some View {
        HStack(spacing: 12) {
            TrackArtworkView(track: track, cornerRadius: 10)
                .frame(width: 50, height: 50)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text("ĐANG PHÁT")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(MuzicTheme.accent)
                    if track.isOnline {
                        Text("ONLINE")
                            .font(.system(size: 8.5, weight: .bold, design: .rounded))
                            .foregroundStyle(MuzicTheme.warmCream)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(MuzicTheme.mossGreen, in: Capsule())
                    }
                }
                Text(track.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Text(track.artist)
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
                        .foregroundStyle(player.isShuffled ? MuzicTheme.onAccent : .secondary)
                        .frame(width: 34, height: 34)
                        .background(
                            player.isShuffled ? MuzicTheme.accent : Color.secondary.opacity(0.15),
                            in: Circle()
                        )
                }
                .buttonStyle(.plain)

                Button {
                    player.cycleRepeatMode()
                } label: {
                    Image(systemName: player.repeatMode.systemImage)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(player.repeatMode != .off ? MuzicTheme.onAccent : .secondary)
                        .frame(width: 34, height: 34)
                        .background(
                            player.repeatMode != .off ? MuzicTheme.accent : Color.secondary.opacity(0.15),
                            in: Circle()
                        )
                }
                .buttonStyle(.plain)
            }
        }
    }
}
