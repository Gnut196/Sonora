import SwiftUI
import SwiftData
import UIKit

struct NowPlayingView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(AudioPlayerManager.self) private var player
    @Environment(LibraryManager.self) private var libraryManager
    @Environment(DownloadManager.self) private var downloadManager

    @Query private var allSongs: [Song]

    @State private var showLyrics = false
    @State private var showQueue = false
    @State private var showSleepTimer = false
    @State private var showEditSong = false
    @State private var showAddToPlaylist = false
    @State private var showPersonalization = false

    @State private var dismissDragOffset: CGFloat = 0
    @State private var playHaptic = 0
    @State private var skipHaptic = 0
    @State private var favoriteHaptic = 0
    @State private var toggleHaptic = 0

    var body: some View {
        ZStack {
            DynamicArtworkBackground(track: player.currentTrack, isPlaying: player.isPlaying)

            if let track = player.currentTrack {
                GeometryReader { proxy in
                    let isCompactHeight = proxy.size.height < 740
                    let artworkSide = min(proxy.size.width - 52, isCompactHeight ? 268 : 334)

                    VStack(spacing: 0) {
                        headerBar(for: track)
                            .padding(.top, 6)

                        if let errorText = player.playbackErrorMessage {
                            HStack(spacing: 8) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundStyle(.orange)
                                Text(errorText)
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(MuzicTheme.warmCream)
                                    .lineLimit(2)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Color.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .padding(.top, 8)
                        }

                        Spacer(minLength: 10)

                        if showLyrics {
                            LyricsView()
                                .frame(maxWidth: .infinity)
                                .frame(height: artworkSide + 20)
                                .transition(.opacity.combined(with: .scale(scale: 0.96)))
                        } else {
                            ZStack {
                                TrackArtworkView(track: track, cornerRadius: 22)
                                    .frame(width: artworkSide, height: artworkSide)
                                    .shadow(
                                        color: .black.opacity(player.isPlaying ? 0.55 : 0.30),
                                        radius: player.isPlaying ? 30 : 16,
                                        y: player.isPlaying ? 18 : 8
                                    )
                                    .scaleEffect(player.isPlaying ? 1.0 : 0.87)
                                    .animation(.spring(response: 0.48, dampingFraction: 0.72), value: player.isPlaying)

                                if player.isLoadingStream {
                                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                                        .fill(Color.black.opacity(0.42))
                                        .frame(width: artworkSide, height: artworkSide)
                                    VStack(spacing: 10) {
                                        ProgressView()
                                            .tint(MuzicTheme.warmCream)
                                            .scaleEffect(1.2)
                                        Text("Đang tải luồng âm thanh...")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(MuzicTheme.warmCream)
                                    }
                                }
                            }
                            .transition(.opacity.combined(with: .scale(scale: 0.96)))
                        }

                        Spacer(minLength: 14)

                        trackInfoRow(for: track)
                            .padding(.bottom, 14)

                        PlaybackScrubber(
                            formatBadge: track.formatBadge,
                            isLossless: track.isLossless,
                            isOnline: track.isOnline
                        )
                        .padding(.bottom, isCompactHeight ? 16 : 24)

                        transportControls
                            .padding(.bottom, isCompactHeight ? 16 : 26)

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
                .sheet(isPresented: $showPersonalization) {
                    PersonalizationSettingsView()
                }
                .sheet(isPresented: $showEditSong) {
                    if let song = track.localSong {
                        EditSongView(song: song)
                    }
                }
                .sheet(isPresented: $showAddToPlaylist) {
                    if let song = track.localSong {
                        AddToPlaylistPickerSheet(songsToAdd: [song])
                    }
                }
            } else {
                VStack(spacing: 14) {
                    Image(systemName: "music.note")
                        .font(.largeTitle)
                        .foregroundStyle(MuzicTheme.warmCream.opacity(0.6))
                    Text("Chưa chọn bài hát")
                        .foregroundStyle(MuzicTheme.warmCream)
                    Button("Đóng") { dismiss() }
                        .buttonStyle(.borderedProminent)
                }
            }
        }
        .preferredColorScheme(.dark)
        .statusBarHidden(false)
    }

    private func headerBar(for track: PlaybackTrack) -> some View {
        VStack(spacing: 10) {
            Capsule(style: .continuous)
                .fill(MuzicTheme.warmCream.opacity(0.35))
                .frame(width: 40, height: 5)

            HStack {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(MuzicTheme.warmCream.opacity(0.88))
                        .frame(width: 36, height: 36)
                        .background(Color.white.opacity(0.12), in: Circle())
                }
                .buttonStyle(.plain)

                Spacer()

                VStack(spacing: 1) {
                    Text(track.isOnline ? "MUZIC • TRỰC TUYẾN" : "MUZIC • ĐANG PHÁT")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(1.2)
                        .foregroundStyle(MuzicTheme.warmGold.opacity(0.85))

                    Text(track.album)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(MuzicTheme.warmCream.opacity(0.92))
                        .lineLimit(1)
                }
                .padding(.horizontal, 10)

                Spacer()

                Menu {
                    if let song = track.localSong {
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
                    } else if let online = track.onlineTrack {
                        Button {
                            downloadManager.startDownload(track: online, context: modelContext)
                        } label: {
                            Label("Tải về nghe Offline", systemImage: "arrow.down.circle")
                        }
                    }

                    Button {
                        showPersonalization = true
                    } label: {
                        Label("Cá nhân hóa nền...", systemImage: "sparkles")
                    }

                    Button {
                        showSleepTimer = true
                    } label: {
                        Label("Hẹn giờ tắt nhạc", systemImage: "moon.zzz")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(MuzicTheme.warmCream.opacity(0.88))
                        .frame(width: 36, height: 36)
                        .background(Color.white.opacity(0.12), in: Circle())
                }
            }
        }
    }

    private func trackInfoRow(for track: PlaybackTrack) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(track.title)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(MuzicTheme.warmCream)
                    .lineLimit(1)

                Text(track.artist)
                    .font(.body)
                    .foregroundStyle(MuzicTheme.warmCream.opacity(0.74))
                    .lineLimit(1)
            }

            Spacer()

            if let online = track.onlineTrack {
                let isDownloaded = libraryManager.downloadedSong(forVideoID: online.videoID, in: allSongs) != nil
                DownloadProgressButton(
                    state: downloadManager.state(for: online.videoID),
                    isDownloaded: isDownloaded,
                    compact: false,
                    tintColor: MuzicTheme.warmGold,
                    onDownload: {
                        downloadManager.startDownload(track: online, context: modelContext)
                    },
                    onCancel: {
                        downloadManager.cancelDownload(videoID: online.videoID)
                    }
                )
            } else if let song = track.localSong {
                Button {
                    favoriteHaptic += 1
                    libraryManager.toggleFavorite(song, context: modelContext)
                } label: {
                    Image(systemName: song.isFavorite ? "heart.fill" : "heart")
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(song.isFavorite ? MuzicTheme.warmGold : MuzicTheme.warmCream.opacity(0.82))
                        .symbolEffect(.bounce, value: song.isFavorite)
                        .frame(width: 44, height: 44)
                        .background(Color.white.opacity(0.12), in: Circle())
                }
                .buttonStyle(.plain)
                .sensoryFeedback(.impact(flexibility: .soft), trigger: favoriteHaptic)
            }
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
                    .foregroundStyle(player.isShuffled ? MuzicTheme.warmGold : MuzicTheme.warmCream.opacity(0.62))
                    .frame(width: 44, height: 44)
                    .overlay(alignment: .bottom) {
                        if player.isShuffled {
                            Circle()
                                .fill(MuzicTheme.warmGold)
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
                    .foregroundStyle(MuzicTheme.warmCream)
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
                        .fill(MuzicTheme.warmCream)
                        .frame(width: 72, height: 72)
                        .shadow(color: .black.opacity(0.36), radius: 14, y: 6)

                    if player.isLoadingStream {
                        ProgressView()
                            .tint(Color(hex: MuzicTheme.oledDarkHex))
                    } else {
                        Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 30, weight: .bold))
                            .foregroundStyle(Color(hex: MuzicTheme.oledDarkHex))
                            .offset(x: player.isPlaying ? 0 : 2)
                            .contentTransition(.symbolEffect(.replace))
                    }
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
                    .foregroundStyle(MuzicTheme.warmCream)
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
                    .foregroundStyle(player.repeatMode != .off ? MuzicTheme.warmGold : MuzicTheme.warmCream.opacity(0.62))
                    .frame(width: 44, height: 44)
                    .overlay(alignment: .bottom) {
                        if player.repeatMode != .off {
                            Circle()
                                .fill(MuzicTheme.warmGold)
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
            Button {
                toggleHaptic += 1
                withAnimation(.spring(response: 0.36, dampingFraction: 0.82)) {
                    showLyrics.toggle()
                }
            } label: {
                Image(systemName: showLyrics ? "quote.bubble.fill" : "quote.bubble")
                    .font(.title3)
                    .foregroundStyle(showLyrics ? Color(hex: MuzicTheme.oledDarkHex) : MuzicTheme.warmCream.opacity(0.86))
                    .frame(width: 44, height: 44)
                    .background(showLyrics ? MuzicTheme.warmCream : Color.white.opacity(0.11), in: Circle())
            }
            .buttonStyle(.plain)

            Spacer()

            AirPlayRoutePickerView(
                tintColor: UIColor(hex: MuzicTheme.warmCreamHex).withAlphaComponent(0.9),
                activeTintColor: UIColor(hex: MuzicTheme.warmGoldHex)
            )
            .frame(width: 44, height: 44)
            .background(Color.white.opacity(0.11), in: Circle())

            Spacer()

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
                .foregroundStyle(player.isSleepTimerActive ? Color(hex: MuzicTheme.oledDarkHex) : MuzicTheme.warmCream.opacity(0.86))
                .padding(.horizontal, player.isSleepTimerActive ? 12 : 0)
                .frame(minWidth: 44, minHeight: 44)
                .background(player.isSleepTimerActive ? MuzicTheme.warmCream : Color.white.opacity(0.11), in: Capsule())
            }
            .buttonStyle(.plain)

            Spacer()

            Button {
                toggleHaptic += 1
                showQueue = true
            } label: {
                Image(systemName: "list.bullet")
                    .font(.title3)
                    .foregroundStyle(MuzicTheme.warmCream.opacity(0.86))
                    .frame(width: 44, height: 44)
                    .background(Color.white.opacity(0.11), in: Circle())
            }
            .buttonStyle(.plain)
        }
    }
}
