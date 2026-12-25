import SwiftUI

struct SongRowView: View {
    let song: Song
    var isCurrent: Bool
    var isPlaying: Bool
    var onTap: () -> Void
    var onPlayNext: () -> Void
    var onAddToQueue: () -> Void
    var onAddToPlaylist: () -> Void
    var onToggleFavorite: () -> Void
    var onEdit: () -> Void
    var onDelete: () -> Void

    var body: some View {
        HStack(spacing: 13) {
            ZStack {
                ArtworkImageView(song: song, cornerRadius: 10)
                    .frame(width: 52, height: 52)

                if isCurrent {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.black.opacity(0.45))
                        .frame(width: 52, height: 52)
                    NowPlayingEqualizerBars(isPlaying: isPlaying, color: MuzicTheme.warmGold)
                }
            }

            VStack(alignment: .leading, spacing: 3.5) {
                HStack(spacing: 6) {
                    Text(song.title)
                        .font(.body.weight(isCurrent ? .semibold : .medium))
                        .foregroundStyle(isCurrent ? MuzicTheme.accent : .primary)
                        .lineLimit(1)

                    if song.isFavorite {
                        Image(systemName: "heart.fill")
                            .font(.caption2)
                            .foregroundStyle(MuzicTheme.accent)
                    }
                }

                HStack(spacing: 6) {
                    if song.isLossless {
                        Text(song.formatBadge)
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                            .foregroundStyle(MuzicTheme.warmCream)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(MuzicTheme.mossGreen, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                    } else if song.youtubeVideoID != nil {
                        Image(systemName: "arrow.down.circle.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(Color(hex: "#8FD19E"))
                    }

                    Text(song.artist)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 8)

            Text(TimeFormatter.format(song.duration))
                .font(.caption.monospacedDigit())
                .foregroundStyle(.tertiary)

            Menu {
                Button {
                    onPlayNext()
                } label: {
                    Label("Phát tiếp theo", systemImage: "text.insert")
                }

                Button {
                    onAddToQueue()
                } label: {
                    Label("Thêm vào hàng đợi", systemImage: "text.append")
                }

                Button {
                    onAddToPlaylist()
                } label: {
                    Label("Thêm vào Playlist...", systemImage: "plus.square.on.square")
                }

                Button {
                    onToggleFavorite()
                } label: {
                    Label(
                        song.isFavorite ? "Bỏ yêu thích" : "Thêm vào Yêu thích",
                        systemImage: song.isFavorite ? "heart.slash" : "heart"
                    )
                }

                Divider()

                Button {
                    onEdit()
                } label: {
                    Label("Chỉnh sửa thông tin", systemImage: "pencil")
                }

                Divider()

                Button(role: .destructive) {
                    onDelete()
                } label: {
                    Label("Xóa bài hát", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 30, height: 36)
                    .contentShape(Rectangle())
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            onTap()
        }
    }
}
