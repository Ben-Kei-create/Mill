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
    @State private var search = ""
    @State private var visibleLimit = 50
    @State private var selectionMode = false
    @State private var selectedWords = Set<PersistentIdentifier>()
    @State private var moveTargetID: UUID?
    @State private var showMove = false
    @State private var showDeckEditor = false
    @State private var showCSV = false
    @State private var errorMessage: String?
    @State private var baseline = EditorSnapshot()
    @State private var discardIntent: DiscardIntent?
    @State private var firstRun: Bool
    @State private var authoredIDs: Set<UUID> = []
    private enum InputField: Hashable { case question, answer }
    @FocusState private var focusedField: InputField?

    init(firstRun: Bool = false) {
        _firstRun = State(initialValue: firstRun)
    }

    // Only successfully saved new cards from this editor visit qualify.
    // Imports, samples, edits, and cards moved to trash do not count.
    private var authoredActiveIDs: Set<UUID> {
        Set(words.filter { $0.deletedAt == nil }.compactMap(\.stableID)).intersection(authoredIDs)
    }

    private struct EditorSnapshot: Equatable {
        var question = "", answer = "", reading = "", example = "", tags = ""
        var importance = 0
        var deckID: UUID?
    }
    private enum DiscardIntent {
        case close, clear, edit(PersistentIdentifier), duplicate(PersistentIdentifier)
    }
    private var snapshot: EditorSnapshot {
        .init(question: newQuestion, answer: newAnswer, reading: newReading,
              example: newExample, tags: newTags, importance: importance,
              deckID: editingID == nil ? nil : selectedDeckID)
    }
    private var hasUnsavedChanges: Bool { snapshot != baseline }

    private var draft: CardDraft { .init(question: newQuestion, answer: newAnswer) }
    private var editingWord: Word? { words.first { $0.persistentModelID == editingID } }
    private var duplicateWord: Word? { words.first { $0.persistentModelID == duplicateID } }
    private var selectedDeck: Deck? { decks.first { $0.id == selectedDeckID } }
    private var filteredCards: [Word] {
        let query = DraftRules.normalizedQuestion(search)
        return CardStore.ordered(words.filter { word in
            word.deletedAt == nil && word.deckID == selectedDeckID && (query.isEmpty ||
                [word.question, word.answer, word.reading ?? "", word.tags ?? ""].contains { DraftRules.normalizedQuestion($0).contains(query) })
        })
    }

    var body: some View {
        let filtered = filteredCards
        let visible = Array(filtered.prefix(visibleLimit))
        NavigationStack {
            ScrollViewReader { scroll in
            Form {
                Section("単語帳") {
                    Picker("登録先", selection: $selectedDeckID) {
                        ForEach(decks) { deck in Label(deck.name, systemImage: DeckAppearance.icon(deck.iconName)).tag(Optional(deck.id)) }
                    }
                    .accessibilityIdentifier("editDeckPicker")
                    DisclosureGroup("単語帳の管理") {
                    if let selectedDeck {
                        Label(selectedDeck.name, systemImage: DeckAppearance.icon(selectedDeck.iconName))
                            .foregroundStyle(DeckAppearance.color(selectedDeck.colorName))
                        Button("この単語帳を編集") { showDeckEditor = true }
                        Button("CSVから取り込む") { showCSV = true }
                    }
                    TextField("新しい単語帳の名前", text: $newDeckName)
                    Button("単語帳を作成", action: addDeck)
                        .disabled(DraftRules.optionalText(newDeckName) == nil || newDeckName.count > 80)
                    }
                }
                Section(LocalizedStringKey(editingID == nil ? "新しいカード" : "カードを編集")) {
                    if firstRun {
                        Text("自作カード \(min(authoredActiveIDs.count, 3)) / 3枚")
                            .font(.caption).foregroundStyle(.secondary)
                            .accessibilityIdentifier("firstRunCardCount")
                    }
                    TextField("質問", text: $newQuestion, axis: .vertical)
                        .focused($focusedField, equals: .question)
                        .accessibilityIdentifier("newQuestion")
                        .id("cardEditorQuestion")
                    TextField("答え", text: $newAnswer, axis: .vertical)
                        .focused($focusedField, equals: .answer)
                        .accessibilityIdentifier("newAnswer")
                    Text("質問 \(newQuestion.count) / 答え \(newAnswer.count)文字（各最大2,000）")
                        .font(.caption).foregroundStyle(draft.exceedsLimit ? Color.orange : Color.secondary)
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
                    Button(LocalizedStringKey(editingID == nil ? "登録" : "変更を保存"), action: validateSave)
                        .disabled(!draft.isValid || selectedDeckID == nil)
                        .accessibilityIdentifier("saveCard")
                    if editingID != nil || hasUnsavedChanges { Button("編集を取り消す") { requestDiscard(.clear) } }
                    if firstRun {
                        if !authoredActiveIDs.isEmpty {
                            NavigationLink {
                                ReviewView(candidateIDs: authoredActiveIDs)
                            } label: {
                                Label("作ったカードで復習する", systemImage: "arrow.right.circle")
                            }
                            .disabled(hasUnsavedChanges)
                            .accessibilityIdentifier("firstRunReview")
                        }
                    }
                    if hasUnsavedChanges { Text("未保存の変更があります").font(.caption).foregroundStyle(.secondary) }
                }
                Section("登録済み（\(filtered.count)件）") {
                    TextField("質問・答え・読み・タグを検索", text: $search)
                        .accessibilityIdentifier("searchCards")
                    Button(LocalizedStringKey(selectionMode ? "選択を終了" : "カードをまとめて移動")) {
                        selectionMode.toggle(); selectedWords = []
                    }
                    if selectionMode {
                        Button("検索結果の全\(filtered.count)件を選択") { selectedWords.formUnion(filtered.map(\.persistentModelID)) }
                        Text("選択対象にはまだ表示していない検索結果も含みます。").font(.caption).foregroundStyle(.secondary)
                        Button("選択した\(selectedWords.count)件の移動先を指定") {
                            moveTargetID = decks.first { $0.id != selectedDeckID }?.id
                            showMove = true
                        }.disabled(selectedWords.isEmpty || decks.count < 2 || hasUnsavedChanges)
                    }
                    if filtered.isEmpty { Text("まだカードはありません").foregroundStyle(.secondary) }
                    if !filtered.isEmpty {
                        Text("\(visible.count) / \(filtered.count)件を表示")
                            .font(.caption).foregroundStyle(.secondary)
                            .accessibilityIdentifier("manageVisibleCount")
                        if visible.count < filtered.count {
                            Button("さらに\(min(50, filtered.count - visible.count))件表示") { visibleLimit += 50 }
                                .accessibilityIdentifier("manageShowMore")
                        }
                    }
                    ForEach(visible) { word in
                        Button {
                            if selectionMode {
                                if !selectedWords.insert(word.persistentModelID).inserted { selectedWords.remove(word.persistentModelID) }
                            } else { requestDiscard(.edit(word.persistentModelID)) }
                        } label: {
                            HStack {
                                if selectionMode { Image(systemName: selectedWords.contains(word.persistentModelID) ? "checkmark.circle.fill" : "circle") }
                                VStack(alignment: .leading, spacing: 4) {
                                Text(word.question).font(.headline).foregroundStyle(.primary)
                                Text(word.answer).foregroundStyle(.secondary)
                                if let tags = word.tags, !tags.isEmpty {
                                    Text(tags).font(.caption).foregroundStyle(.secondary)
                                }
                                }
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("manageCardRow-\(word.stableID?.uuidString ?? "unassigned")")
                        .swipeActions(edge: .leading, allowsFullSwipe: false) {
                            if !selectionMode { Button("複製") { requestDiscard(.duplicate(word.persistentModelID)) }.tint(.blue) }
                        }
                    }
                    .onDelete(perform: selectionMode ? nil : { offsets in moveToTrash(offsets: offsets, visible: visible) })
                }
                Section {
                    Button("ゴミ箱（\(words.filter { $0.deletedAt != nil }.count)件）") { showTrash = true }
                }
            }
            .onChange(of: authoredIDs) { _, _ in
                // After a successful new-card save, the form may have been
                // scrolled under the keyboard to reach Register. Return to
                // the actual input, rather than leaving a blank field offscreen.
                focusedField = nil
                scroll.scrollTo("cardEditorQuestion", anchor: .center)
            }
            }
            .navigationTitle("単語管理")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("閉じる") { requestDiscard(.close) } }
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
                Button(LocalizedStringKey(editingID == nil ? "別カードとして登録" : "このカードを保存")) { save(updating: editingWord) }
                Button("キャンセル", role: .cancel) {}
            } message: {
                Text(verbatim: duplicateWord.map { String(localized: "既存の答え：\($0.answer)") } ?? String(localized: "登録内容を確認してください。"))
            }
            .onChange(of: selectedDeckID) { _, _ in selectedWords = []; selectionMode = false; search = ""; visibleLimit = 50 }
            .onChange(of: search) { _, _ in
                visibleLimit = 50
                selectedWords.formIntersection(Set(filteredCards.map(\.persistentModelID)))
            }
            .sheet(isPresented: $showTrash) { TrashView() }
            .sheet(isPresented: $showDeckEditor) { if let selectedDeck { DeckEditorView(deck: selectedDeck) } }
            .sheet(isPresented: $showCSV) { if let selectedDeck { CSVImportView(deckID: selectedDeck.id, deckName: selectedDeck.name) } }
            .sheet(isPresented: $showMove) {
                NavigationStack {
                    Form {
                        Picker("移動先", selection: $moveTargetID) {
                            ForEach(decks.filter { $0.id != selectedDeckID }) { deck in Text(deck.name).tag(Optional(deck.id)) }
                        }
                        Text("質問が重複する場合も別カードとして保持します。復習履歴や答えは変更しません。")
                            .font(.caption).foregroundStyle(.secondary)
                        Button("移動を確定", action: moveSelection).disabled(moveTargetID == nil || selectedWords.isEmpty)
                    }.navigationTitle("移動先を選択")
                        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("キャンセル") { showMove = false } } }
                }
            }
            .alert("未保存の変更を破棄しますか？", isPresented: Binding(
                get: { discardIntent != nil }, set: { if !$0 { discardIntent = nil } }
            ), presenting: discardIntent) { intent in
                Button("変更を破棄", role: .destructive) {
                    perform(intent)
                    discardIntent = nil
                }
                Button("編集を続ける", role: .cancel) { discardIntent = nil }
            } message: { _ in
                Text("保存していない入力は失われます。")
            }
            .alert("保存できませんでした", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("OK", role: .cancel) { errorMessage = nil }
            } message: { Text(errorMessage ?? "") }
        }
        .interactiveDismissDisabled(hasUnsavedChanges)
    }

    private func requestDiscard(_ intent: DiscardIntent) {
        if case .edit(let id) = intent, editingID == id { return }
        if hasUnsavedChanges { discardIntent = intent }
        else { perform(intent) }
    }

    private func perform(_ intent: DiscardIntent) {
        switch intent {
        case .close: dismiss()
        case .clear: clearDraft()
        case .edit(let id), .duplicate(let id):
            guard let word = words.first(where: { $0.persistentModelID == id && $0.deletedAt == nil }) else { return }
            if case .duplicate = intent { duplicateDraft(word) }
            else { beginEdit(word) }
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
        var createdID: UUID?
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
            let created = Word(
                question: draft.question, answer: draft.answer,
                deckID: selectedDeckID, sortOrder: CardStore.nextOrder(in: words, deckID: selectedDeckID),
                reading: reading, example: example, tags: tags, importance: importance
            )
            createdID = created.stableID
            modelContext.insert(created)
        }
        do {
            try modelContext.save()
            clearDraft()
            if firstRun, let createdID {
                focusedField = nil
                authoredIDs.insert(createdID)
            }
        } catch {
            modelContext.rollback()
            errorMessage = String(localized: "入力は保持しました。端末の空き容量などを確認して再度お試しください。")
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
        baseline = snapshot
    }

    private func duplicateDraft(_ word: Word) {
        beginEdit(word)
        editingID = nil
        duplicateID = nil
        baseline = EditorSnapshot()
    }

    private func moveSelection() {
        if hasUnsavedChanges { errorMessage = String(localized: "先に編集中のカードを保存または取り消してください。"); return }
        guard let target = moveTargetID, decks.contains(where: { $0.id == target }), target != selectedDeckID else { return }
        let cards = CardStore.ordered(words.filter { selectedWords.contains($0.persistentModelID) && $0.deletedAt == nil && $0.deckID == selectedDeckID })
        guard !cards.isEmpty else { return }
        do {
            try CardStore.move(cards, to: target, allWords: words, context: modelContext)
            if cards.contains(where: { $0.persistentModelID == editingID }) { clearDraft() }
            selectedWords = []; selectionMode = false; showMove = false
        } catch { modelContext.rollback(); showMove = false; errorMessage = String(localized: "カードを移動できませんでした。") }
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
        baseline = EditorSnapshot()
    }

    private func addDeck() {
        guard let name = DraftRules.optionalText(newDeckName), name.count <= 80 else { return }
        guard !decks.contains(where: { DraftRules.normalizedQuestion($0.name) == DraftRules.normalizedQuestion(name) }) else {
            errorMessage = String(localized: "同じ名前の単語帳が既にあります。")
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
            errorMessage = String(localized: "単語帳を作成できませんでした。")
        }
    }

    private func moveToTrash(offsets: IndexSet, visible: [Word]) {
        if hasUnsavedChanges { errorMessage = String(localized: "先に編集中のカードを保存または取り消してください。"); return }
        let cards = offsets.compactMap { visible.indices.contains($0) ? visible[$0] : nil }
        for card in cards { card.deletedAt = Date() }
        do {
            try modelContext.save()
            if cards.contains(where: { $0.persistentModelID == editingID }) { clearDraft() }
        } catch {
            modelContext.rollback()
            errorMessage = String(localized: "カードをごみ箱へ移動できませんでした。")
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
        .modelContainer(for: [Word.self, Deck.self, ReviewLog.self], inMemory: true)
}
