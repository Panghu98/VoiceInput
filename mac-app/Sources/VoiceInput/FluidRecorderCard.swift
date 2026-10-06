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
            let frame = RecorderFeedbackTiming.frame(
                elapsedSeconds: feedbackElapsedSeconds,
                cancelled: state == .cancelled,
                reduceMotion: reduceMotion
            )
            card(frame: frame)
                .opacity(isTerminal ? frame.opacity : 1)
        }
        .accessibilityElement(children: .ignore)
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

    private func card(frame: RecorderFeedbackFrame) -> some View {
        ZStack(alignment: .top) {
            recordingContent.frame(width: RecorderOverlayLayout.width - 16).padding(.top, 8)
                .opacity(isTerminal ? 0 : recordingOpacity)
                .allowsHitTesting(state == .starting || state == .recording)
            HStack(spacing: 7) {
                if state == .processing {
                    ProcessingActivityIcon(reduceMotion: reduceMotion)
                } else if isTerminal {
                    ConfirmationMark(cancelled: state == .cancelled, frame: frame)
                }
                Text(state == .cancelled ? "已取消" : state == .completed ? "输入完成" : processingTitle)
                    .font(.system(size: 13, weight: .medium)).fixedSize()
            }
            .frame(height: RecorderOverlayLayout.compactHeight)
            .offset(y: expanded ? 6 : 0)
            .opacity(isTerminal ? 1 : feedbackOpacity).allowsHitTesting(false)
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
            // No sleeps or processing minimum: model results replace the icon in this frame.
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

private struct ProcessingActivityIcon: View {
    let reduceMotion: Bool
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { context in
            let seconds = context.date.timeIntervalSinceReferenceDate
            ZStack {
                Circle().fill(Color.blue.opacity(0.13))
                Circle().trim(from: 0.08, to: 0.84)
                    .stroke(Color.blue, style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
                    .frame(width: 13, height: 13)
                    .rotationEffect(.degrees(reduceMotion ? 0 : seconds.truncatingRemainder(dividingBy: 0.9) / 0.9 * 360))
            }
            .frame(width: 22, height: 22)
            .clipShape(Circle())
            .scaleEffect(reduceMotion ? 1 : 1 + 0.04 * sin(seconds / 0.220))
        }
        .frame(width: 22, height: 22).accessibilityHidden(true)
    }
}

private struct ConfirmationMark: View {
    let cancelled: Bool
    let frame: RecorderFeedbackFrame

    var body: some View {
        ZStack {
            if !cancelled {
                Circle().stroke(Color.green, lineWidth: 1.5)
                    .scaleEffect(frame.ringScale).opacity(frame.ringOpacity)
            }
            ZStack {
                Circle().fill(cancelled ? Color.red.opacity(0.13) : Color.green)
                ConfirmationStroke(cancelled: cancelled).trim(from: 0, to: frame.glyphProgress)
                    .stroke(cancelled ? Color.red : .white,
                            style: StrokeStyle(lineWidth: cancelled ? 1.8 : 2.2, lineCap: .round, lineJoin: .round))
                    .frame(width: cancelled ? 9 : 12, height: 9)
                    .opacity(frame.glyphOpacity)
            }
            .scaleEffect(frame.iconScale)
        }
        .frame(width: 22, height: 22)
        .accessibilityHidden(true)
    }
}

private struct ConfirmationStroke: Shape {
    let cancelled: Bool
    func path(in rect: CGRect) -> Path {
        Path { path in
            if cancelled {
                path.move(to: CGPoint(x: rect.minX, y: rect.minY))
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
                path.move(to: CGPoint(x: rect.maxX, y: rect.minY))
                path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            } else {
                path.move(to: CGPoint(x: rect.minX, y: rect.midY))
                path.addLine(to: CGPoint(x: rect.width * 0.36, y: rect.maxY))
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            }
        }
    }
}
