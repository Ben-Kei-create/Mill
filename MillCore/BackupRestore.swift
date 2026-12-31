import Foundation

public struct BackupRestorePlan: Equatable {
    public let decks: [BackupDeck]
    public let cards: [BackupCard]
    public let ratings: [ReviewEntry]
    public let identical: Int
    public let conflicts: Int
    public let blocked: Int

    public var additions: Int { decks.count + cards.count + ratings.count }
}

public enum BackupRestore {
    public static let maximumBytes = 20_000_000

    public static func decode(_ data: Data) throws -> BackupArchive {
        guard data.count <= maximumBytes else { throw BackupError.invalidRecords }
        let archive = try JSONDecoder().decode(BackupArchive.self, from: data)
        try archive.validate()
        // Do not permit hostile or unusable sort counters on imported data.
        guard archive.decks.count <= 10_000, archive.cards.count <= 100_000,
              archive.ratings.count <= 200_000,
              archive.cards.allSatisfy({ ($0.sortOrder ?? 0) >= 0 && ($0.sortOrder ?? 0) <= 1_000_000_000 }),
              archive.ratings.allSatisfy({ $0.intervalDays >= 0 && $0.intervalDays <= 90 && $0.dueAt >= $0.reviewedAt }) else {
            throw BackupError.invalidRecords
        }
        return archive
    }

    /// Add missing IDs only. A differing record with the same ID is never overwritten.
    /// New descendants of a conflicting parent are withheld rather than attached to
    /// a different meaning. Matching records are idempotent.
    public static func plan(source: BackupArchive, current: BackupArchive) throws -> BackupRestorePlan {
        try source.validate()
        try current.validate()
        let decksByID = Dictionary(uniqueKeysWithValues: current.decks.map { ($0.id, $0) })
        let cardsByID = Dictionary(uniqueKeysWithValues: current.cards.map { ($0.id, $0) })
        let ratingsByID = Dictionary(uniqueKeysWithValues: current.ratings.map { ($0.id, $0) })
        var decks: [BackupDeck] = [], cards: [BackupCard] = [], ratings: [ReviewEntry] = []
        var safeDecks = Set<UUID>(), safeCards = Set<UUID>()
        var identical = 0, conflicts = 0, blocked = 0
        for deck in source.decks {
            if let old = decksByID[deck.id] {
                if old == deck { identical += 1; safeDecks.insert(deck.id) }
                else { conflicts += 1 }
            } else { decks.append(deck); safeDecks.insert(deck.id) }
        }
        for card in source.cards {
            guard safeDecks.contains(card.deckID) else { blocked += 1; continue }
            if let old = cardsByID[card.id] {
                if old == card { identical += 1; safeCards.insert(card.id) }
                else { conflicts += 1 }
            } else { cards.append(card); safeCards.insert(card.id) }
        }
        for rating in source.ratings {
            guard safeCards.contains(rating.key.cardID) else { blocked += 1; continue }
            if let old = ratingsByID[rating.id] {
                if old == rating { identical += 1 } else { conflicts += 1 }
            } else { ratings.append(rating) }
        }
        return BackupRestorePlan(decks: decks, cards: cards, ratings: ratings,
                                 identical: identical, conflicts: conflicts, blocked: blocked)
    }
}
