import SwiftUI
import SwiftData
import MillCore

struct SettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \.createdAt) private var words: [Word]
    @State private var newQuestion = ""
    @State private var newAnswer = ""
    @State private var errorMessage: String?
    private var draft: CardDraft { .init(question: newQuestion, answer: newAnswer) }

    var body: some View {
        NavigationStack {
            Form {
                Section("新しいカード") {
                    TextField("質問", text: $newQuestion, axis: .vertical)
                        .accessibilityIdentifier("newQuestion")
                    TextField("答え", text: $newAnswer, axis: .vertical)
                        .accessibilityIdentifier("newAnswer")
                    Button("登録", action: addWord)
                        .disabled(!draft.isValid)
                        .accessibilityIdentifier("saveCard")
                }
                Section("登録済み（\(words.count)件）") {
                    if words.isEmpty { Text("まだカードはありません").foregroundStyle(.secondary) }
                    ForEach(words) { word in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(word.question).font(.headline)
                            Text(word.answer).foregroundStyle(.secondary)
                        }
                    }
                    .onDelete(perform: deleteWords)
                }
            }
            .navigationTitle("単語管理")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("閉じる") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) { EditButton() }
            }
            .alert("保存できませんでした", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("OK", role: .cancel) { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    private func addWord() {
        guard draft.isValid else { return }
        let card = Word(question: draft.question, answer: draft.answer)
        modelContext.insert(card)
        do {
            try modelContext.save()
            newQuestion = ""
            newAnswer = ""
        } catch {
            modelContext.rollback()
            errorMessage = "入力は保持しました。空き容量などを確認して再度お試しください。"
        }
    }

    private func deleteWords(offsets: IndexSet) {
        let cards = offsets.compactMap { words.indices.contains($0) ? words[$0] : nil }
        for card in cards { modelContext.delete(card) }
        do { try modelContext.save() }
        catch {
            modelContext.rollback()
            errorMessage = "カードを削除できませんでした。再度お試しください。"
        }
    }
}

#Preview {
    SettingsView()
        .modelContainer(for: Word.self, inMemory: true)
}
