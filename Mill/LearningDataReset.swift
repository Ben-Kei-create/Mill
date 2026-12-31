import Foundation
import SwiftData
import MillCore

/// The preview includes actual persistent identities, not just counts; a new or
/// removed record invalidates consent even when total counts happen to match.
struct LearningResetPreview: Equatable {
    let deckIDs: Set<PersistentIdentifier>
    let cardIDs: Set<PersistentIdentifier>
    let trashIDs: Set<PersistentIdentifier>
    let ratingIDs: Set<PersistentIdentifier>
}

@MainActor
enum LearningDataReset {
    static func preview(_ context: ModelContext) throws -> LearningResetPreview {
        let decks = try context.fetch(FetchDescriptor<Deck>())
        let cards = try context.fetch(FetchDescriptor<Word>())
        let logs = try context.fetch(FetchDescriptor<ReviewLog>())
        return makePreview(decks: decks, cards: cards, logs: logs)
    }

    private static func makePreview(decks: [Deck], cards: [Word], logs: [ReviewLog]) -> LearningResetPreview {
        .init(deckIDs: Set(decks.map(\.persistentModelID)),
              cardIDs: Set(cards.map(\.persistentModelID)),
              trashIDs: Set(cards.filter { $0.deletedAt != nil }.map(\.persistentModelID)),
              ratingIDs: Set(logs.map(\.persistentModelID)))
    }

    /// Only an explicit, fresh preview can authorize the store change. The
    /// atomic save leaves one empty starter deck and no dangling review logs.
    static func apply(_ reviewed: LearningResetPreview, context: ModelContext) throws -> Bool {
        guard !context.hasChanges else { return false }
        let decks = try context.fetch(FetchDescriptor<Deck>())
        let cards = try context.fetch(FetchDescriptor<Word>())
        let logs = try context.fetch(FetchDescriptor<ReviewLog>())
        guard makePreview(decks: decks, cards: cards, logs: logs) == reviewed else { return false }
        for log in logs { context.delete(log) }
        for card in cards { context.delete(card) }
        for deck in decks { context.delete(deck) }
        context.insert(Deck(name: String(localized: "単語帳")))
        do { try context.save(); return true }
        catch { context.rollback(); throw error }
    }

    /// Clear only Mill's study ledger/session keys, not unrelated preferences,
    /// and call only after the database transaction succeeds.
    static func clearStudyPreferences(_ defaults: UserDefaults) {
        for key in defaults.dictionaryRepresentation().keys
        where key == "review.studyTimes.v1" || key == "review.session.v1" || key.hasPrefix("review.session.reminder.v1.") {
            defaults.removeObject(forKey: key)
        }
    }
}
