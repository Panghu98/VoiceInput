import SwiftUI
import VoiceInputCore

struct ModesView: View {
    @EnvironmentObject private var model: ApplicationModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                PageHeading(title: "模式")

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
            }
            .padding(28)
            .padding(.bottom, 36)
            .frame(maxWidth: 900, alignment: .topLeading)
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

struct PageHeading: View {
    let title: String
    var description: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(AppTypography.pageTitle)
            if let description, !description.isEmpty {
                Text(description).font(AppTypography.secondary).foregroundStyle(.secondary)
            }
        }
    }
}
