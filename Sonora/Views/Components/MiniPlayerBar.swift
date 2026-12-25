import SwiftUI

struct MiniPlayerBar: View {
    @Environment(AudioPlayerManager.self) private var player

    var onOpenNowPlaying: () -> Void

    @State private var dragOffsetY: CGFloat = 0
    @State private var playPauseHapticTrigger = 0
    @State private var nextHapticTrigger = 0

    var body: some View {
        if let song = player.currentSong {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    ArtworkImageView(song: song, cornerRadius: 9)
                        .frame(width: 44, height: 44)
                        .shadow(color: .black.opacity(0.28), radius: 6, y: 3)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(song.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)

                        Text(song.artist)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 6)

                    HStack(spacing: 4) {
                        Button {
                            playPauseHapticTrigger += 1
                            player.togglePlayPause()
                        } label: {
                            Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                                .font(.title3.weight(.semibold))
                                .contentTransition(.symbolEffect(.replace))
                                .frame(width: 38, height: 38)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .sensoryFeedback(.impact(flexibility: .soft), trigger: playPauseHapticTrigger)

                        Button {
                            nextHapticTrigger += 1
                            player.nextTrack(userInitiated: true)
                        } label: {
                            Image(systemName: "forward.fill")
                                .font(.body.weight(.semibold))
                                .frame(width: 34, height: 38)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .sensoryFeedback(.impact(weight: .light), trigger: nextHapticTrigger)
                    }
                    .foregroundStyle(.primary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)

                // Thin 2.5pt live progress bar along the bottom edge
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Rectangle()
                            .fill(Color.primary.opacity(0.1))
                        Rectangle()
                            .fill(SonoraTheme.accent)
                            .frame(width: max(0, proxy.size.width * player.progress))
                    }
                }
                .frame(height: 2.5)
            }
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(SonoraTheme.subtleBorder, lineWidth: 0.75)
            }
            .shadow(color: .black.opacity(0.32), radius: 14, y: 6)
            .offset(y: min(0, dragOffsetY * 0.35))
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .onTapGesture {
                onOpenNowPlaying()
            }
            .gesture(
                DragGesture(minimumDistance: 12)
                    .onChanged { value in
                        if value.translation.height < 0 {
                            dragOffsetY = value.translation.height
                        }
                    }
                    .onEnded { value in
                        let shouldOpen = value.translation.height < -32 || value.predictedEndTranslation.height < -80
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                            dragOffsetY = 0
                        }
                        if shouldOpen {
                            onOpenNowPlaying()
                        }
                    }
            )
            .padding(.horizontal, 10)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}
