import AppKit
import SwiftUI
import VoiceInputCore

enum RecorderOverlayLayout {
    static let width: CGFloat = 288
    static let height: CGFloat = 80
    static let cornerRadius: CGFloat = 18
    static let compactWidth: CGFloat = 120
    static let compactHeight: CGFloat = 36
    static let compactCornerRadius: CGFloat = 18
    static let detailedHeight: CGFloat = 44
    static let detailedCornerRadius: CGFloat = 22
}

/// Presentation-only transitions never delay the actual input delivery.
struct FluidRecorderCard: View {
    private struct TransitionInput: Equatable {
        let state: RecorderUIState
        let reduceMotion: Bool
    }

    let state: RecorderUIState
    let transcript: String
    let levels: [Double]
    let time: String
    let reduceMotion: Bool
    var currentLevel: Double = 0.03
    var processingTitle: String = "正在处理"
    var usesRewriteAnimation = false
    var onCancelRewrite: () -> Void = {}
    var feedbackStartedAt: ContinuousClock.Instant?
    var onFeedbackPresented: (RecorderUIState) -> Void = { _ in }
    @State private var expanded = true
    @State private var recordingOpacity = 1.0
    @State private var feedbackOpacity = 0.0
    @State private var savedTranscript = ""
    @State private var savedTime = "00:00"

    private var visibleTranscript: String {
        state == .starting || state == .cancelled ? "" : state == .recording ? transcript : savedTranscript
    }
    private var recordingText: String {
        state == .starting ? "麦克风就绪后开始说话" : visibleTranscript.isEmpty ? "请开始说话" : visibleTranscript
    }

    private var isTerminal: Bool { state == .completed || state == .cancelled }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60, paused: !isTerminal || reduceMotion || feedbackStartedAt == nil)) { _ in
            let elapsed = feedbackElapsedSeconds
            let frame = RecorderFeedbackTiming.frame(
                elapsedSeconds: elapsed,
                cancelled: state == .cancelled,
                reduceMotion: reduceMotion
            )
            let rewriteFrame = RewriteFeedbackMotion.completion(elapsedSeconds: elapsed, reduceMotion: reduceMotion)
            card(frame: frame, rewriteFrame: rewriteFrame)
                .opacity(state == .completed && usesRewriteAnimation ? rewriteFrame.opacity : isTerminal ? frame.opacity : 1)
        }
        .accessibilityElement(children: .contain)
        .onAppear { captureRecording() }
        .onChange(of: transcript) { _, _ in captureRecording() }
        .onChange(of: time) { _, _ in captureRecording() }
        .onChange(of: TransitionInput(state: state, reduceMotion: reduceMotion), initial: true) { _, input in
            transition(to: input.state)
        }
    }

    private var feedbackElapsedSeconds: Double {
        guard let feedbackStartedAt else { return 0.300 } // Static QA fixtures have no live deadline.
        let duration = feedbackStartedAt.duration(to: .now).components
        return Double(duration.seconds) + Double(duration.attoseconds) / 1e18
    }

    private func card(frame: RecorderFeedbackFrame, rewriteFrame: RewriteCompletionFrame) -> some View {
        ZStack(alignment: .top) {
            recordingContent.frame(width: RecorderOverlayLayout.width - 16).padding(.top, 8)
                .opacity(isTerminal ? 0 : recordingOpacity)
                .allowsHitTesting(state == .starting || state == .recording)
                .accessibilityHidden(true)
            compactContent(frame: frame, rewriteFrame: rewriteFrame)
            .frame(height: RecorderOverlayLayout.compactHeight)
            .offset(y: expanded ? 6 : 0)
            .opacity(isTerminal ? 1 : feedbackOpacity)
            .allowsHitTesting(state == .processing && usesRewriteAnimation)
        }
        .frame(
            width: expanded ? RecorderOverlayLayout.width : RecorderOverlayLayout.compactWidth,
            height: expanded ? RecorderOverlayLayout.height : RecorderOverlayLayout.compactHeight,
            alignment: .top
        )
        .clipShape(RoundedRectangle(
            cornerRadius: expanded ? RecorderOverlayLayout.cornerRadius : RecorderOverlayLayout.compactCornerRadius,
            style: .continuous
        ))
        .background {
            RecorderCardShell(cornerRadius: expanded ? RecorderOverlayLayout.cornerRadius : RecorderOverlayLayout.compactCornerRadius)
        }
        // Keep the icon center fixed while the transcript region contracts upward.
        .offset(y: expanded ? 0 : 6)
        .frame(width: RecorderOverlayLayout.width, height: RecorderOverlayLayout.height, alignment: .top)
    }

    @ViewBuilder
    private func compactContent(frame: RecorderFeedbackFrame, rewriteFrame: RewriteCompletionFrame) -> some View {
        if state == .processing && usesRewriteAnimation {
            RewriteLoadingContent(reduceMotion: reduceMotion, onCancel: onCancelRewrite)
        } else if state == .completed && usesRewriteAnimation {
            RewriteCompletionContent(frame: rewriteFrame)
        } else {
            HStack(spacing: 7) {
                if state == .processing || state == .completed {
                    ProcessingCompletionIcon(completed: state == .completed, reduceMotion: reduceMotion,
                                             frame: frame, feedbackStartedAt: feedbackStartedAt)
                } else if state == .cancelled {
                    CancellationMark(frame: frame)
                }
                Text(state == .cancelled ? "已取消" : state == .completed ? "输入完成" : processingTitle)
                    .font(.system(size: 13, weight: .medium)).fixedSize()
            }
            .accessibilityHidden(true)
        }
    }

    private var recordingContent: some View {
        VStack(spacing: 4) {
            HStack(spacing: 9) {
                Image(systemName: state == .starting ? "mic.fill" : "waveform")
                    .font(.system(size: 14, weight: .medium)).frame(width: 20)
                    .accessibilityHidden(true)
                Text(state == .starting ? "正在准备" : "正在听").font(.system(size: 13, weight: .medium))
                Spacer(minLength: 4)
                LiveWaveform(samples: state == .recording ? levels : [],
                             currentLevel: state == .recording ? currentLevel : 0.03)
                Text(state == .starting ? "取消" : state == .recording ? time : savedTime)
                    .font(.system(size: 11).monospacedDigit()).foregroundStyle(.secondary)
                    .frame(width: 34, alignment: .trailing)
            }
            .padding(.horizontal, 5).frame(height: 32)
            RecorderLiveTranscript(text: recordingText)
                .id(state == .starting || state == .recording)
                .font(.system(size: 12))
                .foregroundStyle(visibleTranscript.isEmpty ? .secondary : .primary)
                .frame(height: 16)
                .padding(.horizontal, 9).padding(.vertical, 6)
                .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 11))
        }
    }

    private func captureRecording() {
        if state == .starting {
            savedTranscript = ""; savedTime = "00:00"
            return
        }
        guard state == .recording else { return }
        savedTranscript = transcript; savedTime = time
    }

    private func transition(to target: RecorderUIState) {
        let recording = target == .starting || target == .recording
        if reduceMotion || recording {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                expanded = recording
                recordingOpacity = recording ? 1 : 0
                feedbackOpacity = recording ? 0 : 1
            }
            captureRecording()
        } else {
            // No sleeps or processing minimum: the icon responds to the model in this frame.
            // A terminal event can arrive during this contraction without restarting it.
            if expanded {
                withAnimation(.easeOut(duration: RecorderFeedbackTiming.contractionSeconds)) { expanded = false }
            }
            withAnimation(.linear(duration: RecorderFeedbackTiming.recordingFadeSeconds)) { recordingOpacity = 0 }
            withAnimation(.linear(duration: 0.090)) { feedbackOpacity = 1 }
        }
        if target == .cancelled { savedTranscript = "" }
        if target == .completed || target == .cancelled { onFeedbackPresented(target) }
    }

}

struct RecorderCardShell: View {
    let cornerRadius: CGFloat
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if reduceTransparency {
            shape.fill(Color(nsColor: .windowBackgroundColor))
                .overlay(shape.stroke(Color.primary.opacity(0.08)))
        } else if #available(macOS 26.0, *) {
            Color.clear.glassEffect(.regular, in: shape)
        } else {
            shape.fill(.regularMaterial)
                .overlay(shape.stroke(Color.primary.opacity(0.08)))
                .shadow(color: .black.opacity(0.10), radius: 10, y: 4)
        }
    }
}

private struct ProcessingCompletionIcon: View {
    let completed: Bool
    let reduceMotion: Bool
    let frame: RecorderFeedbackFrame
    let feedbackStartedAt: ContinuousClock.Instant?
    @State private var activityStartedAt: ContinuousClock.Instant = .now

    var body: some View {
        // Terminal frames come from the parent's existing deadline-driven timeline.
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion || completed)) { _ in
            let progress = completed ? frame.glyphProgress : 0
            let seconds = RecorderWorkingGlyph.activityElapsedSeconds(
                origin: activityStartedAt,
                sampledAt: .now,
                completionStartedAt: completed ? feedbackStartedAt ?? activityStartedAt : nil
            )
            let segments = RecorderWorkingGlyph.segments(
                activityElapsedSeconds: seconds,
                completionProgress: progress,
                reduceMotion: reduceMotion
            )
            let glyph = Path { path in
                for segment in segments {
                    path.move(to: CGPoint(x: segment.startX, y: segment.startY))
                    path.addLine(to: CGPoint(x: segment.endX, y: segment.endY))
                }
            }
            let stroke = StrokeStyle(lineWidth: 2 + 0.2 * progress, lineCap: .round, lineJoin: .round)
            ZStack {
                Circle().fill(Color.blue.opacity(0.13))
                Circle().fill(Color.green).opacity(progress)
                glyph.stroke(Color.blue, style: stroke)
                glyph.stroke(Color.white, style: stroke).opacity(progress)
            }
            .frame(width: 22, height: 22)
            .clipShape(Circle())
            .transaction { $0.animation = nil }
        }
        .frame(width: 22, height: 22).accessibilityHidden(true)
    }
}

private struct CancellationMark: View {
    let frame: RecorderFeedbackFrame

    var body: some View {
        ZStack {
            Circle().fill(Color.red.opacity(0.13))
            CancellationStroke().trim(from: 0, to: frame.glyphProgress)
                .stroke(Color.red, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                .frame(width: 9, height: 9)
                .opacity(frame.glyphOpacity)
        }
        .scaleEffect(frame.iconScale)
        .frame(width: 22, height: 22)
        .accessibilityHidden(true)
    }
}

private struct CancellationStroke: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.move(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        }
    }
}
