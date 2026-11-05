import AppKit
import SwiftUI
import UniformTypeIdentifiers
import VoiceInputCore

enum ModelConfigurationTransferSheet: String, Identifiable {
    case importConfiguration
    case exportConfiguration
    var id: String { rawValue }
}

struct ModelConfigurationImportSheet: View {
    @EnvironmentObject private var model: ApplicationModel
    @Environment(\.dismiss) private var dismiss
    @State private var json = ""
    @State private var sourceName: String?
    @State private var operationError: String?
    @State private var filePanelPresented = false
    @State private var isSaving = false
    @State private var windowReference = ModelConfigurationPanelWindow()
    @State private var editorReference = ModelConfigurationTextReference()
    private let onImported: () -> Void

    init(onImported: @escaping () -> Void = {}) {
        self.onImported = onImported
    }

    private var validation: ImportValidation { ImportValidation(json: json) }
    private var canSubmit: Bool {
        validation.configuration != nil && model.canImportModelConfiguration && !filePanelPresented && !isSaving
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            transferHeading("导入模型配置", detail: "从文件载入或直接粘贴 JSON，导入模型、API Key 和系统提示词。")
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("JSON 配置").font(AppTypography.primary)
                        Spacer()
                        Button("选择 JSON 文件…", action: chooseFile)
                            .disabled(filePanelPresented || isSaving)
                    }
                    HStack {
                        Text(sourceName ?? "也可以直接粘贴 JSON")
                            .lineLimit(1).truncationMode(.middle)
                        Spacer()
                        Text("可编辑")
                    }
                    .font(AppTypography.secondary).foregroundStyle(.secondary)
                    ModelConfigurationTextArea(
                        text: $json, editable: true, label: "JSON 配置", focusOnOpen: true,
                        reference: editorReference, onSubmit: importConfiguration, onCancel: close
                    )
                    .frame(minHeight: 180, idealHeight: 260, maxHeight: 280)
                    .overlay(alignment: .topLeading) {
                        if json.isEmpty {
                            Text("在此粘贴 JSON，或先选择配置文件")
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundStyle(.tertiary).padding(12)
                                .allowsHitTesting(false).accessibilityHidden(true)
                        }
                    }
                    .overlay(RoundedRectangle(cornerRadius: 7).stroke(Color(nsColor: .separatorColor)))
                    validationMessage
                    if let operationError {
                        Text(operationError)
                            .font(AppTypography.secondary).foregroundStyle(.red)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityLabel("配置操作失败，\(operationError)")
                    }
                    if !model.canImportModelConfiguration {
                        Text(model.recorderState == .processing
                             ? "处理中，结束后可导入。已填写的内容会保留。"
                             : "录音中，结束后可导入。已填写的内容会保留。")
                            .font(AppTypography.secondary).foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("导入后将替换当前两个阶段的配置及未保存更改。")
                        .font(AppTypography.secondary).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider()
            HStack(spacing: 8) {
                Spacer()
                Button("取消", action: close).keyboardShortcut(.cancelAction)
                    .disabled(filePanelPresented || isSaving)
                Button(isSaving ? "导入中…" : "替换并导入", action: importConfiguration)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(!canSubmit)
            }
        }
        .padding(20)
        .frame(width: 720, height: 600)
        .font(AppTypography.primary)
        .background(Color(nsColor: .windowBackgroundColor))
        .background(ModelConfigurationPanelWindowReader(reference: windowReference))
        .interactiveDismissDisabled(filePanelPresented || isSaving)
        .onChange(of: json) { _, _ in operationError = nil }
        .onExitCommand(perform: close)
    }

    private var validationMessage: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: validation.configuration != nil ? "checkmark.circle" : json.isEmpty ? "info.circle" : "exclamationmark.circle")
                .foregroundStyle(validation.configuration != nil ? Color.green : json.isEmpty ? Color.secondary : Color.orange)
            VStack(alignment: .leading, spacing: 4) {
                Text(validation.title).font(AppTypography.primary)
                Text(validation.detail).font(AppTypography.secondary).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func chooseFile() {
        guard let window = windowReference.window else {
            operationError = "暂时无法打开文件选择窗口，请关闭后重试。"
            return
        }
        let panel = NSOpenPanel()
        panel.title = "选择模型配置"
        panel.prompt = "选择"
        panel.allowedContentTypes = [.json]
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        filePanelPresented = true
        panel.beginSheetModal(for: window) { response in
            filePanelPresented = false
            guard response == .OK, let url = panel.url else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                let contents = try String(contentsOf: url, encoding: .utf8)
                json = contents
                sourceName = url.lastPathComponent
                operationError = nil
                editorReference.focus()
            } catch {
                // Never surface decoding errors that may contain configuration contents.
                operationError = "无法读取文件，请选择 UTF-8 格式的 JSON 文件并检查读取权限。"
            }
        }
    }

    private func importConfiguration() {
        guard canSubmit, let configuration = validation.configuration else { return }
        isSaving = true
        if model.importModelConfiguration(configuration) {
            onImported()
            dismiss()
        } else {
            operationError = model.feedbackMessage.isEmpty ? "无法保存配置，请重试。" : model.feedbackMessage
            isSaving = false
        }
    }

    private func close() {
        guard !filePanelPresented, !isSaving else { return }
        dismiss()
    }
}

struct ModelConfigurationExportSheet: View {
    @EnvironmentObject private var model: ApplicationModel
    @Environment(\.dismiss) private var dismiss
    @State private var json: String?
    @State private var loadError: String?
    @State private var operationFeedback: String?
    @State private var operationFailed = false
    @State private var filePanelPresented = false
    @State private var copied = false
    @State private var copyFeedbackTask: Task<Void, Never>?
    @State private var windowReference = ModelConfigurationPanelWindow()
    @State private var editorReference = ModelConfigurationTextReference()
    @FocusState private var copyFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            transferHeading("导出模型配置", detail: "导出已保存的模型、API Key 和系统提示词。")
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("model-config.json").font(AppTypography.primary)
                        Spacer()
                        Text("已保存配置 · 只读").font(AppTypography.secondary).foregroundStyle(.secondary)
                    }
                    if let json {
                        ModelConfigurationTextArea(
                            text: .constant(json), editable: false,
                            label: "完整的已保存配置 JSON", focusOnOpen: false,
                            reference: editorReference, onSubmit: {}, onCancel: close
                        )
                        .frame(minHeight: 180, idealHeight: 280, maxHeight: 300)
                        .overlay(RoundedRectangle(cornerRadius: 7).stroke(Color(nsColor: .separatorColor)))
                    } else {
                        VStack(spacing: 12) {
                            Text(loadError ?? "正在读取已保存配置…")
                                .foregroundStyle(loadError == nil ? Color.secondary : Color.red)
                            if loadError != nil { Button("重新读取", action: loadSnapshot) }
                        }
                        .frame(maxWidth: .infinity, minHeight: 180)
                    }
                    Label("API Key 以明文保存在 JSON 中。", systemImage: "lock.open")
                        .font(AppTypography.secondary).foregroundStyle(.secondary)
                    if model.isModelConfigurationDirty(.asr) || model.isModelConfigurationDirty(.rewrite) {
                        Text("当前有未保存的更改，以下内容仍为已保存的配置。")
                            .font(AppTypography.secondary).foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if let operationFeedback {
                        Text(operationFeedback).font(AppTypography.secondary)
                            .foregroundStyle(operationFailed ? Color.red : Color.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider()
            HStack(spacing: 8) {
                Button("关闭", action: close).keyboardShortcut(.cancelAction)
                    .disabled(filePanelPresented)
                Spacer()
                Button(copied ? "已复制" : "复制 JSON", action: copyJSON)
                    .focused($copyFocused)
                    .disabled(json == nil || filePanelPresented)
                Button("导出文件…", action: exportFile)
                    .buttonStyle(.borderedProminent)
                    .disabled(json == nil || filePanelPresented)
            }
        }
        .padding(20)
        .frame(width: 720, height: 600)
        .font(AppTypography.primary)
        .background(Color(nsColor: .windowBackgroundColor))
        .background(ModelConfigurationPanelWindowReader(reference: windowReference))
        .interactiveDismissDisabled(filePanelPresented)
        .onAppear {
            if json == nil && loadError == nil { loadSnapshot() }
            copyFocused = true
        }
        .onDisappear { copyFeedbackTask?.cancel() }
        .onExitCommand(perform: close)
    }

    private func loadSnapshot() {
        do {
            json = try model.savedModelConfigurationJSON()
            loadError = nil
        } catch {
            loadError = "无法读取已保存的配置，请检查配置文件后重试。"
        }
    }

    private func copyJSON() {
        guard let json else { return }
        copyFeedbackTask?.cancel()
        guard ModelConfigurationClipboard.copyJSON(json) else {
            copied = false
            operationFailed = true
            operationFeedback = "复制失败，请按 ⌘C 手动复制。"
            editorReference.selectAll()
            return
        }
        copied = true
        operationFailed = false
        operationFeedback = nil
        copyFeedbackTask = Task { @MainActor in
            do { try await Task.sleep(for: .milliseconds(1500)) } catch { return }
            copied = false
        }
    }

    private func exportFile() {
        guard let json, let window = windowReference.window else {
            operationFailed = true
            operationFeedback = "暂时无法打开保存窗口，请关闭后重试。"
            return
        }
        let panel = NSSavePanel()
        panel.title = "导出模型配置"
        panel.prompt = "导出"
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "model-config.json"
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        filePanelPresented = true
        operationFeedback = nil
        panel.beginSheetModal(for: window) { response in
            filePanelPresented = false
            guard response == .OK, let url = panel.url else { return }
            do {
                try model.exportModelConfigurationJSON(json, to: url)
                operationFailed = false
                operationFeedback = "配置文件已导出。"
            } catch {
                operationFailed = true
                operationFeedback = "无法保存文件，请换一个位置重试。"
            }
        }
    }

    private func close() {
        guard !filePanelPresented else { return }
        dismiss()
    }
}

private struct ImportValidation {
    let configuration: LocalModelConfiguration?
    let title: String
    let detail: String

    init(json: String) {
        guard !json.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            configuration = nil
            title = "等待配置内容"
            detail = "选择 JSON 文件，或将配置粘贴到上方。"
            return
        }
        do {
            let data = Data(json.utf8)
            let imported = try LocalModelConfigurationStore().decodeImport(data: data)
            let raw = try JSONDecoder().decode(LocalModelConfiguration.self, from: data)
            configuration = imported
            title = "配置有效，可以导入"
            let asr = "语音识别：\(imported.asr.model.rawValue) · \(imported.asr.model.protocolKind.title)\(imported.asr.apiKey.isEmpty ? "（未配置 API Key）" : "")"
            let rewrite = "轻量改写：\(imported.rewrite.model.rawValue)\(imported.rewrite.apiKey.isEmpty ? "（未配置 API Key）" : "")"
            let prompt = raw.rewrite.systemPrompt == nil
                ? "未包含系统提示词，将使用默认提示词。"
                : "系统提示词已包含。"
            detail = "\(asr)；\(rewrite)。\n\(prompt)"
        } catch {
            configuration = nil
            title = "配置无效"
            detail = (error as? LocalModelConfigurationError)?.localizedDescription
                ?? "请检查 JSON 格式、必填字段和模型名称。"
        }
    }
}

private func transferHeading(_ title: String, detail: String) -> some View {
    VStack(alignment: .leading, spacing: 6) {
        Text(title).font(AppTypography.sectionTitle)
        Text(detail).font(AppTypography.secondary).foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

private final class ModelConfigurationTextReference {
    weak var textView: NSTextView?
    func focus() { textView?.window?.makeFirstResponder(textView) }
    func selectAll() { focus(); textView?.selectAll(nil) }
}

/// NSTextView keeps exported JSON selectable while preventing editing.
private struct ModelConfigurationTextArea: NSViewRepresentable {
    @Binding var text: String
    let editable: Bool
    let label: String
    let focusOnOpen: Bool
    let reference: ModelConfigurationTextReference
    let onSubmit: () -> Void
    let onCancel: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = false
        scroll.borderType = .noBorder
        let editor = ConfigurationJSONTextView()
        editor.isRichText = false
        editor.isEditable = editable
        editor.isSelectable = true
        editor.isAutomaticQuoteSubstitutionEnabled = false
        editor.isAutomaticDashSubstitutionEnabled = false
        editor.isAutomaticTextReplacementEnabled = false
        editor.isAutomaticSpellingCorrectionEnabled = false
        editor.isContinuousSpellCheckingEnabled = false
        editor.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        editor.textColor = .labelColor
        editor.backgroundColor = .textBackgroundColor
        editor.textContainerInset = NSSize(width: 8, height: 10)
        editor.minSize = .zero
        editor.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        editor.isVerticallyResizable = true
        editor.isHorizontallyResizable = false
        editor.autoresizingMask = [.width]
        editor.textContainer?.widthTracksTextView = true
        editor.textContainer?.containerSize = NSSize(width: scroll.contentSize.width, height: CGFloat.greatestFiniteMagnitude)
        editor.setAccessibilityLabel(label)
        editor.delegate = context.coordinator
        editor.string = text
        editor.onSubmit = onSubmit
        editor.onCancel = onCancel
        editor.shouldFocusOnAttach = focusOnOpen
        scroll.documentView = editor
        reference.textView = editor
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let editor = scroll.documentView as? ConfigurationJSONTextView else { return }
        editor.onSubmit = onSubmit
        editor.onCancel = onCancel
        if editor.string != text {
            let range = editor.selectedRange()
            editor.string = text
            editor.setSelectedRange(NSRange(location: min(range.location, (text as NSString).length), length: 0))
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: ModelConfigurationTextArea
        init(_ parent: ModelConfigurationTextArea) { self.parent = parent }
        func textDidChange(_ notification: Notification) {
            guard let editor = notification.object as? NSTextView else { return }
            parent.text = editor.string
        }
    }
}

private final class ConfigurationJSONTextView: NSTextView {
    var onSubmit: () -> Void = {}
    var onCancel: () -> Void = {}
    var shouldFocusOnAttach = false

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window != nil, shouldFocusOnAttach else { return }
        shouldFocusOnAttach = false
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.window?.makeFirstResponder(self)
        }
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 36, event.modifierFlags.contains(.command) {
            onSubmit()
        } else if event.keyCode == 53 {
            onCancel()
        } else if event.keyCode == 48 {
            // JSON editing uses Return for newlines and Tab to reach sheet actions.
            if event.modifierFlags.contains(.shift) { window?.selectPreviousKeyView(self) }
            else { window?.selectNextKeyView(self) }
        } else {
            super.keyDown(with: event)
        }
    }
}

private final class ModelConfigurationPanelWindow {
    weak var window: NSWindow?
}

private struct ModelConfigurationPanelWindowReader: NSViewRepresentable {
    let reference: ModelConfigurationPanelWindow
    func makeNSView(context: Context) -> ModelConfigurationPanelWindowProbe {
        let view = ModelConfigurationPanelWindowProbe(reference: reference)
        view.setAccessibilityElement(false)
        view.setAccessibilityHidden(true)
        return view
    }
    func updateNSView(_ nsView: ModelConfigurationPanelWindowProbe, context: Context) {}
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: ModelConfigurationPanelWindowProbe, context: Context) -> CGSize? { .zero }
}

private final class ModelConfigurationPanelWindowProbe: NSView {
    let reference: ModelConfigurationPanelWindow
    init(reference: ModelConfigurationPanelWindow) {
        self.reference = reference
        super.init(frame: .zero)
    }
    required init?(coder: NSCoder) { return nil }
    override var intrinsicContentSize: NSSize { .zero }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        reference.window = window
    }
}
