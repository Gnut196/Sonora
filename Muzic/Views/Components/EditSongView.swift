import SwiftUI
import PhotosUI
import SwiftData
import UIKit

struct EditSongView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(LibraryManager.self) private var libraryManager

    let song: Song

    @State private var title: String
    @State private var artist: String
    @State private var album: String
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var newArtworkData: Data?
    @State private var removeArtwork: Bool = false

    init(song: Song) {
        self.song = song
        _title = State(initialValue: song.title)
        _artist = State(initialValue: song.artist)
        _album = State(initialValue: song.album)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(spacing: 14) {
                        previewArtwork
                            .frame(width: 170, height: 170)
                            .shadow(color: .black.opacity(0.35), radius: 18, y: 10)

                        HStack(spacing: 14) {
                            PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                                Label("Chọn ảnh bìa", systemImage: "photo.on.rectangle.angled")
                                    .font(.subheadline.weight(.semibold))
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .background(MuzicTheme.mossGreen, in: Capsule())
                                    .foregroundStyle(MuzicTheme.warmCream)
                            }
                            .buttonStyle(.plain)

                            if hasEffectiveArtwork {
                                Button(role: .destructive) {
                                    newArtworkData = nil
                                    removeArtwork = true
                                } label: {
                                    Text("Xóa ảnh")
                                        .font(.subheadline.weight(.medium))
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 8)
                                        .background(Color.red.opacity(0.14), in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .listRowBackground(Color.clear)
                }

                Section("Thông tin bài hát") {
                    TextField("Tên bài hát", text: $title)
                    TextField("Nghệ sĩ", text: $artist)
                    TextField("Album", text: $album)
                }

                Section("Thông tin tệp gốc") {
                    LabeledContent("Tên tệp", value: song.fileName)
                    LabeledContent("Định dạng", value: song.formatBadge)
                    LabeledContent("Dung lượng", value: TimeFormatter.formatFileSize(song.fileSize))
                    LabeledContent("Thời lượng", value: TimeFormatter.format(song.duration))
                    LabeledContent("Thư mục", value: song.folderPath.isEmpty ? "Thư mục gốc" : song.folderPath)
                    if let videoID = song.youtubeVideoID {
                        LabeledContent("YouTube ID", value: videoID)
                    }
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
            .navigationTitle("Chỉnh sửa thông tin")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hủy") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lưu") {
                        libraryManager.updateSongMetadata(
                            song,
                            title: title,
                            artist: artist,
                            album: album,
                            newArtworkRawData: newArtworkData,
                            removeArtwork: removeArtwork,
                            context: modelContext
                        )
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onChange(of: selectedPhotoItem) { _, newItem in
                guard let newItem else { return }
                Task {
                    if let loaded = try? await newItem.loadTransferable(type: Data.self) {
                        newArtworkData = loaded
                        removeArtwork = false
                    }
                }
            }
        }
    }

    private var hasEffectiveArtwork: Bool {
        if removeArtwork { return false }
        return newArtworkData != nil || song.hasEmbeddedOrSavedArtwork
    }

    @ViewBuilder
    private var previewArtwork: some View {
        if let newArtworkData, let uiImage = UIImage(data: newArtworkData) {
            Color.clear
                .overlay {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFill()
                }
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        } else if removeArtwork {
            let pair = MuzicTheme.fallbackHexPair(for: "\(title)-\(artist)")
            ZStack {
                LinearGradient(
                    colors: [Color(hex: pair.0), Color(hex: pair.1)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                Image(systemName: "music.note")
                    .font(.system(size: 54, weight: .semibold))
                    .foregroundStyle(MuzicTheme.warmCream.opacity(0.9))
            }
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        } else {
            ArtworkImageView(song: song, cornerRadius: 18)
        }
    }
}
