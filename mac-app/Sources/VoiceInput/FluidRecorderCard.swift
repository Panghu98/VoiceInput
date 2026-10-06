import AppKit
import SwiftUI

enum RecorderOverlayLayout {
    static let width: CGFloat = 288
    static let height: CGFloat = 80
    static let cornerRadius: CGFloat = 18
    static let compactWidth: CGFloat = 136
    static let compactHeight: CGFloat = 44
    static let compactCornerRadius: CGFloat = 22
}

/// Presentation-only transitions never delay the actual input delivery.
struct FluidRecorderCard: View {
    let state: RecorderUIState
    let transcript: String
    let levels: [Double]
    let time: String
    let reduceMotion: Bool
    var onCompletionPresented: () -> Void = {}
    @State private var shownState: RecorderUIState = .recording
    @State private var expanded = true
    @State private var recordingOpacity = 1.0
    @State private var feedbackOpacity = 0.0
    @State private var savedTranscript = ""
    @State private var savedTime = "00:00"
    @State private var contractionStartedAt: Date?

    private var visibleTranscript: String {
        state == .starting ? "" : state == .recording ? transcript : savedTranscript
    }
    private var recordingText: String {
        state == .starting ? "麦克风就绪后开始说话" : visibleTranscript.isEmpty ? "请开始说话" : visibleTranscript
    }

    var body: some View {
        ZStack(alignment: .top) {
            recordingContent.frame(width: RecorderOverlayLayout.width - 16).padding(.top, 8).opacity(recordingOpacity)
                .allowsHitTesting(state == .starting || state == .recording)
            HStack(spacing: 9) {
                if shownState == .processing {
                    BreathingDots(reduceMotion: reduceMotion)
                } else if shownState == .completed || shownState == .cancelled {
                    ConfirmationMark(cancelled: shownState == .cancelled, reduceMotion: reduceMotion)
                        .id(shownState == .cancelled)
                }
                Text(shownState == .cancelled ? "已取消" : shownState == .completed ? "输入完成" : "正在处理")
                    .font(.system(size: 13, weight: .medium)).fixedSize()
            }
            .frame(height: RecorderOverlayLayout.compactHeight)
            .opacity(feedbackOpacity).allowsHitTesting(false)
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
        // Header center stays at y=24. Only the transcript region collapses upward.
        .offset(y: expanded ? 0 : 2)
        .frame(width: RecorderOverlayLayout.width, height: RecorderOverlayLayout.height, alignment: .top)
        .accessibilityElement(children: .ignore)
        .onAppear { captureRecording() }
        .onChange(of: transcript) { _, _ in captureRecording() }
        .onChange(of: time) { _, _ in captureRecording() }
        .task(id: state) { await transition(to: state) }
        .onChange(of: reduceMotion) { _, enabled in if enabled { settle(state) } }
        .onChange(of: shownState) { _, value in
            if value == .completed { onCompletionPresented() }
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
                LiveWaveform(samples: state == .recording ? levels : [])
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

    private func settle(_ target: RecorderUIState) {
        if target == .starting || target == .recording { contractionStartedAt = nil }
        shownState = target; expanded = target == .starting || target == .recording
        recordingOpacity = expanded ? 1 : 0; feedbackOpacity = expanded ? 0 : 1
    }

    @MainActor private func transition(to target: RecorderUIState) async {
        if reduceMotion || target == .starting || target == .recording { settle(target); captureRecording(); return }
        do {
            if shownState == .starting || shownState == .recording {
                if contractionStartedAt == nil {
                    contractionStartedAt = Date()
                    withAnimation(.easeInOut(duration: 0.12)) { recordingOpacity = 0 }
                }
                let elapsed = Date().timeIntervalSince(contractionStartedAt ?? Date())
                if expanded {
                    try await Task.sleep(for: .seconds(max(0, 0.06 - elapsed)))
                    withAnimation(.easeInOut(duration: 0.38)) { expanded = false }
                }
                let remaining = 0.24 - Date().timeIntervalSince(contractionStartedAt ?? Date())
                if remaining > 0 { try await Task.sleep(for: .seconds(remaining)) }
            } else {
                withAnimation(.easeInOut(duration: 0.16)) { feedbackOpacity = 0 }
                try await Task.sleep(for: .milliseconds(100))
            }
            try Task.checkCancellation()
            shownState = target
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.16)) { feedbackOpacity = 1 }
        } catch {
            // A newer model state cancels this task; never finish a stale transition.
        }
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

private struct BreathingDots: View {
    let reduceMotion: Bool
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { context in
            HStack(spacing: 5) {
                ForEach(0..<3) { index in
                    let wave = (1 + cos(2 * Double.pi * (context.date.timeIntervalSinceReferenceDate / 1.2 - Double(index) * 0.16 / 1.2))) / 2
                    Circle().fill(Color.primary.opacity(0.62)).frame(width: 6, height: 6)
                        .scaleEffect(reduceMotion ? 1 : 0.65 + 0.35 * wave)
                        .opacity(reduceMotion ? 1 : 0.5 + 0.5 * wave)
                }
            }
        }
        .frame(width: 28, height: 28).accessibilityHidden(true)
    }
}

private struct ConfirmationMark: View {
    let cancelled: Bool
    let reduceMotion: Bool
    @State private var progress = 0.0
    @State private var visible = false
    var body: some View {
        ZStack {
            Circle().fill(cancelled ? Color.primary.opacity(0.10) : Color.green)
            ConfirmationStroke(cancelled: cancelled).trim(from: 0, to: progress)
                .stroke(cancelled ? Color(nsColor: .secondaryLabelColor) : .white,
                        style: StrokeStyle(lineWidth: cancelled ? 2.2 : 3, lineCap: .round, lineJoin: .round))
                .frame(width: cancelled ? 12 : 16, height: 12)
        }
        .frame(width: cancelled ? 24 : 26, height: cancelled ? 24 : 26)
        .scaleEffect(visible || reduceMotion ? 1 : 0.96)
        .frame(width: 28, height: 28)
        .task {
            if reduceMotion || cancelled { visible = true; progress = 1; return }
            withAnimation(.easeOut(duration: 0.22)) { visible = true; progress = 1 }
        }
        .onChange(of: reduceMotion) { _, enabled in if enabled { visible = true; progress = 1 } }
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
