import SwiftUI

struct PlaybackScrubber: View {
    @Environment(AudioPlayerManager.self) private var player

    let formatBadge: String
    let isLossless: Bool
    let isOnline: Bool

    @State private var isDragging = false
    @State private var hapticTrigger = 0

    var body: some View {
        VStack(spacing: 10) {
            GeometryReader { proxy in
                let width = max(1, proxy.size.width)
                let fraction = player.progress

                ZStack(alignment: .leading) {
                    Capsule(style: .continuous)
                        .fill(MuzicTheme.warmCream.opacity(0.24))
                        .frame(height: isDragging ? 9 : 5.5)

                    Capsule(style: .continuous)
                        .fill(MuzicTheme.warmCream.opacity(isDragging ? 1.0 : 0.92))
                        .frame(width: max(0, min(width, width * fraction)), height: isDragging ? 9 : 5.5)
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            if !isDragging {
                                isDragging = true
                                hapticTrigger += 1
                                player.beginScrubbing()
                            }
                            let ratio = min(1, max(0, value.location.x / width))
                            player.updateScrubbing(to: ratio * player.duration)
                        }
                        .onEnded { value in
                            let ratio = min(1, max(0, value.location.x / width))
                            player.updateScrubbing(to: ratio * player.duration)
                            player.endScrubbing()
                            withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                                isDragging = false
                            }
                        }
                )
            }
            .frame(height: 26)
            .animation(.spring(response: 0.22, dampingFraction: 0.8), value: isDragging)
            .sensoryFeedback(.selection, trigger: hapticTrigger)

            HStack {
                Text(TimeFormatter.format(player.displayedTime))
                    .font(.caption.monospacedDigit().weight(.medium))
                    .foregroundStyle(MuzicTheme.warmCream.opacity(0.76))

                Spacer()

                HStack(spacing: 4) {
                    if isLossless {
                        Image(systemName: "waveform")
                            .font(.system(size: 9, weight: .bold))
                    } else if isOnline {
                        Image(systemName: "dot.radiowaves.left.and.right")
                            .font(.system(size: 9, weight: .bold))
                    }
                    Text(isLossless ? "LOSSLESS • \(formatBadge)" : formatBadge)
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                }
                .foregroundStyle(MuzicTheme.warmCream.opacity(0.82))
                .padding(.horizontal, 9)
                .padding(.vertical, 3)
                .background(MuzicTheme.mossGreen.opacity(0.65), in: Capsule())

                Spacer()

                Text(TimeFormatter.formatRemaining(current: player.displayedTime, duration: player.duration))
                    .font(.caption.monospacedDigit().weight(.medium))
                    .foregroundStyle(MuzicTheme.warmCream.opacity(0.76))
            }
        }
    }
}
