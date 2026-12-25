import SwiftUI

struct LyricsView: View {
    @Environment(AudioPlayerManager.self) private var player
    @State private var seekHapticTrigger = 0

    var body: some View {
        let lyrics = player.currentLyrics

        if lyrics.isEmpty {
            VStack(spacing: 14) {
                Image(systemName: "quote.bubble")
                    .font(.system(size: 42, weight: .light))
                    .foregroundStyle(MuzicTheme.warmCream.opacity(0.55))

                Text("Chưa có lời bài hát")
                    .font(.headline)
                    .foregroundStyle(MuzicTheme.warmCream.opacity(0.92))

                Text("Đặt tệp .lrc trùng tên cùng thư mục với bài hát trong ứng dụng Tệp, hoặc sử dụng file có nhúng lời bài hát trong metadata.")
                    .font(.subheadline)
                    .foregroundStyle(MuzicTheme.warmCream.opacity(0.64))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 28)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 20) {
                        HStack(spacing: 6) {
                            Image(systemName: lyrics.isSynchronized ? "waveform.and.magnifyingglass" : "text.alignleft")
                                .font(.caption2)
                            Text(lyrics.isSynchronized ? "Lời đồng bộ • \(lyrics.sourceLabel)" : lyrics.sourceLabel)
                                .font(.caption.weight(.medium))
                        }
                        .foregroundStyle(MuzicTheme.warmCream.opacity(0.58))
                        .padding(.top, 12)

                        ForEach(Array(lyrics.lines.enumerated()), id: \.element.id) { index, line in
                            let isActive = lyrics.isSynchronized && player.activeLyricIndex == index

                            Text(line.text)
                                .font(.system(size: isActive ? 24 : 20, weight: isActive ? .bold : .semibold, design: .rounded))
                                .foregroundStyle(MuzicTheme.warmCream.opacity(
                                    lyrics.isSynchronized ? (isActive ? 1.0 : 0.40) : 0.90
                                ))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .scaleEffect(isActive ? 1.0 : 0.97, anchor: .leading)
                                .animation(.spring(response: 0.35, dampingFraction: 0.82), value: isActive)
                                .id(index)
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    if let time = line.time {
                                        seekHapticTrigger += 1
                                        player.seek(to: time)
                                    }
                                }
                        }

                        Color.clear.frame(height: 80)
                    }
                    .padding(.horizontal, 8)
                }
                .mask(
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0.0),
                            .init(color: .black, location: 0.08),
                            .init(color: .black, location: 0.88),
                            .init(color: .clear, location: 1.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .onChange(of: player.activeLyricIndex) { _, newIndex in
                    guard let newIndex else { return }
                    withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) {
                        proxy.scrollTo(newIndex, anchor: .center)
                    }
                }
                .onAppear {
                    if let activeIndex = player.activeLyricIndex {
                        proxy.scrollTo(activeIndex, anchor: .center)
                    }
                }
            }
            .sensoryFeedback(.selection, trigger: seekHapticTrigger)
        }
    }
}
