import SwiftUI
import PhotosUI
import UIKit

struct PersonalizationSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(PersonalizationManager.self) private var personalization
    @AppStorage("muzic_appearance") private var appearanceRaw: String = AppAppearanceMode.dark.rawValue

    @State private var selectedPhotoItem: PhotosPickerItem?

    var body: some View {
        @Bindable var config = personalization

        NavigationStack {
            Form {
                Section("Xem trước không gian cá nhân") {
                    ZStack(alignment: .bottomLeading) {
                        if let uiImage = personalization.personalUIImage {
                            Image(uiImage: uiImage)
                                .resizable()
                                .scaledToFill()
                                .frame(height: 175)
                                .frame(maxWidth: .infinity, alignment: .top)
                                .blur(radius: personalization.isAmbientBackgroundEnabled ? personalization.ambientBlurRadius * 0.45 : 0)
                                .clipped()
                        } else {
                            LinearGradient(
                                colors: [MuzicTheme.mossGreen, MuzicTheme.warmBrown],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                            .frame(height: 175)
                        }

                        LinearGradient(
                            colors: [
                                Color.clear,
                                Color(hex: MuzicTheme.oledDarkHex).opacity(personalization.ambientDimOpacity)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )

                        VStack(alignment: .leading, spacing: 3) {
                            Text(MuzicTheme.timeBasedGreeting)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(MuzicTheme.warmGold)
                            Text("Muzic")
                                .font(.title2.weight(.bold))
                                .foregroundStyle(MuzicTheme.warmCream)
                        }
                        .padding(14)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(MuzicTheme.subtleBorder, lineWidth: 0.8)
                    }
                    .listRowInsets(EdgeInsets(top: 10, leading: 16, bottom: 10, trailing: 16))
                    .listRowBackground(Color.clear)
                }

                Section("Ảnh cá nhân") {
                    PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                        Label("Đổi ảnh mới từ Thư viện ảnh iPhone", systemImage: "photo.on.rectangle.angled")
                            .foregroundStyle(MuzicTheme.accent)
                    }

                    if personalization.hasCustomPhoto {
                        Button(role: .destructive) {
                            personalization.resetToDefaultPhoto()
                        } label: {
                            Label("Khôi phục ảnh gốc ban đầu", systemImage: "arrow.uturn.backward")
                        }
                    }
                }

                Section("Hiệu ứng nền mờ (Ambient Background)") {
                    Toggle("Bật ảnh nền cá nhân", isOn: $config.isAmbientBackgroundEnabled)
                        .tint(MuzicTheme.accent)

                    if personalization.isAmbientBackgroundEnabled {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("Độ mờ (Blur)")
                                Spacer()
                                Text("\(Int(personalization.ambientBlurRadius)) pt")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            Slider(value: $config.ambientBlurRadius, in: 0...55, step: 1)
                                .tint(MuzicTheme.accent)
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("Độ phủ tối (OLED Contrast)")
                                Spacer()
                                Text("\(Int(personalization.ambientDimOpacity * 100))%")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            Slider(value: $config.ambientDimOpacity, in: 0.30...0.88, step: 0.02)
                                .tint(MuzicTheme.accent)
                        }
                    }

                    Toggle("Luôn dùng ảnh cá nhân làm nền Now Playing", isOn: $config.alwaysUseInNowPlaying)
                        .tint(MuzicTheme.accent)

                    Toggle("Dùng ảnh cá nhân làm bìa mặc định khi thiếu artwork", isOn: $config.useAsFallbackArtwork)
                        .tint(MuzicTheme.accent)
                }

                Section("Chế độ hiển thị") {
                    Picker("Giao diện", selection: $appearanceRaw) {
                        ForEach(AppAppearanceMode.allCases) { mode in
                            Text(mode.rawValue).tag(mode.rawValue)
                        }
                    }
                    .pickerStyle(.segmented)
                }
            }
            .navigationTitle("Cá nhân hóa Muzic")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Xong") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .onChange(of: selectedPhotoItem) { _, newItem in
                guard let newItem else { return }
                Task {
                    if let data = try? await newItem.loadTransferable(type: Data.self) {
                        personalization.setCustomPersonalPhoto(rawData: data)
                        AudioPlayerManager.shared.refreshMetadataForCurrentSong()
                    }
                }
            }
        }
    }
}
