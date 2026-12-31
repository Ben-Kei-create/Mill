import SwiftUI
import SwiftData
import MillCore

enum DeckAppearance {
    static let colors = ["青", "緑", "紫", "橙", "グレー"]
    static let icons = ["book.closed", "text.book.closed", "globe", "graduationcap", "lightbulb", "star"]
    static func color(_ name: String?) -> Color {
        switch name {
        case "緑": return .green
        case "紫": return .purple
        case "橙": return .orange
        case "グレー": return .gray
        default: return .blue
        }
    }
    static func icon(_ name: String?) -> String { name.flatMap { icons.contains($0) ? $0 : nil } ?? icons[0] }
}

struct DeckEditorView: View {
    let deck: Deck
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var decks: [Deck]
    @Query private var words: [Word]
    private let deckID: UUID
    @State private var showDelete = false
    @State private var name: String
    @State private var color: String
    @State private var icon: String
    @State private var error: String?

    init(deck: Deck) {
        self.deck = deck
        self.deckID = deck.id
        _name = State(initialValue: deck.name)
        _color = State(initialValue: deck.colorName.flatMap { DeckAppearance.colors.contains($0) ? $0 : nil } ?? DeckAppearance.colors[0])
        _icon = State(initialValue: DeckAppearance.icon(deck.iconName))
    }

    private var canDelete: Bool {
        decks.count > 1 && !words.contains(where: { $0.deckID == deckID })
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("単語帳の表示") {
                    TextField("名前", text: $name)
                    Picker("色", selection: $color) {
                        ForEach(DeckAppearance.colors, id: \.self) { option in
                            Label(LocalizedStringKey(option), systemImage: "circle.fill").foregroundStyle(DeckAppearance.color(option)).tag(option)
                        }
                    }
                    Picker("アイコン", selection: $icon) {
                        ForEach(DeckAppearance.icons, id: \.self) { option in Image(systemName: option).accessibilityLabel(option).tag(option) }
                    }
                    Label(name.isEmpty ? String(localized: "プレビュー") : name, systemImage: icon).foregroundStyle(DeckAppearance.color(color))
                }
                Section("空の単語帳を削除") {
                    Text("カードが残っている単語帳（ゴミ箱のカードを含む）や最後の単語帳は削除できません。")
                        .font(.subheadline).foregroundStyle(.secondary)
                    Button("空の単語帳を削除", role: .destructive) { showDelete = true }
                        .disabled(!canDelete)
                        .accessibilityIdentifier("deleteEmptyDeck")
                }
            }
            .navigationTitle("単語帳を編集")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("キャンセル") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存", action: save).disabled(DraftRules.optionalText(name) == nil || name.count > 80)
                }
            }
            .confirmationDialog("空の単語帳を削除しますか？", isPresented: $showDelete, titleVisibility: .visible) {
                Button("削除", role: .destructive, action: deleteDeck)
                Button("キャンセル", role: .cancel) {}
            } message: {
                Text("カードや復習履歴は削除されません。対象の通知設定は必要に応じて更新してください。")
            }
            .alert("保存できませんでした", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK", role: .cancel) { error = nil }
            } message: { Text(error ?? "") }
        }
    }
    private func deleteDeck() {
        do {
            guard try CardStore.deleteEmptyDeck(id: deckID, context: context) else {
                error = String(localized: "カードが残っているか、最後の単語帳です。データは削除していません。")
                return
            }
            dismiss()
        } catch {
            self.error = String(localized: "単語帳を削除できませんでした。データは保持されています。")
        }
    }
    private func save() {
        guard let trimmed = DraftRules.optionalText(name), trimmed.count <= 80 else { return }
        guard !decks.contains(where: { $0.id != deck.id && DraftRules.normalizedQuestion($0.name) == DraftRules.normalizedQuestion(trimmed) }) else {
            error = String(localized: "同じ名前の単語帳が存在します。"); return
        }
        deck.name = trimmed; deck.colorName = color; deck.iconName = icon
        do { try context.save(); dismiss() }
        catch { context.rollback(); self.error = String(localized: "変更は保存されませんでした。再度お試しください。") }
    }
}
