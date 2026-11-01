import SwiftUI
import VoiceInputCore

struct RewriteLoadingContent: View {
    let reduceMotion: Bool
    let onCancel: () -> Void

    var body: some View {
        ZStack(alignment: .topLeading) {
            RewriteWorkingIndicator(reduceMotion: reduceMotion)
                .offset(x: 14, y: 6)
            Rectangle().fill(Color.primary.opacity(0.18))
                .frame(width: 1, height: 28).offset(x: 89, y: 4)
                .accessibilityHidden(true)
            Button(action: onCancel) {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .regular))
                    .foregroundStyle(.primary)
                    .frame(width: 26, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .offset(x: 89, y: 4)
            .help("取消改写（Esc）")
            .accessibilityLabel("取消改写")
            .accessibilityHint("也可以按 Esc 取消")
            .accessibilityIdentifier("recorder-cancel-rewrite")
        }
        .frame(width: RecorderOverlayLayout.compactWidth, height: RecorderOverlayLayout.compactHeight, alignment: .topLeading)
    }
}

private struct RewriteWorkingIndicator: View {
    let reduceMotion: Bool
    @State private var startedAt: ContinuousClock.Instant = .now

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { _ in
            let duration = startedAt.duration(to: .now).components
            RewriteWordTiles(elapsedSeconds: Double(duration.seconds) + Double(duration.attoseconds) / 1e18,
                             reduceMotion: reduceMotion)
        }
        .frame(width: 64, height: 24)
        .accessibilityHidden(true)
    }
}

struct RewriteWordTiles: View {
    let elapsedSeconds: Double
    let reduceMotion: Bool

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(RewriteWordTile.allCases) { tile in
                let position = RewriteFeedbackMotion.offset(for: tile, elapsedSeconds: elapsedSeconds, reduceMotion: reduceMotion)
                Text(tile.text)
                    .font(.system(size: 11, weight: .regular, design: .monospaced))
                    .foregroundStyle(.primary)
                    .frame(width: 12, height: 16)
                    .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 2))
                    .offset(x: position.x, y: position.y)
            }
        }
        .frame(width: 64, height: 24, alignment: .topLeading)
        .transaction { $0.animation = nil }
        .accessibilityHidden(true)
    }
}

struct RewriteCompletionContent: View {
    let frame: RewriteCompletionFrame

    var body: some View {
        HStack(spacing: 7) {
            ZStack {
                RewriteCheckmark().trim(from: 0, to: frame.checkProgress)
                    .stroke(Color.green, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                Circle().inset(by: 1.5).trim(from: 0, to: frame.circleProgress)
                    .stroke(Color.green, style: StrokeStyle(lineWidth: 1.65, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .frame(width: 22, height: 22)
            Text("已完成")
                .font(.system(size: 13, weight: .medium))
                .fixedSize().frame(width: 39, alignment: .leading)
                .opacity(frame.labelOpacity)
        }
        .frame(width: RecorderOverlayLayout.compactWidth, height: RecorderOverlayLayout.compactHeight)
        .transaction { $0.animation = nil }
        .accessibilityHidden(true)
    }
}

private struct RewriteCheckmark: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.width * 0.28, y: rect.height * 0.51))
            path.addLine(to: CGPoint(x: rect.width * 0.44, y: rect.height * 0.67))
            path.addLine(to: CGPoint(x: rect.width * 0.74, y: rect.height * 0.36))
        }
    }
}
