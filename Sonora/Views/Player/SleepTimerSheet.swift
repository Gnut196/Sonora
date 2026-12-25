import SwiftUI

struct SleepTimerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AudioPlayerManager.self) private var player

    @State private var selectionHaptic = 0

    var body: some View {
        NavigationStack {
            List {
                if player.isSleepTimerActive {
                    Section {
                        HStack(spacing: 12) {
                            Image(systemName: "moon.zzz.fill")
                                .font(.title2)
                                .foregroundStyle(SonoraTheme.accent)

                            VStack(alignment: .leading, spacing: 2) {
                                Text("Hẹn giờ đang bật")
                                    .font(.subheadline.weight(.semibold))
                                if let remaining = player.sleepTimerRemaining {
                                    Text("Tự động dừng sau \(TimeFormatter.format(remaining))")
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                } else {
                                    Text("Tự động dừng khi phát hết bài hiện tại")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }

                            Spacer()

                            Button("Hủy") {
                                selectionHaptic += 1
                                player.setSleepTimer(.off)
                            }
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.red)
                        }
                        .padding(.vertical, 4)
                    }
                }

                Section("Tự động tắt nhạc sau") {
                    ForEach(SleepTimerOption.presets) { option in
                        Button {
                            selectionHaptic += 1
                            player.setSleepTimer(option)
                            dismiss()
                        } label: {
                            HStack {
                                Label(
                                    option.title,
                                    systemImage: option == .endOfTrack ? "music.note" : "timer"
                                )
                                .foregroundStyle(.primary)

                                Spacer()

                                if player.sleepTimerOption == option {
                                    Image(systemName: "checkmark")
                                        .fontWeight(.semibold)
                                        .foregroundStyle(SonoraTheme.accent)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Hẹn giờ tắt nhạc")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
            .sensoryFeedback(.selection, trigger: selectionHaptic)
        }
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
    }
}
