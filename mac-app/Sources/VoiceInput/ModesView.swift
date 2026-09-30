import SwiftUI
import VoiceInputCore

struct ModesView: View {
    @EnvironmentObject private var model: ApplicationModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                PageHeading(title: "模式", description: "决定声音转换成文字时，系统可以整理到什么程度。")

                VStack(spacing: 12) {
                    ForEach(WritingMode.allCases) { mode in
                        Button { model.selectWritingMode(mode) } label: {
                            HStack(alignment: .top, spacing: 14) {
                                Image(systemName: model.productPreferences.writingMode == mode ? "checkmark.circle.fill" : "circle")
                                    .font(.title3)
                                    .foregroundStyle(model.productPreferences.writingMode == mode ? Color.blue : Color.secondary)
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(mode.displayName).font(AppTypography.sectionTitle)
                                    Text(mode.detail).font(AppTypography.primary).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                                }
                                Spacer()
                                if mode == .rewrite {
                                    Text("默认")
                                        .font(AppTypography.primary)
                                        .foregroundStyle(.blue)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
                                        .background(Color.blue.opacity(0.1), in: RoundedRectangle(cornerRadius: 6))
                                }
                            }
                            .padding(20)
                            .frame(maxWidth: .infinity, minHeight: 92, alignment: .leading)
                            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 13))
                            .overlay(
                                RoundedRectangle(cornerRadius: 13)
                                    .stroke(model.productPreferences.writingMode == mode ? Color.blue.opacity(0.45) : Color.primary.opacity(0.08), lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(mode.displayName)\(model.productPreferences.writingMode == mode ? "，已选择" : "")")
                    }
                }

                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "checkmark.shield.fill").foregroundStyle(.blue)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("语义保护始终生效").font(AppTypography.primary)
                        Text("任何模式都不会补充没有说过的事实，也不会把“可能”改成确定表达。")
                            .font(AppTypography.primary).foregroundStyle(.secondary)
                    }
                }
                .padding(16)
                .background(Color.blue.opacity(0.06), in: RoundedRectangle(cornerRadius: 11))
            }
            .padding(42)
            .padding(.bottom, 110)
            .frame(maxWidth: 920, alignment: .topLeading)
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

struct PageHeading: View {
    let title: String
    let description: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(AppTypography.pageTitle)
            Text(description).font(AppTypography.primary).foregroundStyle(.secondary)
        }
    }
}
