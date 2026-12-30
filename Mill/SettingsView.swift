import SwiftUI
import SwiftData
import MillCore

struct SettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Word.createdAt) private var words: [Word]
    @Query(sort: \Deck.createdAt) private var decks: [Deck]
    @State private var selectedDeckID: UUID?
    @State private var newDeckName = ""
    @State private var newQuestion = ""
    @State private var newAnswer = ""
    @State private var newReading = ""
    @State private var newExample = ""
    @State private var newTags = ""
    @State private var importance = 0
    @State private var editingID: PersistentIdentifier?
    @State private var duplicateID: PersistentIdentifier?
    @State private var showDuplicate = false
    @State private var showTrash = false
    @State private var errorMessage: String?

    private var draft: CardDraft { .init(question: newQuestion, answer: newAnswer) }
    private var editingWord: Word? { words.first { $0.persistentModelID == editingID } }
    private var duplicateWord: Word? { words.first { $0.persistentModelID == duplicateID } }
    private var filteredCards: [Word] {
        CardStore.ordered(words.filter {
            $0.deletedAt == nil && $0.deckID == selectedDeckID
        })
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("単語帳") {
                    Picker("登録先", selection: $selectedDeckID) {
                        ForEach(decks) { deck in Text(deck.name).tag(Optional(deck.id)) }
                    }
                    .accessibilityIdentifier("editDeckPicker")
                    TextField("新しい単語帳の名前", text: $newDeckName)
                    Button("単語帳を作成", action: addDeck)
                        .disabled(DraftRules.optionalText(newDeckName) == nil)
                }
                Section(editingID == nil ? "新しいカード" : "カードを編集") {
                    TextField("質問", text: $newQuestion, axis: .vertical)
                        .accessibilityIdentifier("newQuestion")
                    TextField("答え", text: $newAnswer, axis: .vertical)
                        .accessibilityIdentifier("newAnswer")
                    DisclosureGroup("詳細（任意）") {
                        TextField("読み", text: $newReading)
                        TextField("例文", text: $newExample, axis: .vertical)
                        TextField("タグ（カンマ区切り）", text: $newTags)
                        Picker("重要度", selection: $importance) {
                            Text("通常").tag(0)
                            Text("重要").tag(1)
                            Text("最重要").tag(2)
                        }
                    }
                    Button(editingID == nil ? "登録" : "変更を保存", action: validateSave)
                        .disabled(!draft.isValid || selectedDeckID == nil)
                        .accessibilityIdentifier("saveCard")
                    if editingID != nil { Button("編集を取り消す", action: clearDraft) }
                }
                Section("登録済み（\(filteredCards.count)件）") {
                    if filteredCards.isEmpty { Text("まだカードはありません").foregroundStyle(.secondary) }
                    ForEach(filteredCards) { word in
                        Button { beginEdit(word) } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(word.question).font(.headline).foregroundStyle(.primary)
                                Text(word.answer).foregroundStyle(.secondary)
                                if let tags = word.tags, !tags.isEmpty {
                                    Text(tags).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    .onDelete(perform: moveToTrash)
                }
                Section {
                    Button("ゴミ箱（\(words.filter { $0.deletedAt != nil }.count)件）") { showTrash = true }
                }
            }
            .navigationTitle("単語管理")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("閉じる") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) { EditButton() }
            }
            .onAppear { if selectedDeckID == nil { selectedDeckID = decks.first?.id } }
            .onChange(of: decks.map(\.id)) { _, ids in
                if let selectedDeckID, ids.contains(selectedDeckID) { return }
                selectedDeckID = ids.first
            }
            .confirmationDialog("同じ質問が登録済みです", isPresented: $showDuplicate, titleVisibility: .visible) {
                if editingID == nil {
                    Button("既存カードを更新") { if let duplicateWord { save(updating: duplicateWord) } }
                }
                Button(editingID == nil ? "別カードとして登録" : "このカードを保存") { save(updating: editingWord) }
                Button("キャンセル", role: .cancel) {}
            } message: {
                Text(duplicateWord.map { "既存の答え：\($0.answer)" } ?? "登録内容を確認してください。")
            }
            .sheet(isPresented: $showTrash) { TrashView() }
            .alert("保存できませんでした", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("OK", role: .cancel) { errorMessage = nil }
            } message: { Text(errorMessage ?? "") }
        }
    }

    private func validateSave() {
        guard draft.isValid, let selectedDeckID else { return }
        if let existing = CardStore.duplicate(question: draft.question, deckID: selectedDeckID, in: words, except: editingID) {
            duplicateID = existing.persistentModelID
            showDuplicate = true
        } else {
            save(updating: editingWord)
        }
    }

    private func save(updating word: Word?) {
        guard draft.isValid, let selectedDeckID else { return }
        let reading = DraftRules.optionalText(newReading)
        let example = DraftRules.optionalText(newExample)
        let tags = DraftRules.optionalText(DraftRules.normalizedTags(newTags).joined(separator: ", "))
        if let word {
            if word.deckID != selectedDeckID {
                word.sortOrder = CardStore.nextOrder(in: words, deckID: selectedDeckID)
            }
            word.question = draft.question
            word.answer = draft.answer
            word.reading = reading
            word.example = example
            word.tags = tags
            word.importance = importance
            word.deckID = selectedDeckID
            word.updatedAt = Date()
        } else {
            modelContext.insert(Word(
                question: draft.question, answer: draft.answer,
                deckID: selectedDeckID, sortOrder: CardStore.nextOrder(in: words, deckID: selectedDeckID),
                reading: reading, example: example, tags: tags, importance: importance
            ))
        }
        do {
            try modelContext.save()
            clearDraft()
        } catch {
            modelContext.rollback()
            errorMessage = "入力は保持しました。端末の空き容量などを確認して再度お試しください。"
        }
    }

    private func beginEdit(_ word: Word) {
        editingID = word.persistentModelID
        newQuestion = word.question
        newAnswer = word.answer
        newReading = word.reading ?? ""
        newExample = word.example ?? ""
        newTags = word.tags ?? ""
        importance = word.importance ?? 0
        selectedDeckID = word.deckID
    }

    private func clearDraft() {
        newQuestion = ""
        newAnswer = ""
        newReading = ""
        newExample = ""
        newTags = ""
        importance = 0
        editingID = nil
        duplicateID = nil
    }

    private func addDeck() {
        guard let name = DraftRules.optionalText(newDeckName) else { return }
        guard !decks.contains(where: { DraftRules.normalizedQuestion($0.name) == DraftRules.normalizedQuestion(name) }) else {
            errorMessage = "同じ名前の単語帳が既にあります。"
            return
        }
        let deck = Deck(name: name)
        modelContext.insert(deck)
        do {
            try modelContext.save()
            selectedDeckID = deck.id
            newDeckName = ""
        } catch {
            modelContext.rollback()
            errorMessage = "単語帳を作成できませんでした。"
        }
    }

    private func moveToTrash(offsets: IndexSet) {
        let cards = offsets.compactMap { filteredCards.indices.contains($0) ? filteredCards[$0] : nil }
        for card in cards { card.deletedAt = Date() }
        do {
            try modelContext.save()
            if cards.contains(where: { $0.persistentModelID == editingID }) { clearDraft() }
        } catch {
            modelContext.rollback()
            errorMessage = "カードをごみ箱へ移動できませんでした。"
        }
    }
}

struct TrashView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Word.createdAt, order: .reverse) private var words: [Word]
    @State private var saveError = false
    private var removed: [Word] { words.filter { $0.deletedAt != nil } }

    var body: some View {
        NavigationStack {
            List {
                if removed.isEmpty { Text("ゴミ箱は空です").foregroundStyle(.secondary) }
                ForEach(removed) { word in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(word.question).font(.headline)
                            Text(word.answer).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("復元") { restore(word) }.buttonStyle(.bordered)
                    }
                }
            }
            .navigationTitle("ゴミ箱")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("閉じる") { dismiss() } } }
            .alert("復元できませんでした", isPresented: $saveError) {
                Button("OK", role: .cancel) {}
            }
        }
    }

    private func restore(_ word: Word) {
        word.deletedAt = nil
        do { try modelContext.save() }
        catch { modelContext.rollback(); saveError = true }
    }
}

#Preview {
    SettingsView()
        .modelContainer(for: [Word.self, Deck.self], inMemory: true)
}
