import AppKit
import SwiftUI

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
    var processingTitle: String = "正在处理"
    var onFeedbackPresented: (RecorderUIState) -> Void = { _ in }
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
            HStack(spacing: 7) {
                if shownState == .processing {
                    ProcessingActivityIcon(reduceMotion: reduceMotion)
                } else if shownState == .completed || shownState == .cancelled {
                    ConfirmationMark(cancelled: shownState == .cancelled, reduceMotion: reduceMotion)
                        .id(shownState == .cancelled)
                }
                Text(shownState == .cancelled ? "已取消" : shownState == .completed ? "输入完成" : processingTitle)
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
        .offset(y: expanded ? 0 : 6)
        .frame(width: RecorderOverlayLayout.width, height: RecorderOverlayLayout.height, alignment: .top)
        .accessibilityElement(children: .ignore)
        .onAppear { captureRecording() }
        .onChange(of: transcript) { _, _ in captureRecording() }
        .onChange(of: time) { _, _ in captureRecording() }
        .task(id: TransitionInput(state: state, reduceMotion: reduceMotion)) {
            await transition(to: state)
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
        if target == .completed || target == .cancelled { onFeedbackPresented(target) }
    }

    @MainActor private func transition(to target: RecorderUIState) async {
        if reduceMotion || target == .starting || target == .recording { settle(target); captureRecording(); return }
        do {
            if shownState == .starting || shownState == .recording {
                if contractionStartedAt == nil {
                    contractionStartedAt = Date()
                    withAnimation(.easeInOut(duration: 0.10)) { recordingOpacity = 0 }
                }
                let elapsed = Date().timeIntervalSince(contractionStartedAt ?? Date())
                if expanded {
                    try await Task.sleep(for: .seconds(max(0, 0.06 - elapsed)))
                    withAnimation(.easeInOut(duration: 0.28)) { expanded = false }
                }
                let remaining = 0.16 - Date().timeIntervalSince(contractionStartedAt ?? Date())
                if remaining > 0 { try await Task.sleep(for: .seconds(remaining)) }
            } else {
                withAnimation(.easeInOut(duration: 0.16)) { feedbackOpacity = 0 }
                try await Task.sleep(for: .milliseconds(100))
            }
            try Task.checkCancellation()
            shownState = target
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.14)) { feedbackOpacity = 1 }
            if target == .completed || target == .cancelled { onFeedbackPresented(target) }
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

private struct ProcessingActivityIcon: View {
    let reduceMotion: Bool
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { context in
            let seconds = context.date.timeIntervalSinceReferenceDate
            let phase = seconds.truncatingRemainder(dividingBy: 1.8) / 1.8
            ZStack {
                Circle().fill(Color.blue.opacity(0.13))
                if !reduceMotion {
                    LinearGradient(colors: [.clear, .blue.opacity(0.22), .clear], startPoint: .leading, endPoint: .trailing)
                        .frame(width: 14, height: 22)
                        .offset(x: (phase - 0.5) * 44)
                }
                Circle().trim(from: 0.08, to: 0.84)
                    .stroke(Color.blue, style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
                    .frame(width: 13, height: 13)
                    .rotationEffect(.degrees(reduceMotion ? 0 : seconds.truncatingRemainder(dividingBy: 0.9) / 0.9 * 360))
            }
            .frame(width: 22, height: 22)
            .clipShape(Circle())
            .scaleEffect(reduceMotion ? 1 : 1 + 0.06 * sin(2 * .pi * seconds / 1.5))
        }
        .frame(width: 22, height: 22).accessibilityHidden(true)
    }
}

private struct ConfirmationMark: View {
    let cancelled: Bool
    let reduceMotion: Bool
    @State private var progress = 0.0
    @State private var iconScale = 1.0
    @State private var ringScale = 0.9
    @State private var ringOpacity = 0.0
    var body: some View {
        ZStack {
            if !cancelled && !reduceMotion {
                Circle().stroke(Color.green, lineWidth: 1.5)
                    .scaleEffect(ringScale).opacity(ringOpacity)
            }
            ZStack {
                Circle().fill(cancelled ? Color.red.opacity(0.13) : Color.green)
                ConfirmationStroke(cancelled: cancelled).trim(from: 0, to: reduceMotion ? 1 : progress)
                    .stroke(cancelled ? Color.red : .white,
                            style: StrokeStyle(lineWidth: cancelled ? 1.8 : 2.2, lineCap: .round, lineJoin: .round))
                    .frame(width: cancelled ? 9 : 12, height: 9)
            }
            .scaleEffect(reduceMotion ? 1 : iconScale)
        }
        .frame(width: 22, height: 22)
        .task(id: reduceMotion) {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                progress = reduceMotion ? 1 : 0
                iconScale = reduceMotion ? 1 : cancelled ? 1.15 : 0.55
                ringScale = 0.9
                ringOpacity = 0
            }
            guard !reduceMotion else { return }
            do {
                // Yield so the initial pose is rendered before the one-shot animation.
                await Task.yield()
                try Task.checkCancellation()
                withAnimation(.easeOut(duration: cancelled ? 0.12 : 0.26).delay(cancelled ? 0.04 : 0.09)) { progress = 1 }
                if cancelled {
                    withAnimation(.easeOut(duration: 0.10)) { iconScale = 0.78 }
                    try await Task.sleep(for: .milliseconds(100))
                    withAnimation(.easeOut(duration: 0.14)) { iconScale = 1 }
                } else {
                    ringOpacity = 0.5
                    withAnimation(.easeOut(duration: 0.52).delay(0.08)) { ringScale = 1.5; ringOpacity = 0 }
                    withAnimation(.easeOut(duration: 0.22)) { iconScale = 1.18 }
                    try await Task.sleep(for: .milliseconds(220))
                    withAnimation(.easeInOut(duration: 0.11)) { iconScale = 0.96 }
                    try await Task.sleep(for: .milliseconds(110))
                    withAnimation(.easeOut(duration: 0.11)) { iconScale = 1 }
                }
            } catch {
                // A new state or reduced-motion setting supersedes this animation.
            }
        }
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
