import SwiftUI

struct HistoryView: View {
    @EnvironmentObject private var model: ApplicationModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text("历史").font(AppTypography.pageTitle)
                historyStoragePreference
                if let result = model.lastInput {
                    resultContent(result)
                } else {
                    emptyContent
                }
            }
            .padding(28)
            .padding(.bottom, 36)
            .frame(maxWidth: 900, alignment: .topLeading)
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .alert("撤销本次输入？", isPresented: $model.isUndoConfirmationPresented) {
            Button("取消", role: .cancel) {}
            Button("撤销输入", role: .destructive) { model.confirmUndoHistory() }
        } message: {
            Text("最近一次结果会从当前窗口移除。不会修改系统中已经存在的文本。")
        }
    }

    private var historyStoragePreference: some View {
        HStack(alignment: .firstTextBaseline, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                Text("完整本地历史").font(AppTypography.primary)
                Text("默认关闭；最近结果仅本次会话可见")
                    .font(AppTypography.secondary)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            Toggle("完整本地历史", isOn: Binding(
                get: { model.productPreferences.historyEnabled },
                set: { model.setHistoryEnabled($0) }
            ))
            .labelsHidden()
            .accessibilityLabel("完整本地历史")
        }
        .padding(16)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(nsColor: .separatorColor)))
    }

    private func resultContent(_ result: LastInputResult) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(alignment: .firstTextBaseline) {
                Text(result.timestamp, format: .dateTime.year().month().day().hour().minute())
                Spacer()
                Text(model.isHistoryEntryPersisted(result.id) ? "已保存到本机" : "仅本次会话 · 5 分钟内可查看")
            }
            .font(AppTypography.secondary)
            .foregroundStyle(.secondary)

            if model.historyEntries.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(model.historyEntries) { entry in
                            Button {
                                model.selectHistoryEntry(entry.id)
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(entry.timestamp, format: .dateTime.month().day().hour().minute())
                                        .font(AppTypography.secondary)
                                    Text(entry.rewrittenText)
                                        .font(AppTypography.primary)
                                        .lineLimit(1)
                                        .frame(width: 180, alignment: .leading)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 9)
                                .background(
                                    entry.id == result.id ? Color.accentColor.opacity(0.12) : Color(nsColor: .controlBackgroundColor),
                                    in: RoundedRectangle(cornerRadius: 10)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10)
                                        .stroke(entry.id == result.id ? Color.accentColor.opacity(0.45) : Color(nsColor: .separatorColor))
                                )
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("选择 \(entry.timestamp.formatted(date: .abbreviated, time: .shortened)) 的输入")
                        }
                    }
                }
                .accessibilityLabel("历史记录")
            }

            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    Text(model.historyUsingRaw ? "原声转写" : "轻量改写")
                        .font(AppTypography.sectionTitle)
                    Spacer()
                    Button(model.historyUsingRaw ? "恢复改写" : "恢复原声") {
                        model.toggleHistoryVersion()
                    }
                    Button("复制") { model.copyHistoryResult() }
                }
                Text(model.historyUsingRaw ? result.rawText : result.rewrittenText)
                    .font(AppTypography.primary)
                    .lineSpacing(6)
                    .textSelection(.enabled)
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(nsColor: .separatorColor)))
            }

            DisclosureGroup(isExpanded: $model.isOriginalExpanded) {
                VStack(alignment: .leading, spacing: 12) {
                    highlightedRawText(result)
                        .font(AppTypography.primary)
                        .lineSpacing(6)
                        .textSelection(.enabled)
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(nsColor: .separatorColor)))
                    Text("浅黄色标出改写时移除的口头词。")
                        .font(AppTypography.secondary).foregroundStyle(.secondary)
                }
                .padding(.top, 12)
            } label: {
                Text("对照原声转写").font(AppTypography.primary)
            }

            HStack {
                Spacer()
                Button("撤销本次输入", role: .destructive) {
                    model.isUndoConfirmationPresented = true
                }
            }
        }
    }

    private var emptyContent: some View {
        ContentUnavailableView {
            Label("还没有输入记录", systemImage: "clock.arrow.circlepath")
        } description: {
            Text("完成语音输入后，可在这里查看结果和原声转写。")
        } actions: {
            Button("恢复演示内容") { model.restoreDemoHistory() }
        }
        .frame(maxWidth: .infinity, minHeight: 360)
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
