import SwiftUI
import SwiftData

struct NowPlayingView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(AudioPlayerManager.self) private var player
    @Environment(LibraryManager.self) private var libraryManager

    @State private var showLyrics = false
    @State private var showQueue = false
    @State private var showSleepTimer = false
    @State private var showEditSong = false
    @State private var showAddToPlaylist = false

    @State private var dismissDragOffset: CGFloat = 0
    @State private var playHaptic = 0
    @State private var skipHaptic = 0
    @State private var favoriteHaptic = 0
    @State private var toggleHaptic = 0

    var body: some View {
        ZStack {
            DynamicArtworkBackground(song: player.currentSong, isPlaying: player.isPlaying)

            if let song = player.currentSong {
                GeometryReader { proxy in
                    let isCompactHeight = proxy.size.height < 740
                    let artworkSide = min(proxy.size.width - 52, isCompactHeight ? 270 : 336)

                    VStack(spacing: 0) {
                        // Top Drag Handle & Header (safely below Dynamic Island)
                        headerBar(for: song)
                            .padding(.top, 6)

                        Spacer(minLength: 10)

                        // Center Stage: Artwork or Synced Lyrics
                        if showLyrics {
                            LyricsView()
                                .frame(maxWidth: .infinity)
                                .frame(height: artworkSide + 24)
                                .transition(.opacity.combined(with: .scale(scale: 0.96)))
                        } else {
                            ArtworkImageView(song: song, cornerRadius: 22)
                                .frame(width: artworkSide, height: artworkSide)
                                .shadow(
                                    color: .black.opacity(player.isPlaying ? 0.52 : 0.30),
                                    radius: player.isPlaying ? 30 : 16,
                                    y: player.isPlaying ? 18 : 8
                                )
                                .scaleEffect(player.isPlaying ? 1.0 : 0.87)
                                .animation(.spring(response: 0.48, dampingFraction: 0.72), value: player.isPlaying)
                                .transition(.opacity.combined(with: .scale(scale: 0.96)))
                        }

                        Spacer(minLength: 16)

                        // Track Title, Artist & Favorite
                        trackInfoRow(for: song)
                            .padding(.bottom, 14)

                        // Fluid Scrubber
                        PlaybackScrubber(formatBadge: song.formatBadge, isLossless: song.isLossless)
                            .padding(.bottom, isCompactHeight ? 16 : 24)

                        // Primary Transport Controls
                        transportControls
                            .padding(.bottom, isCompactHeight ? 18 : 28)

                        // Bottom Utility Bar (Lyrics, AirPlay, Sleep Timer, Queue)
                        utilityBar
                            .padding(.bottom, 8)
                    }
                    .padding(.horizontal, 24)
                    .frame(width: proxy.size.width, height: proxy.size.height)
                }
                .offset(y: max(0, dismissDragOffset))
                .gesture(
                    DragGesture(minimumDistance: 24)
                        .onChanged { value in
                            if value.translation.height > 0 && abs(value.translation.height) > abs(value.translation.width) {
                                dismissDragOffset = value.translation.height
                            }
                        }
                        .onEnded { value in
                            if value.translation.height > 120 || value.predictedEndTranslation.height > 260 {
                                dismiss()
                            } else {
                                withAnimation(.spring(response: 0.32, dampingFraction: 0.85)) {
                                    dismissDragOffset = 0
                                }
                            }
                        }
                )
                .sheet(isPresented: $showQueue) {
                    QueueSheetView()
                }
                .sheet(isPresented: $showSleepTimer) {
                    SleepTimerSheet()
                }
                .sheet(isPresented: $showEditSong) {
                    EditSongView(song: song)
                }
                .sheet(isPresented: $showAddToPlaylist) {
                    AddToPlaylistPickerSheet(songsToAdd: [song])
                }
            } else {
                VStack(spacing: 14) {
                    Image(systemName: "music.note")
                        .font(.largeTitle)
                        .foregroundStyle(.white.opacity(0.6))
                    Text("Chưa chọn bài hát")
                        .foregroundStyle(.white)
                    Button("Đóng") { dismiss() }
                        .buttonStyle(.borderedProminent)
                }
            }
        }
        .preferredColorScheme(.dark)
        .statusBarHidden(false)
    }

    private func headerBar(for song: Song) -> some View {
        VStack(spacing: 10) {
            Capsule(style: .continuous)
                .fill(Color.white.opacity(0.35))
                .frame(width: 40, height: 5)

            HStack {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.86))
                        .frame(width: 36, height: 36)
                        .background(Color.white.opacity(0.12), in: Circle())
                }
                .buttonStyle(.plain)

                Spacer()

                VStack(spacing: 1) {
                    Text("ĐANG PHÁT")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(1.2)
                        .foregroundStyle(.white.opacity(0.6))

                    Text(song.album)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.9))
                        .lineLimit(1)
                }
                .padding(.horizontal, 10)

                Spacer()

                Menu {
                    Button {
                        showAddToPlaylist = true
                    } label: {
                        Label("Thêm vào Playlist...", systemImage: "plus.square.on.square")
                    }

                    Button {
                        showEditSong = true
                    } label: {
                        Label("Chỉnh sửa thông tin", systemImage: "pencil")
                    }

                    Button {
                        showSleepTimer = true
                    } label: {
                        Label("Hẹn giờ tắt nhạc", systemImage: "moon.zzz")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.86))
                        .frame(width: 36, height: 36)
                        .background(Color.white.opacity(0.12), in: Circle())
                }
            }
        }
    }

    private func trackInfoRow(for song: Song) -> some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(song.title)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)

                Text(song.artist)
                    .font(.body)
                    .foregroundStyle(.white.opacity(0.74))
                    .lineLimit(1)
            }

            Spacer()

            Button {
                favoriteHaptic += 1
                libraryManager.toggleFavorite(song, context: modelContext)
            } label: {
                Image(systemName: song.isFavorite ? "heart.fill" : "heart")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(song.isFavorite ? SonoraTheme.accent : .white.opacity(0.8))
                    .symbolEffect(.bounce, value: song.isFavorite)
                    .frame(width: 44, height: 44)
                    .background(Color.white.opacity(0.12), in: Circle())
            }
            .buttonStyle(.plain)
            .sensoryFeedback(.impact(flexibility: .soft), trigger: favoriteHaptic)
        }
    }

    private var transportControls: some View {
        HStack(spacing: 0) {
            Button {
                toggleHaptic += 1
                player.toggleShuffle()
            } label: {
                Image(systemName: "shuffle")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(player.isShuffled ? SonoraTheme.accent : .white.opacity(0.65))
                    .frame(width: 44, height: 44)
                    .overlay(alignment: .bottom) {
                        if player.isShuffled {
                            Circle()
                                .fill(SonoraTheme.accent)
                                .frame(width: 4.5, height: 4.5)
                                .offset(y: -2)
                        }
                    }
            }
            .buttonStyle(.plain)

            Spacer()

            Button {
                skipHaptic += 1
                player.previousTrack()
            } label: {
                Image(systemName: "backward.fill")
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 56, height: 56)
            }
            .buttonStyle(.plain)

            Spacer()

            Button {
                playHaptic += 1
                player.togglePlayPause()
            } label: {
                ZStack {
                    Circle()
                        .fill(Color.white)
                        .frame(width: 72, height: 72)
                        .shadow(color: .black.opacity(0.32), radius: 14, y: 6)

                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 30, weight: .bold))
                        .foregroundStyle(.black)
                        .offset(x: player.isPlaying ? 0 : 2)
                        .contentTransition(.symbolEffect(.replace))
                }
            }
            .buttonStyle(.plain)

            Spacer()

            Button {
                skipHaptic += 1
                player.nextTrack(userInitiated: true)
            } label: {
                Image(systemName: "forward.fill")
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 56, height: 56)
            }
            .buttonStyle(.plain)

            Spacer()

            Button {
                toggleHaptic += 1
                player.cycleRepeatMode()
            } label: {
                Image(systemName: player.repeatMode.systemImage)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(player.repeatMode != .off ? SonoraTheme.accent : .white.opacity(0.65))
                    .frame(width: 44, height: 44)
                    .overlay(alignment: .bottom) {
                        if player.repeatMode != .off {
                            Circle()
                                .fill(SonoraTheme.accent)
                                .frame(width: 4.5, height: 4.5)
                                .offset(y: -2)
                        }
                    }
            }
            .buttonStyle(.plain)
        }
        .sensoryFeedback(.impact(flexibility: .solid), trigger: playHaptic)
        .sensoryFeedback(.impact(weight: .light), trigger: skipHaptic)
        .sensoryFeedback(.selection, trigger: toggleHaptic)
    }

    private var utilityBar: some View {
        HStack {
            // Lyrics Toggle
            Button {
                toggleHaptic += 1
                withAnimation(.spring(response: 0.36, dampingFraction: 0.82)) {
                    showLyrics.toggle()
                }
            } label: {
                Image(systemName: showLyrics ? "quote.bubble.fill" : "quote.bubble")
                    .font(.title3)
                    .foregroundStyle(showLyrics ? .black : .white.opacity(0.84))
                    .frame(width: 44, height: 44)
                    .background(showLyrics ? Color.white : Color.white.opacity(0.1), in: Circle())
            }
            .buttonStyle(.plain)

            Spacer()

            // AirPlay / Bluetooth Audio Route Picker
            AirPlayRoutePickerView(tintColor: .white.withAlphaComponent(0.88), activeTintColor: UIColor(SonoraTheme.accent))
                .frame(width: 44, height: 44)
                .background(Color.white.opacity(0.1), in: Circle())

            Spacer()

            // Sleep Timer Button with live badge
            Button {
                toggleHaptic += 1
                showSleepTimer = true
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: player.isSleepTimerActive ? "moon.zzz.fill" : "moon.zzz")
                        .font(.title3)
                    if let remaining = player.sleepTimerRemaining {
                        Text(TimeFormatter.format(remaining))
                            .font(.caption2.monospacedDigit().weight(.bold))
                    } else if player.sleepTimerOption == .endOfTrack {
                        Text("1 bài")
                            .font(.caption2.weight(.bold))
                    }
                }
                .foregroundStyle(player.isSleepTimerActive ? .black : .white.opacity(0.84))
                .padding(.horizontal, player.isSleepTimerActive ? 12 : 0)
                .frame(minWidth: 44, minHeight: 44)
                .background(player.isSleepTimerActive ? Color.white : Color.white.opacity(0.1), in: Capsule())
            }
            .buttonStyle(.plain)

            Spacer()

            // Up Next Queue Button
            Button {
                toggleHaptic += 1
                showQueue = true
            } label: {
                Image(systemName: "list.bullet")
                    .font(.title3)
                    .foregroundStyle(.white.opacity(0.84))
                    .frame(width: 44, height: 44)
                    .background(Color.white.opacity(0.1), in: Circle())
            }
            .buttonStyle(.plain)
        }
    }
}
