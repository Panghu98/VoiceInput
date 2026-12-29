import SwiftUI

struct DictionaryView: View {
    @EnvironmentObject private var model: ApplicationModel
    @State private var search = ""
    @State private var newWord = ""
    @State private var addError = ""
    @FocusState private var quickAddFocused: Bool

    private var words: [String] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return model.productPreferences.dictionaryWords.filter { query.isEmpty || $0.localizedCaseInsensitiveContains(query) }
    }
    private var suggestions: [String] {
        ["MacBook Pro", "DeepSeek", "Xcode"].filter { candidate in
            !model.productPreferences.dictionaryWords.contains { $0.caseInsensitiveCompare(candidate) == .orderedSame }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("个人词典").font(AppTypography.pageTitle)
                Spacer()
                Text("\(model.productPreferences.dictionaryWords.count) 个词条")
                    .font(AppTypography.secondary).foregroundStyle(.secondary)
            }
            HStack(spacing: 10) {
                TextField("搜索词条", text: $search)
                    .textFieldStyle(.roundedBorder).accessibilityLabel("搜索词条")
                TextField("输入新词，回车添加", text: $newWord)
                    .textFieldStyle(.roundedBorder).focused($quickAddFocused)
                    .onSubmit(addWord).accessibilityLabel("新词条")
                    .accessibilityIdentifier("dictionary-quick-add")
                Button("添加", action: addWord)
                    .disabled(newWord.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .keyboardShortcut(.return, modifiers: [.command])
            }
            if !addError.isEmpty {
                Label(addError, systemImage: "exclamationmark.circle")
                    .font(AppTypography.secondary).foregroundStyle(.red)
            }
            if words.isEmpty {
                ContentUnavailableView(
                    model.productPreferences.dictionaryWords.isEmpty ? "还没有个人词条" : "没有匹配的词条",
                    systemImage: "book.closed",
                    description: Text(model.productPreferences.dictionaryWords.isEmpty
                        ? "在上方输入产品名、人名或缩写，回车即可添加。" : "试试其他关键词。")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                        ForEach(words, id: \.self) { word in
                            HStack(spacing: 8) {
                                Text(word).font(AppTypography.primary)
                                    .lineLimit(2).truncationMode(.middle).help(word)
                                    .textSelection(.enabled)
                                Spacer(minLength: 0)
                                Button("删除 \(word)", systemImage: "trash") { model.removeDictionaryWord(word) }
                                    .labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(.secondary)
                                    .frame(width: 26, height: 28)
                            }
                            .padding(.horizontal, 12).frame(minHeight: 40)
                            .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }
            }
            if !suggestions.isEmpty {
                Divider()
                HStack(spacing: 8) {
                    Text("常用词").font(AppTypography.secondary).foregroundStyle(.secondary)
                    ForEach(suggestions, id: \.self) { word in
                        Button { newWord = word; addWord() } label: { Label(word, systemImage: "plus") }
                            .controlSize(.small)
                    }
                }
            }
            Text("词条保存在本机，用于保持产品名、人名和缩写的写法。")
                .font(AppTypography.secondary).foregroundStyle(.secondary)
        }
        .padding(.horizontal, WorkbenchLayout.horizontalPadding)
        .padding(.vertical, WorkbenchLayout.verticalPadding)
        .background(Color(nsColor: .textBackgroundColor))
        .onAppear { focusRequestedInput() }
        .onChange(of: model.isAddingDictionaryWord) { _, _ in focusRequestedInput() }
        .onChange(of: newWord) { _, _ in addError = "" }
        .accessibilityIdentifier("dictionary-page")
    }

    private func focusRequestedInput() {
        guard model.isAddingDictionaryWord else { return }
        quickAddFocused = true
        model.isAddingDictionaryWord = false
    }

    private func addWord() {
        if let error = model.addDictionaryWord(newWord) {
            addError = error
        } else {
            newWord = ""
            search = ""
            addError = ""
        }
        quickAddFocused = true
    }
}
