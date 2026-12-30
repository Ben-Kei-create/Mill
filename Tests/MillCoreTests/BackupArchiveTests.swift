import XCTest
@testable import MillCore

final class BackupArchiveTests: XCTestCase {
    func testRoundTripAndSafeCSV() throws {
        let time = Date(timeIntervalSince1970: 1700000000)
        let deck = BackupDeck(id: UUID(), name: "日本語", createdAt: time, colorName: "blue", iconName: nil)
        let card = BackupCard(id: UUID(), deckID: deck.id, question: "=1+1", answer: "答え, \"引用\"\n次", createdAt: time,
                              updatedAt: nil, reading: nil, example: "例", tags: nil, importance: 2, sortOrder: 1, deletedAt: nil)
        let trash = BackupCard(id: UUID(), deckID: deck.id, question: "trash", answer: "x", createdAt: time, updatedAt: nil,
                               reading: nil, example: nil, tags: nil, importance: nil, sortOrder: nil, deletedAt: time)
        let entry = ReviewEntry(sessionID: UUID(), key: ReviewKey(cardID: trash.id, direction: .reverse), rating: .hard,
                                reviewedAt: time, dueAt: time.addingTimeInterval(86400), intervalDays: 1)
        let archive = BackupArchive(exportedAt: time, decks: [deck], cards: [card, trash], ratings: [entry])
        XCTAssertEqual(try JSONDecoder().decode(BackupArchive.self, from: archive.json()), archive)
        let rows = try CSVParser.parse(archive.csv())
        XCTAssertEqual(rows.count, 2)
        XCTAssertEqual(rows[1].cells[0], "'=1+1")
        XCTAssertEqual(rows[1].cells[1], card.answer)
        XCTAssertEqual(rows[1].cells[5], deck.name)
        XCTAssertEqual(try CSVParser.parse(archive.csv(deckID: UUID())).count, 1)
        let invalid = BackupArchive(exportedAt: time, decks: [deck], cards: [card, card], ratings: [])
        XCTAssertThrowsError(try invalid.json())
    }
}
