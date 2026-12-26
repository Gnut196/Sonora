import SwiftUI
import SwiftData
import UIKit

struct LibraryView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AudioPlayerManager.self) private var player
    @Environment(LibraryManager.self) private var libraryManager
    @Environment(PersonalizationManager.self) private var personalization

    @Query(sort: \Song.dateAdded, order: .reverse)
    private var allSongs: [Song]

    @State private var selectedFilter: LibraryFilter = .recentlyAdded
    @State private var showFileImporter = false
    @State private var showPersonalization = false
    @State private var songToEdit: Song?
    @State private var songForPlaylist: Song?
    @State private var songPendingDelete: Song?
    @State private var swipeHapticTrigger = 0

    private var filteredSongs: [Song] {
        switch selectedFilter {
        case .recentlyAdded:
            return allSongs.sorted { $0.dateAdded > $1.dateAdded }
        case .titleAZ:
            return allSongs.sorted {
                $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending
            }
        case .artist:
            return allSongs.sorted {
                let artistOrder = $0.artist.localizedCaseInsensitiveCompare($1.artist)
                if artistOrder == .orderedSame {
                    return $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending
                }
                return artistOrder == .orderedAscending
            }
        case .favorites:
            return allSongs.filter(\.isFavorite).sorted { $0.dateAdded > $1.dateAdded }
        case .recentlyPlayed:
            return allSongs
                .filter { $0.lastPlayedAt != nil }
                .sorted { ($0.lastPlayedAt ?? .distantPast) > ($1.lastPlayedAt ?? .distantPast) }
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                PersonalAmbientBackground()

                List {
                    // Personalized Hero Banner with PersonalBackground (top-aligned to keep faces uncropped)
                    Section {
                        libraryHeroBanner
                            .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 10, trailing: 16))
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                    }

                    if allSongs.isEmpty {
                        Section {
                            emptyLibraryCard
                                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 16, trailing: 16))
                                .listRowBackground(Color.clear)
                                .listRowSeparator(.hidden)
                        }
                    } else {
                        Section {
                            VStack(spacing: 14) {
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 8) {
                                        ForEach(LibraryFilter.allCases) { filter in
                                            let isSelected = selectedFilter == filter
                                            Button {
                                                withAnimation(.snappy(duration: 0.25)) {
                                                    selectedFilter = filter
                                                }
                                            } label: {
                                                HStack(spacing: 6) {
                                                    Image(systemName: filter.icon)
                                                        .font(.caption.weight(.semibold))
                                                    Text(filter.rawValue)
                                                        .font(.subheadline.weight(.semibold))
                                                }
                                                .padding(.horizontal, 13)
                                                .padding(.vertical, 8)
                                                .foregroundStyle(isSelected ? MuzicTheme.onAccent : .primary)
                                                .background(
                                                    isSelected ? MuzicTheme.accent : MuzicTheme.surface,
                                                    in: Capsule()
                                                )
                                                .overlay {
                                                    if !isSelected {
                                                        Capsule().strokeBorder(MuzicTheme.subtleBorder, lineWidth: 0.7)
                                                    }
                                                }
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                    .padding(.horizontal, 16)
                                }
                                .padding(.horizontal, -16)

                                HStack(spacing: 12) {
                                    Button {
                                        player.playAll(filteredSongs, shuffled: false)
                                    } label: {
                                        Label("Phát tất cả", systemImage: "play.fill")
                                            .font(.subheadline.weight(.semibold))
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 12)
                                            .background(MuzicTheme.accent, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                                            .foregroundStyle(MuzicTheme.onAccent)
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(filteredSongs.isEmpty)

                                    Button {
                                        player.playAll(filteredSongs, shuffled: true)
                                    } label: {
                                        Label("Trộn bài", systemImage: "shuffle")
                                            .font(.subheadline.weight(.semibold))
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 12)
                                            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                                            .overlay {
                                                RoundedRectangle(cornerRadius: 13, style: .continuous)
                                                    .strokeBorder(MuzicTheme.subtleBorder, lineWidth: 0.8)
                                            }
                                            .foregroundStyle(MuzicTheme.accent)
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(filteredSongs.isEmpty)
                                }
                            }
                            .padding(.vertical, 2)
                            .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 10, trailing: 16))
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                        }

                        if filteredSongs.isEmpty {
                            ContentUnavailableView(
                                selectedFilter == .favorites ? "Chưa có bài hát yêu thích" : "Chưa có lịch sử nghe",
                                systemImage: selectedFilter.icon,
                                description: Text(
                                    selectedFilter == .favorites
                                        ? "Chạm vào biểu tượng trái tim để lưu những bài hát bạn yêu thích."
                                        : "Các bài hát bạn phát sẽ xuất hiện tại đây."
                                )
                            )
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                        } else {
                            Section {
                                ForEach(filteredSongs) { song in
                                    SongRowView(
                                        song: song,
                                        isCurrent: player.currentSong?.id == song.id,
                                        isPlaying: player.isPlaying && player.currentSong?.id == song.id,
                                        onTap: {
                                            player.play(song: song, in: filteredSongs)
                                        },
                                        onPlayNext: {
                                            swipeHapticTrigger += 1
                                            player.playNext(song)
                                            libraryManager.showToast("Sẽ phát tiếp theo: \"\(song.title)\"")
                                        },
                                        onAddToQueue: {
                                            player.addToQueue(song)
                                            libraryManager.showToast("Đã thêm vào cuối hàng đợi.")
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
                                            swipeHapticTrigger += 1
                                            player.playNext(song)
                                            libraryManager.showToast("Phát tiếp theo: \"\(song.title)\"")
                                        } label: {
                                            Label("Phát tiếp theo", systemImage: "text.insert")
                                        }
                                        .tint(MuzicTheme.mossGreen)
                                    }
                                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                        Button(role: .destructive) {
                                            songPendingDelete = song
                                        } label: {
                                            Label("Xóa", systemImage: "trash")
                                        }
                                    }
                                }
                            } header: {
                                let totalDuration = filteredSongs.reduce(0) { $0 + $1.duration }
                                Text("\(filteredSongs.count) bài hát • \(TimeFormatter.formatTotalDuration(totalDuration))")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                    .textCase(nil)
                            }
                        }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .contentMargins(.bottom, player.currentTrack != nil ? 88 : 18, for: .scrollContent)
                .refreshable {
                    await libraryManager.scanAppDocuments(context: modelContext)
                }
            }
            .navigationTitle("Thư viện")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        Task {
                            await libraryManager.scanAppDocuments(context: modelContext)
                        }
                    } label: {
                        Image(systemName: "arrow.triangle.2.circlepath")
                    }
                    .disabled(libraryManager.isBusy)
                    .accessibilityLabel("Quét thư mục App")

                    Button {
                        showFileImporter = true
                    } label: {
                        Image(systemName: "plus")
                            .fontWeight(.semibold)
                    }
                    .disabled(libraryManager.isBusy)
                    .accessibilityLabel("Nhập nhạc từ Tệp")

                    Button {
                        showPersonalization = true
                    } label: {
                        Image(systemName: "paintbrush.pointed")
                    }
                    .accessibilityLabel("Cá nhân hóa Muzic")
                }
            }
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: FileImportService.supportedImportTypes,
                allowsMultipleSelection: true
            ) { result in
                switch result {
                case .success(let urls):
                    Task {
                        await libraryManager.importPickedURLs(urls, context: modelContext)
                    }
                case .failure(let error):
                    libraryManager.showToast("Lỗi chọn tệp: \(error.localizedDescription)")
                }
            }
            .sheet(isPresented: $showPersonalization) {
                PersonalizationSettingsView()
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
            } message: {
                if let song = songPendingDelete {
                    Text("\"\(song.title)\" sẽ bị xóa vĩnh viễn khỏi thiết bị.")
                }
            }
            .sensoryFeedback(.impact(flexibility: .soft), trigger: swipeHapticTrigger)
        }
    }

    private var libraryHeroBanner: some View {
        ZStack(alignment: .bottomLeading) {
            GeometryReader { proxy in
                if let personalImage = personalization.personalUIImage {
                    Image(uiImage: personalImage)
                        .resizable()
                        .scaledToFill()
                        .frame(width: proxy.size.width, height: proxy.size.height, alignment: .top)
                        .clipped()
                } else {
                    LinearGradient(
                        colors: [MuzicTheme.mossGreen, MuzicTheme.warmBrown],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                }
            }

            // Gentle bottom film gradient so greeting & Muzic brand pop while faces remain bright above
            LinearGradient(
                stops: [
                    .init(color: Color.clear, location: 0.0),
                    .init(color: Color(hex: MuzicTheme.oledDarkHex).opacity(0.18), location: 0.45),
                    .init(color: Color(hex: MuzicTheme.oledDarkHex).opacity(0.76), location: 0.80),
                    .init(color: Color(hex: MuzicTheme.oledDarkHex).opacity(0.92), location: 1.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(MuzicTheme.timeBasedGreeting)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(MuzicTheme.warmGold)

                    Text("Muzic")
                        .font(.system(size: 30, weight: .bold, design: .serif))
                        .foregroundStyle(MuzicTheme.warmCream)

                    if !allSongs.isEmpty {
                        Text("\(allSongs.count) bài hát offline sẵn sàng")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(MuzicTheme.warmCream.opacity(0.76))
                    }
                }

                Spacer()

                Button {
                    showPersonalization = true
                } label: {
                    Label("Cá nhân hóa", systemImage: "sparkles")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(MuzicTheme.warmCream)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(.ultraThinMaterial, in: Capsule())
                        .overlay {
                            Capsule().strokeBorder(MuzicTheme.warmCream.opacity(0.22), lineWidth: 0.7)
                        }
                }
                .buttonStyle(.plain)
            }
            .padding(16)
        }
        .frame(height: 196)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(MuzicTheme.warmCream.opacity(0.16), lineWidth: 0.8)
        }
        .shadow(color: .black.opacity(0.32), radius: 14, y: 7)
        .id("hero_\(personalization.customImageVersion)")
    }

    private var emptyLibraryCard: some View {
        VStack(spacing: 18) {
            ZStack {
                Circle()
                    .fill(MuzicTheme.mossGreen.opacity(0.85))
                    .frame(width: 78, height: 78)
                Image(systemName: "waveform")
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundStyle(MuzicTheme.warmGold)
            }

            VStack(spacing: 6) {
                Text("Thư viện Offline đang trống")
                    .font(.title3.weight(.bold))

                Text("Nhập nhạc từ ứng dụng Tệp, chép vào thư mục Muzic, hoặc chuyển sang tab Tìm kiếm → Trực tuyến để nghe và tải nhạc ngay.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            VStack(spacing: 10) {
                Button {
                    showFileImporter = true
                } label: {
                    Label("Nhập nhạc từ ứng dụng Tệp", systemImage: "folder.badge.plus")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(MuzicTheme.accent, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                        .foregroundStyle(MuzicTheme.onAccent)
                }
                .buttonStyle(.plain)

                Button {
                    Task {
                        await libraryManager.scanAppDocuments(context: modelContext)
                    }
                } label: {
                    Label("Quét thư mục Muzic", systemImage: "arrow.triangle.2.circlepath")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                        .foregroundStyle(.primary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(22)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(MuzicTheme.subtleBorder, lineWidth: 0.8)
        }
    }
}
