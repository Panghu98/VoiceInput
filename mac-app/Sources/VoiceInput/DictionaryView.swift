import SwiftUI

struct DictionaryView: View {
    @EnvironmentObject private var model: ApplicationModel
    @State private var isAddingWord = false
    @State private var newWord = ""
    @State private var addError = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                PageHeading(title: "个人词典", description: "让产品名、英文缩写和人名稳定输出成你期望的写法。")

                HStack {
                    Text("\(model.productPreferences.dictionaryWords.count) 个词条")
                        .font(AppTypography.primary).foregroundStyle(.secondary)
                    Spacer()
                    Button("添加词条", systemImage: "plus") {
                        newWord = ""
                        addError = ""
                        isAddingWord = true
                    }
                    .buttonStyle(.borderedProminent)
                }

                if model.productPreferences.dictionaryWords.isEmpty {
                    ContentUnavailableView(
                        "还没有个人词条",
                        systemImage: "book.closed",
                        description: Text("添加产品名、人名或缩写，让后续输入保持期望写法。")
                    )
                    .frame(maxWidth: .infinity, minHeight: 300)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(model.productPreferences.dictionaryWords.enumerated()), id: \.element) { index, word in
                            HStack(spacing: 12) {
                                Image(systemName: "book.closed").foregroundStyle(.secondary)
                                Text(word).font(AppTypography.primary)
                                Spacer()
                                Text("保持原样").font(AppTypography.primary).foregroundStyle(.secondary)
                                Button("删除 \(word)", systemImage: "trash") { model.removeDictionaryWord(word) }
                                    .labelStyle(.iconOnly)
                                    .buttonStyle(.plain)
                                    .foregroundStyle(.red)
                            }
                            .padding(.horizontal, 16)
                            .frame(minHeight: 57)
                            if index < model.productPreferences.dictionaryWords.count - 1 { Divider() }
                        }
                    }
                    .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 13))
                    .overlay(RoundedRectangle(cornerRadius: 13).stroke(Color.primary.opacity(0.08)))
                }
            }
            .padding(42)
            .padding(.bottom, 110)
            .frame(maxWidth: 920, alignment: .topLeading)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .sheet(isPresented: $isAddingWord) { addWordSheet }
    }

    private var addWordSheet: some View {
        VStack(alignment: .leading, spacing: 18) {
            PageHeading(title: "添加词条", description: "输入需要保持原样的产品名、人名或英文缩写。")
            TextField("例如 VoiceInput", text: $newWord)
                .textFieldStyle(.roundedBorder)
                .onSubmit(addWord)
                .accessibilityLabel("新词条")
            if !addError.isEmpty {
                Label(addError, systemImage: "exclamationmark.circle")
                    .font(AppTypography.primary).foregroundStyle(.red)
            }
            HStack {
                Spacer()
                Button("取消") { isAddingWord = false }
                Button("添加", action: addWord).buttonStyle(.borderedProminent)
            }
        }
        .padding(24)
        .frame(width: 420)
    }

    private func addWord() {
        if let error = model.addDictionaryWord(newWord) {
            addError = error
        } else {
            isAddingWord = false
        }
    }
}
