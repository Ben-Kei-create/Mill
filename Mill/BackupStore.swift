import Foundation
import SwiftData
import MillCore

@MainActor
enum BackupStore {
    static func snapshot(_ context: ModelContext) throws -> BackupArchive {
        let decks = try context.fetch(FetchDescriptor<Deck>(sortBy: [SortDescriptor(\.createdAt)]))
        let words = try context.fetch(FetchDescriptor<Word>(sortBy: [SortDescriptor(\.createdAt)]))
        let ratings = try context.fetch(FetchDescriptor<ReviewLog>(sortBy: [SortDescriptor(\.reviewedAt)]))
        let savedDecks = decks.map { deck in
            BackupDeck(id: deck.id, name: deck.name, createdAt: deck.createdAt, colorName: deck.colorName, iconName: deck.iconName)
        }
        let savedCards = try words.map { card -> BackupCard in
            guard let id = card.stableID, let deck = card.deckID else { throw BackupError.invalidRecords }
            return BackupCard(id: id, deckID: deck, question: card.question, answer: card.answer,
                              createdAt: card.createdAt, updatedAt: card.updatedAt, reading: card.reading,
                              example: card.example, tags: card.tags, importance: card.importance,
                              sortOrder: card.sortOrder, deletedAt: card.deletedAt)
        }
        let entries = ratings.compactMap(\.entry)
        guard entries.count == ratings.count else { throw BackupError.invalidRecords }
        // Stable order makes the preview comparable even when timestamps tie.
        return BackupArchive(exportedAt: Date(), decks: savedDecks.sorted { $0.id.uuidString < $1.id.uuidString },
                             cards: savedCards.sorted { $0.id.uuidString < $1.id.uuidString },
                             ratings: entries.sorted { $0.id.uuidString < $1.id.uuidString })
    }

    static func plan(_ archive: BackupArchive, context: ModelContext) throws -> BackupRestorePlan {
        try BackupRestore.plan(source: archive, current: snapshot(context))
    }

    /// Re-check the user's preview immediately before the single save; no delete,
    /// replacement or updates to old objects, and roll back the whole insert on error.
    static func apply(_ archive: BackupArchive, reviewedPlan: BackupRestorePlan, context: ModelContext) throws -> Bool {
        guard !context.hasChanges else { throw BackupError.invalidRecords }
        let plan = try self.plan(archive, context: context)
        guard plan == reviewedPlan else { return false }
        guard plan.additions > 0 else { return true }
        do {
            for source in plan.decks {
                let deck = Deck(name: source.name, id: source.id)
                deck.createdAt = source.createdAt; deck.colorName = source.colorName; deck.iconName = source.iconName
                context.insert(deck)
            }
            for source in plan.cards {
                let card = Word(question: source.question, answer: source.answer, deckID: source.deckID,
                                sortOrder: source.sortOrder, reading: source.reading, example: source.example,
                                tags: source.tags, importance: source.importance ?? 0)
                card.stableID = source.id; card.createdAt = source.createdAt; card.updatedAt = source.updatedAt
                card.importance = source.importance; card.deletedAt = source.deletedAt
                context.insert(card)
            }
            for source in plan.ratings { context.insert(ReviewLog(source)) }
            try context.save()
            return true
        } catch {
            context.rollback()
            throw error
        }
    }
}
