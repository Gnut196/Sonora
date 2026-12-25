import SwiftUI

struct DownloadProgressButton: View {
    let state: DownloadState
    let isDownloaded: Bool
    var compact: Bool = true
    var tintColor: Color = MuzicTheme.accent
    var onDownload: () -> Void
    var onCancel: () -> Void

    @State private var hapticTrigger = 0

    var body: some View {
        Group {
            if isDownloaded || state == .completed {
                if compact {
                    HStack(spacing: 4) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.body)
                        Text("Đã tải")
                            .font(.caption2.weight(.semibold))
                    }
                    .foregroundStyle(Color(hex: "#8FD19E"))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Color(hex: MuzicTheme.mossGreenHex).opacity(0.75), in: Capsule())
                } else {
                    Label("Đã tải về", systemImage: "checkmark.circle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color(hex: "#8FD19E"))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Color.white.opacity(0.14), in: Capsule())
                }
            } else if state.isActive {
                Button {
                    hapticTrigger += 1
                    onCancel()
                } label: {
                    HStack(spacing: 6) {
                        ZStack {
                            Circle()
                                .stroke(tintColor.opacity(0.25), lineWidth: 2.5)
                                .frame(width: 28, height: 28)

                            Circle()
                                .trim(from: 0, to: state.progressValue)
                                .stroke(tintColor, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                                .frame(width: 28, height: 28)
                                .animation(.linear(duration: 0.15), value: state.progressValue)

                            RoundedRectangle(cornerRadius: 2, style: .continuous)
                                .fill(tintColor)
                                .frame(width: 8, height: 8)
                        }

                        if case .downloading(let progress) = state {
                            Text("\(Int(progress * 100))%")
                                .font(.caption2.monospacedDigit().weight(.bold))
                                .foregroundStyle(tintColor)
                        } else if !compact {
                            Text(state == .saving ? "Lưu..." : "Kết nối...")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(tintColor)
                        }
                    }
                    .padding(.horizontal, compact ? 4 : 10)
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Hủy tải xuống")
            } else {
                Button {
                    hapticTrigger += 1
                    onDownload()
                } label: {
                    if compact {
                        Image(systemName: isFailed ? "arrow.clockwise.circle" : "arrow.down.circle")
                            .font(.title3.weight(.medium))
                            .foregroundStyle(isFailed ? .orange : tintColor)
                            .frame(width: 34, height: 34)
                            .contentShape(Rectangle())
                    } else {
                        Label(isFailed ? "Thử tải lại" : "Tải về", systemImage: isFailed ? "arrow.clockwise" : "arrow.down.circle")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(isFailed ? .orange : tintColor)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(Color.white.opacity(0.14), in: Capsule())
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Tải bài hát về máy")
            }
        }
        .sensoryFeedback(.impact(flexibility: .soft), trigger: hapticTrigger)
    }

    private var isFailed: Bool {
        if case .failed = state { return true }
        return false
    }
}
