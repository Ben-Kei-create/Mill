import Foundation
import SwiftData
import MillCore

@MainActor
enum CardStore {
    /// Reconciles older cards with the additive data model. Never deletes cards
    /// or replaces the persistent store. A write failure is handled by the caller.
    static func prepare(_ context: ModelContext) throws {
        var decks = try context.fetch(FetchDescriptor<Deck>(sortBy: [SortDescriptor(\.createdAt)]))
        if decks.isEmpty {
            let initial = Deck(name: String(localized: "単語帳"))
            context.insert(initial)
            decks = [initial]
        }
        let deckIDs = Set(decks.map(\.id))
        let cards = try context.fetch(FetchDescriptor<Word>(sortBy: [SortDescriptor(\.createdAt)]))
        var used = Set<UUID>()
        // In existing stores cards were displayed from newest to oldest.
        // Backfill append-order values and preserve established order values.
        var next = Dictionary(grouping: cards.filter { $0.sortOrder != nil }, by: { $0.deckID })
            .mapValues { rows in (rows.compactMap(\.sortOrder).max() ?? -1) + 1 }

        for card in cards {
            if let id = card.stableID, !used.contains(id) {
                used.insert(id)
            } else {
                var id = UUID()
                while used.contains(id) { id = UUID() }
                card.stableID = id
                used.insert(id)
            }
            if card.deckID.map(deckIDs.contains) != true { card.deckID = decks[0].id }
            if card.updatedAt == nil { card.updatedAt = card.createdAt }
            if card.importance == nil { card.importance = 0 }
            if card.sortOrder == nil {
                let key = card.deckID
                let value = next[key, default: 0]
                card.sortOrder = value
                next[key] = value + 1
            }
        }
        if context.hasChanges { try context.save() }
    }

    static func nextOrder(in cards: [Word], deckID: UUID) -> Int {
        (cards.filter { $0.deckID == deckID }.compactMap(\.sortOrder).max() ?? -1) + 1
    }

    /// Newest cards first; order is independent of later edits.
    static func ordered(_ cards: [Word]) -> [Word] {
        cards.sorted {
            if ($0.sortOrder ?? -1) != ($1.sortOrder ?? -1) {
                return ($0.sortOrder ?? -1) > ($1.sortOrder ?? -1)
            }
            if $0.createdAt != $1.createdAt { return $0.createdAt > $1.createdAt }
            return ($0.stableID?.uuidString ?? "") < ($1.stableID?.uuidString ?? "")
        }
    }

    /// Keep card identity and relative display order; moving never merges or updates content.
    static func move(_ cards: [Word], to deckID: UUID, allWords: [Word], context: ModelContext) throws {
        var order = nextOrder(in: allWords, deckID: deckID)
        for card in ordered(cards).reversed() where card.deletedAt == nil && card.deckID != deckID {
            card.deckID = deckID
            card.sortOrder = order
            card.updatedAt = Date()
            order += 1
        }
        try context.save()
    }

    /// Deleting an empty deck is intentionally separate from moving or
    /// trashing cards. A trashed card still references its original deck.
    static func deleteEmptyDeck(id: UUID, context: ModelContext) throws -> Bool {
        guard !context.hasChanges else { return false }
        let decks = try context.fetch(FetchDescriptor<Deck>())
        guard decks.count > 1,
              let deck = decks.first(where: { $0.id == id }) else { return false }
        let cards = try context.fetch(FetchDescriptor<Word>())
        guard !cards.contains(where: { $0.deckID == id }) else { return false }
        context.delete(deck)
        do { try context.save(); return true }
        catch { context.rollback(); throw error }
    }

    static func duplicate(question: String, deckID: UUID, in words: [Word], except id: PersistentIdentifier? = nil) -> Word? {
        let normalized = DraftRules.normalizedQuestion(question)
        return ordered(words).first {
            $0.deletedAt == nil && $0.deckID == deckID &&
            $0.persistentModelID != id &&
            DraftRules.normalizedQuestion($0.question) == normalized
        }
    }
}
