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
    @State private var name: String
    @State private var color: String
    @State private var icon: String
    @State private var error: String?

    init(deck: Deck) {
        self.deck = deck
        _name = State(initialValue: deck.name)
        _color = State(initialValue: deck.colorName.flatMap { DeckAppearance.colors.contains($0) ? $0 : nil } ?? DeckAppearance.colors[0])
        _icon = State(initialValue: DeckAppearance.icon(deck.iconName))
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
            }
            .navigationTitle("単語帳を編集")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("キャンセル") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存", action: save).disabled(DraftRules.optionalText(name) == nil || name.count > 80)
                }
            }
            .alert("保存できませんでした", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK", role: .cancel) { error = nil }
            } message: { Text(error ?? "") }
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
