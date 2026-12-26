import SwiftUI
import SwiftData

struct SearchView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AudioPlayerManager.self) private var player
    @Environment(LibraryManager.self) private var libraryManager
    @Environment(DownloadManager.self) private var downloadManager

    @Query(sort: \Song.dateAdded, order: .reverse)
    private var allSongs: [Song]

    @Query(sort: \Playlist.dateModified, order: .reverse)
    private var allPlaylists: [Playlist]

    @State private var scope: SearchScope = .online
    @State private var query = ""

    // Online YouTube search state
    @State private var onlineResults: [OnlineTrack] = []
    @State private var continuationToken: String?
    @State private var isSearchingOnline = false
    @State private var isLoadingMoreOnline = false
    @State private var onlineErrorMessage: String?
    @State private var lastSearchedQuery = ""
    @State private var searchTask: Task<Void, Never>?

    @State private var songToEdit: Song?
    @State private var songForPlaylist: Song?
    @State private var songPendingDelete: Song?

    private let quickSuggestions = [
        "Nhạc Việt Chill",
        "Acoustic Ballad",
        "Lofi Study",
        "Sơn Tùng M-TP",
        "Đen Vâu",
        "Vũ. Indie",
        "Piano Thư Giãn"
    ]

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var matchedOfflineSongs: [Song] {
        guard !trimmedQuery.isEmpty else { return [] }
        return allSongs.filter {
            VietnameseSearchHelper.matches(normalizedTarget: $0.searchNormalizedText, query: trimmedQuery)
        }
    }

    private var matchedPlaylists: [Playlist] {
        guard !trimmedQuery.isEmpty else { return [] }
        return allPlaylists.filter {
            VietnameseSearchHelper.matches(
                normalizedTarget: VietnameseSearchHelper.normalize($0.name),
                query: trimmedQuery
            )
        }
    }

    private var downloadedSongs: [Song] {
        allSongs.filter { $0.youtubeVideoID != nil }
    }

    private var losslessSongs: [Song] {
        allSongs.filter(\.isLossless)
    }

    private var favoriteSongs: [Song] {
        allSongs.filter(\.isFavorite)
    }

    private var topArtists: [(name: String, songs: [Song])] {
        let grouped = Dictionary(grouping: allSongs, by: \.artist)
        return grouped
            .map { (name: $0.key, songs: $0.value) }
            .sorted { $0.songs.count > $1.songs.count }
            .prefix(8)
            .map { $0 }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                PersonalAmbientBackground()

                VStack(spacing: 0) {
                    // Scope Switcher: Offline Library vs Online YouTube
                    Picker("Nguồn tìm kiếm", selection: $scope) {
                        ForEach(SearchScope.allCases) { item in
                            Text(item.rawValue).tag(item)
                        }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)

                    Group {
                        switch scope {
                        case .offline:
                            offlineContent
                        case .online:
                            onlineContent
                        }
                    }
                }
            }
            .navigationTitle("Tìm kiếm")
            .searchable(
                text: $query,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: scope == .online
                    ? "Tìm bài hát, ca sĩ trên YouTube..."
                    : "Tìm trong Thư viện Offline (không dấu)..."
            )
            .onSubmit(of: .search) {
                if scope == .online {
                    performOnlineSearch(for: query)
                }
            }
            .onChange(of: scope) { _, newScope in
                if newScope == .online && !trimmedQuery.isEmpty && lastSearchedQuery != trimmedQuery {
                    performOnlineSearch(for: trimmedQuery)
                }
            }
            .onChange(of: query) { _, newValue in
                if newValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    searchTask?.cancel()
                    onlineResults = []
                    continuationToken = nil
                    onlineErrorMessage = nil
                    lastSearchedQuery = ""
                    isSearchingOnline = false
                }
            }
            .sheet(item: $songToEdit) { song in
                EditSongView(song: song)
            }
            .sheet(item: $songForPlaylist) { song in
                AddToPlaylistPickerSheet(songsToAdd: [song])
            }
            .confirmationDialog(
                "Xóa bài hát?",
                isPresented: Binding(
                    get: { songPendingDelete != nil },
                    set: { if !$0 { songPendingDelete = nil } }
                ),
                titleVisibility: .visible
            ) {
                if let song = songPendingDelete {
                    Button("Xóa khỏi thư viện & xóa tệp", role: .destructive) {
                        libraryManager.deleteSong(song, deleteFileFromDisk: true, context: modelContext)
                        songPendingDelete = nil
                    }
                    Button("Hủy", role: .cancel) {
                        songPendingDelete = nil
                    }
                }
            }
        }
    }

    // MARK: - Online YouTube Search View

    @ViewBuilder
    private var onlineContent: some View {
        if isSearchingOnline && onlineResults.isEmpty {
            VStack(spacing: 14) {
                Spacer()
                ProgressView()
                    .scaleEffect(1.15)
                    .tint(MuzicTheme.accent)
                Text("Đang tìm nhạc trên YouTube...")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
            }
        } else if let error = onlineErrorMessage, onlineResults.isEmpty {
            VStack(spacing: 14) {
                Spacer()
                Image(systemName: "wifi.exclamationmark")
                    .font(.system(size: 42))
                    .foregroundStyle(MuzicTheme.accent)
                Text("Không thể tải kết quả")
                    .font(.headline)
                Text(error)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
                Button("Thử lại") {
                    performOnlineSearch(for: trimmedQuery)
                }
                .buttonStyle(.borderedProminent)
                .tint(MuzicTheme.accent)
                Spacer()
            }
        } else if onlineResults.isEmpty {
            onlineDiscoverLanding
        } else {
            List {
                Section {
                    ForEach(onlineResults) { track in
                        let localSong = libraryManager.downloadedSong(forVideoID: track.videoID, in: allSongs)
                        let isDownloaded = localSong != nil
                        let isCurrent = player.currentTrack?.youtubeVideoID == track.videoID

                        onlineTrackRow(
                            track: track,
                            isCurrent: isCurrent,
                            isPlaying: player.isPlaying && isCurrent,
                            isDownloaded: isDownloaded
                        ) {
                            player.play(
                                onlineTrack: track,
                                in: onlineResults,
                                existingLocalSongs: allSongs
                            )
                        }
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 7, leading: 16, bottom: 7, trailing: 12))
                        .swipeActions(edge: .leading, allowsFullSwipe: true) {
                            Button {
                                if let localSong {
                                    player.playNext(localSong)
                                } else {
                                    player.playNext(track: .online(track))
                                }
                                libraryManager.showToast("Phát tiếp theo: \"\(track.title)\"")
                            } label: {
                                Label("Phát tiếp theo", systemImage: "text.insert")
                            }
                            .tint(MuzicTheme.mossGreen)
                        }
                    }

                    if let token = continuationToken, !token.isEmpty {
                        Button {
                            loadMoreOnlineResults()
                        } label: {
                            HStack(spacing: 8) {
                                if isLoadingMoreOnline {
                                    ProgressView().controlSize(.small)
                                }
                                Text(isLoadingMoreOnline ? "Đang tải thêm..." : "Tải thêm kết quả")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(MuzicTheme.accent)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                        }
                        .disabled(isLoadingMoreOnline)
                        .listRowBackground(Color.clear)
                    }
                } header: {
                    HStack {
                        Text("Kết quả Video (\(onlineResults.count))")
                        Spacer()
                        if downloadManager.activeDownloadCount > 0 {
                            Text("Đang tải \(downloadManager.activeDownloadCount) bài")
                                .foregroundStyle(MuzicTheme.accent)
                        }
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(nil)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .contentMargins(.bottom, player.currentTrack != nil ? 86 : 16, for: .scrollContent)
        }
    }

    private func onlineTrackRow(
        track: OnlineTrack,
        isCurrent: Bool,
        isPlaying: Bool,
        isDownloaded: Bool,
        onTap: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 12) {
            ZStack(alignment: .bottomTrailing) {
                OnlineThumbnailView(url: track.bestThumbnailURL, seed: track.videoID, cornerRadius: 10)
                    .frame(width: 64, height: 50)

                if isCurrent {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.black.opacity(0.45))
                        .frame(width: 64, height: 50)
                        .overlay {
                            NowPlayingEqualizerBars(isPlaying: isPlaying, color: MuzicTheme.warmGold)
                        }
                } else {
                    Text(track.durationText)
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 4.5)
                        .padding(.vertical, 1.5)
                        .background(Color.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                        .padding(3)
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(track.title)
                    .font(.subheadline.weight(isCurrent ? .bold : .semibold))
                    .foregroundStyle(isCurrent ? MuzicTheme.accent : .primary)
                    .lineLimit(2)

                HStack(spacing: 6) {
                    Text(track.artist)
                        .lineLimit(1)
                    if let views = track.viewCountText, !views.isEmpty {
                        Text("• \(views)")
                            .lineLimit(1)
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            Spacer(minLength: 6)

            DownloadProgressButton(
                state: downloadManager.state(for: track.videoID),
                isDownloaded: isDownloaded,
                compact: true,
                tintColor: MuzicTheme.accent,
                onDownload: {
                    downloadManager.startDownload(track: track, context: modelContext)
                },
                onCancel: {
                    downloadManager.cancelDownload(videoID: track.videoID)
                }
            )

            Menu {
                Button {
                    if let local = libraryManager.downloadedSong(forVideoID: track.videoID, in: allSongs) {
                        player.playNext(local)
                    } else {
                        player.playNext(track: .online(track))
                    }
                    libraryManager.showToast("Phát tiếp theo: \"\(track.title)\"")
                } label: {
                    Label("Phát tiếp theo", systemImage: "text.insert")
                }

                Button {
                    if let local = libraryManager.downloadedSong(forVideoID: track.videoID, in: allSongs) {
                        player.addToQueue(local)
                    } else {
                        player.addToQueue(track: .online(track))
                    }
                    libraryManager.showToast("Đã thêm vào cuối hàng đợi.")
                } label: {
                    Label("Thêm vào hàng đợi", systemImage: "text.append")
                }

                if !isDownloaded {
                    Button {
                        downloadManager.startDownload(track: track, context: modelContext)
                    } label: {
                        Label("Tải về nghe Offline (.m4a)", systemImage: "arrow.down.circle")
                    }
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 26, height: 36)
                    .contentShape(Rectangle())
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
    }

    private var onlineDiscoverLanding: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Image(systemName: "play.circle.fill")
                            .font(.title2)
                            .foregroundStyle(MuzicTheme.accent)
                        Text("Nghe trực tuyến & Tải về .m4a")
                            .font(.headline)
                    }
                    Text("Tìm kiếm trực tiếp trên YouTube (đã lọc chỉ lấy Video nhạc, loại bỏ Shorts và Livestream). Chạm để phát nền ngay hoặc bấm tải về lưu vào Thư viện Offline.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(MuzicTheme.subtleBorder, lineWidth: 0.8)
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("Gợi ý tìm nhanh")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)

                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), spacing: 10)], spacing: 10) {
                        ForEach(quickSuggestions, id: \.self) { term in
                            Button {
                                query = term
                                performOnlineSearch(for: term)
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "magnifyingglass")
                                        .font(.caption)
                                        .foregroundStyle(MuzicTheme.accent)
                                    Text(term)
                                        .font(.subheadline.weight(.medium))
                                        .lineLimit(1)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                                .background(MuzicTheme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .strokeBorder(MuzicTheme.subtleBorder, lineWidth: 0.7)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
        }
        .contentMargins(.bottom, player.currentTrack != nil ? 88 : 20, for: .scrollContent)
    }

    // MARK: - Offline Library Search View

    @ViewBuilder
    private var offlineContent: some View {
        if trimmedQuery.isEmpty {
            offlineQuickCollections
        } else if matchedOfflineSongs.isEmpty && matchedPlaylists.isEmpty {
            ContentUnavailableView.search(text: query)
        } else {
            List {
                if !matchedPlaylists.isEmpty {
                    Section("Playlist (\(matchedPlaylists.count))") {
                        ForEach(matchedPlaylists) { playlist in
                            NavigationLink {
                                PlaylistDetailView(playlist: playlist)
                            } label: {
                                HStack(spacing: 12) {
                                    PlaylistArtworkView(playlist: playlist, cornerRadius: 8)
                                        .frame(width: 46, height: 46)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(playlist.name)
                                            .font(.subheadline.weight(.semibold))
                                        Text("\(playlist.entries.count) bài hát")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .listRowBackground(Color.clear)
                        }
                    }
                }

                if !matchedOfflineSongs.isEmpty {
                    Section("Bài hát Offline (\(matchedOfflineSongs.count))") {
                        ForEach(matchedOfflineSongs) { song in
                            SongRowView(
                                song: song,
                                isCurrent: player.currentSong?.id == song.id,
                                isPlaying: player.isPlaying && player.currentSong?.id == song.id,
                                onTap: {
                                    player.play(song: song, in: matchedOfflineSongs)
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
                                    songForPlaylist = song
                                },
                                onToggleFavorite: {
                                    libraryManager.toggleFavorite(song, context: modelContext)
                                },
                                onEdit: {
                                    songToEdit = song
                                },
                                onDelete: {
                                    songPendingDelete = song
                                }
                            )
                            .listRowBackground(Color.clear)
                            .listRowInsets(EdgeInsets(top: 7, leading: 16, bottom: 7, trailing: 12))
                            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                                Button {
                                    player.playNext(song)
                                    libraryManager.showToast("Phát tiếp theo: \"\(song.title)\"")
                                } label: {
                                    Label("Phát tiếp theo", systemImage: "text.insert")
                                }
                                .tint(MuzicTheme.mossGreen)
                            }
                        }
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .contentMargins(.bottom, player.currentTrack != nil ? 86 : 16, for: .scrollContent)
        }
    }

    private var offlineQuickCollections: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    quickCollectionCard(
                        title: "Yêu thích",
                        subtitle: "\(favoriteSongs.count) bài hát",
                        icon: "heart.fill",
                        colors: [MuzicTheme.warmBrown, Color(hex: "#6B4232")]
                    ) {
                        if !favoriteSongs.isEmpty {
                            player.playAll(favoriteSongs, shuffled: false)
                        } else {
                            libraryManager.showToast("Chưa có bài hát yêu thích nào.")
                        }
                    }

                    quickCollectionCard(
                        title: "Đã tải từ YouTube",
                        subtitle: "\(downloadedSongs.count) bài .m4a offline",
                        icon: "arrow.down.circle.fill",
                        colors: [MuzicTheme.mossGreen, Color(hex: "#1A2922")]
                    ) {
                        if !downloadedSongs.isEmpty {
                            player.playAll(downloadedSongs, shuffled: false)
                        } else {
                            scope = .online
                        }
                    }

                    quickCollectionCard(
                        title: "Lossless",
                        subtitle: "\(losslessSongs.count) bài FLAC/WAV/ALAC",
                        icon: "waveform",
                        colors: [Color(hex: "#3A4E42"), MuzicTheme.mossGreen]
                    ) {
                        if !losslessSongs.isEmpty {
                            player.playAll(losslessSongs, shuffled: false)
                        } else {
                            libraryManager.showToast("Chưa có tệp nhạc Lossless nào.")
                        }
                    }

                    quickCollectionCard(
                        title: "Trộn toàn thư viện",
                        subtitle: "\(allSongs.count) bài hát",
                        icon: "shuffle",
                        colors: [Color(hex: "#5B4433"), MuzicTheme.warmBrown]
                    ) {
                        if !allSongs.isEmpty {
                            player.playAll(allSongs, shuffled: true)
                        } else {
                            libraryManager.showToast("Thư viện hiện đang trống.")
                        }
                    }
                }

                if !topArtists.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Nghệ sĩ trong thư viện")
                            .font(.headline)

                        ForEach(topArtists, id: \.name) { entry in
                            Button {
                                query = entry.name
                            } label: {
                                HStack(spacing: 12) {
                                    if let sample = entry.songs.first {
                                        ArtworkImageView(song: sample, cornerRadius: 22)
                                            .frame(width: 44, height: 44)
                                    }

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(entry.name)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)
                                        Text("\(entry.songs.count) bài hát")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }

                                    Spacer()

                                    Image(systemName: "chevron.right")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.tertiary)
                                }
                                .padding(.vertical, 6)
                                .padding(.horizontal, 12)
                                .background(MuzicTheme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
        }
        .contentMargins(.bottom, player.currentTrack != nil ? 88 : 20, for: .scrollContent)
    }

    private func quickCollectionCard(
        title: String,
        subtitle: String,
        icon: String,
        colors: [Color],
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: icon)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(MuzicTheme.warmGold)

                Spacer(minLength: 4)

                Text(title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(MuzicTheme.warmCream)
                    .lineLimit(1)

                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(MuzicTheme.warmCream.opacity(0.78))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 100, alignment: .leading)
            .padding(14)
            .background(
                LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing),
                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(MuzicTheme.warmCream.opacity(0.12), lineWidth: 0.7)
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: - Online Search Execution

    private func performOnlineSearch(for rawQuery: String) {
        let cleaned = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return }

        searchTask?.cancel()
        lastSearchedQuery = cleaned
        isSearchingOnline = true
        onlineErrorMessage = nil

        searchTask = Task {
            do {
                let page = try await YouTubeMusicService.shared.search(query: cleaned)
                guard !Task.isCancelled else { return }
                onlineResults = page.tracks
                continuationToken = page.continuationToken
                if page.tracks.isEmpty {
                    onlineErrorMessage = "Không tìm thấy video nhạc phù hợp cho \"\(cleaned)\"."
                }
            } catch {
                guard !Task.isCancelled else { return }
                onlineErrorMessage = error.localizedDescription
            }
            isSearchingOnline = false
        }
    }

    private func loadMoreOnlineResults() {
        guard let token = continuationToken, !token.isEmpty, !isLoadingMoreOnline else { return }
        isLoadingMoreOnline = true

        Task {
            do {
                let page = try await YouTubeMusicService.shared.search(query: lastSearchedQuery, continuationToken: token)
                let existingIDs = Set(onlineResults.map(\.videoID))
                let uniqueNew = page.tracks.filter { !existingIDs.contains($0.videoID) }
                onlineResults.append(contentsOf: uniqueNew)
                continuationToken = page.continuationToken
            } catch {
                libraryManager.showToast("Không thể tải thêm kết quả: \(error.localizedDescription)")
            }
            isLoadingMoreOnline = false
        }
    }
}
