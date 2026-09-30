import SwiftUI

struct HistoryView: View {
    @EnvironmentObject private var model: ApplicationModel

    var body: some View {
        ScrollView {
            if let result = model.lastInput {
                resultContent(result)
            } else {
                emptyContent
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .alert("撤销本次输入？", isPresented: $model.isUndoConfirmationPresented) {
            Button("取消", role: .cancel) {}
            Button("撤销输入", role: .destructive) { model.confirmUndoHistory() }
        } message: {
            Text("最近一次结果会从当前窗口移除。不会修改系统中已经存在的文本。")
        }
    }

    private func resultContent(_ result: LastInputResult) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 7) {
                    Text("最近一次输入").font(AppTypography.pageTitle)
                    Text(result.timestamp, format: .dateTime.year().month().day().hour().minute())
                        .font(AppTypography.primary).foregroundStyle(.secondary)
                }
                Spacer()
                Label(
                    model.isHistoryEntryPersisted(result.id) ? "已保存到本机" : "仅本次会话 · 5 分钟内可查看",
                    systemImage: model.isHistoryEntryPersisted(result.id) ? "externaldrive.fill.badge.checkmark" : "clock.fill"
                )
                    .font(AppTypography.primary).foregroundStyle(.secondary)
            }

            if model.historyEntries.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(model.historyEntries) { entry in
                            Button {
                                model.selectHistoryEntry(entry.id)
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(entry.timestamp, format: .dateTime.month().day().hour().minute())
                                        .font(AppTypography.primary)
                                    Text(entry.rewrittenText)
                                        .font(AppTypography.primary)
                                        .lineLimit(1)
                                        .frame(width: 180, alignment: .leading)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 9)
                                .background(
                                    entry.id == result.id ? Color.blue.opacity(0.12) : Color(nsColor: .controlBackgroundColor),
                                    in: RoundedRectangle(cornerRadius: 10)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10)
                                        .stroke(entry.id == result.id ? Color.blue.opacity(0.45) : Color.primary.opacity(0.08))
                                )
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("选择 \(entry.timestamp.formatted(date: .abbreviated, time: .shortened)) 的输入")
                        }
                    }
                }
                .accessibilityLabel("历史记录")
            }

            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .top) {
                    HStack(spacing: 10) {
                        Image(systemName: model.historyUsingRaw ? "waveform" : "sparkles")
                            .foregroundStyle(.blue)
                            .frame(width: 32, height: 32)
                            .background(Color.blue.opacity(0.1), in: RoundedRectangle(cornerRadius: 9))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(model.historyUsingRaw ? "原声版本" : "轻量改写").font(AppTypography.sectionTitle)
                            Text(model.historyUsingRaw ? "已恢复原声转写" : "保留原意，清理口头表达")
                                .font(AppTypography.primary).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    Button(model.historyUsingRaw ? "恢复改写" : "恢复原声", systemImage: "arrow.counterclockwise") {
                        model.toggleHistoryVersion()
                    }
                    Button("复制", systemImage: "doc.on.doc") { model.copyHistoryResult() }
                }
                Text(model.historyUsingRaw ? result.rawText : result.rewrittenText)
                    .font(AppTypography.primary)
                    .lineSpacing(7)
                    .textSelection(.enabled)
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(nsColor: .windowBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.primary.opacity(0.1)))
                Label(
                    model.historyUsingRaw ? "这是识别模型返回的原始文字版本。" : "数字、专有名词、否定关系和不确定语气保持不变。",
                    systemImage: "checkmark.shield.fill"
                )
                .font(AppTypography.primary).foregroundStyle(.secondary)
            }
            .padding(22)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.blue.opacity(0.16)))

            DisclosureGroup(isExpanded: $model.isOriginalExpanded) {
                VStack(alignment: .leading, spacing: 12) {
                    highlightedRawText(result)
                        .font(AppTypography.primary)
                        .lineSpacing(7)
                        .textSelection(.enabled)
                        .padding(15)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(nsColor: .windowBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
                    Label("浅黄色词语在轻量改写中被清理", systemImage: "square.fill")
                        .font(AppTypography.primary).foregroundStyle(.secondary)
                }
                .padding(.top, 12)
            } label: {
                HStack {
                    Label("原声转写", systemImage: "waveform")
                    Spacer()
                    Text("已标出被清理的口头词").font(AppTypography.primary).foregroundStyle(.secondary)
                }
                .font(AppTypography.primary)
            }
            .padding(18)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 13))
            .overlay(RoundedRectangle(cornerRadius: 13).stroke(Color.primary.opacity(0.08)))

            HStack {
                Spacer()
                Button("撤销本次输入", systemImage: "trash", role: .destructive) {
                    model.isUndoConfirmationPresented = true
                }
            }
        }
        .padding(42)
        .padding(.bottom, 110)
        .frame(maxWidth: 920, alignment: .topLeading)
    }

    private var emptyContent: some View {
        ContentUnavailableView {
            Label("还没有最近输入", systemImage: "clock.arrow.circlepath")
        } description: {
            Text("完成一次语音输入后，本次最终结果和原声转写会立即出现在这里。")
        } actions: {
            Button("恢复演示内容", systemImage: "arrow.counterclockwise") { model.restoreDemoHistory() }
        }
        .frame(maxWidth: .infinity, minHeight: 600)
        .padding(.bottom, 100)
    }

    private func highlightedRawText(_ result: LastInputResult) -> Text {
        var attributed = AttributedString(result.rawText)
        for token in result.removedTokens {
            var searchStart = attributed.startIndex
            while searchStart < attributed.endIndex,
                  let range = attributed[searchStart...].range(of: token) {
                attributed[range].backgroundColor = .yellow.opacity(0.28)
                searchStart = range.upperBound
            }
        }
        return Text(attributed)
    }
}
