import Foundation

public struct BackupDeck: Codable, Equatable {
    public let id: UUID
    public let name: String
    public let createdAt: Date
    public let colorName: String?
    public let iconName: String?
    public init(id: UUID, name: String, createdAt: Date, colorName: String?, iconName: String?) {
        self.id = id; self.name = name; self.createdAt = createdAt
        self.colorName = colorName; self.iconName = iconName
    }
}

public struct BackupCard: Codable, Equatable {
    public let id: UUID
    public let deckID: UUID
    public let question: String
    public let answer: String
    public let createdAt: Date
    public let updatedAt: Date?
    public let reading: String?
    public let example: String?
    public let tags: String?
    public let importance: Int?
    public let sortOrder: Int?
    public let deletedAt: Date?

    public init(id: UUID, deckID: UUID, question: String, answer: String, createdAt: Date, updatedAt: Date?,
                reading: String?, example: String?, tags: String?, importance: Int?, sortOrder: Int?, deletedAt: Date?) {
        self.id = id; self.deckID = deckID; self.question = question; self.answer = answer
        self.createdAt = createdAt; self.updatedAt = updatedAt; self.reading = reading
        self.example = example; self.tags = tags; self.importance = importance
        self.sortOrder = sortOrder; self.deletedAt = deletedAt
    }
}

public enum BackupError: Error { case invalidRecords, unsupportedVersion }

/// Versioned snapshot of the persisted learning records, including trash and ratings.
public struct BackupArchive: Codable, Equatable {
    public let version: Int
    public let exportedAt: Date
    public let decks: [BackupDeck]
    public let cards: [BackupCard]
    public let ratings: [ReviewEntry]

    public init(exportedAt: Date, decks: [BackupDeck], cards: [BackupCard], ratings: [ReviewEntry]) {
        version = 1; self.exportedAt = exportedAt; self.decks = decks; self.cards = cards; self.ratings = ratings
    }

    public func validate() throws {
        guard version == 1 else { throw BackupError.unsupportedVersion }
        let deckIDs = Set(decks.map(\.id))
        let cardIDs = Set(cards.map(\.id))
        let ratingIDs = Set(ratings.map(\.id))
        guard deckIDs.count == decks.count, cardIDs.count == cards.count,
              ratingIDs.count == ratings.count,
              cards.allSatisfy({ deckIDs.contains($0.deckID) }),
              ratings.allSatisfy({ cardIDs.contains($0.key.cardID) }) else {
            throw BackupError.invalidRecords
        }
    }

    public func json() throws -> Data {
        try validate()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(self)
    }

    /// Spreadsheet export excludes trash; formula-like cells get a literal-text prefix.
    /// Exact original strings, including leading formula characters, remain in JSON.
    public func csv(deckID: UUID? = nil) throws -> Data {
        try validate()
        let deckByID = Dictionary(uniqueKeysWithValues: decks.map { ($0.id, $0.name) })
        var rows = [["question", "answer", "reading", "example", "tags", "deck", "importance"]]
        for card in cards where card.deletedAt == nil && (deckID == nil || card.deckID == deckID) {
            rows.append([card.question, card.answer, card.reading ?? "", card.example ?? "", card.tags ?? "",
                         deckByID[card.deckID] ?? "", String(card.importance ?? 0)])
        }
        let text = rows.map { $0.map(Self.csvCell).joined(separator: ",") }.joined(separator: "\r\n") + "\r\n"
        return Data([0xEF, 0xBB, 0xBF]) + Data(text.utf8)
    }

    private static func csvCell(_ original: String) -> String {
        let significant = original.trimmingCharacters(in: .whitespacesAndNewlines)
        let isFormula = significant.first.map { "=+-@".contains($0) } ?? false
        let leadingControl = original.first.map { $0 == "\t" || $0 == "\r" || $0 == "\n" } ?? false
        let value = isFormula || leadingControl ? "'" + original : original
        return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
