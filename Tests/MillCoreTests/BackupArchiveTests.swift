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

    func testRestoreDispositionTracksConflictAndBlockedDescendantsByRecordType() throws {
        let time = Date(timeIntervalSince1970: 1700000000)
        let a = BackupDeck(id: UUID(), name: "A", createdAt: time, colorName: nil, iconName: nil)
        let changedA = BackupDeck(id: a.id, name: "Changed A", createdAt: time, colorName: nil, iconName: nil)
        let b = BackupDeck(id: UUID(), name: "B", createdAt: time, colorName: nil, iconName: nil)
        let c = BackupDeck(id: UUID(), name: "C", createdAt: time, colorName: nil, iconName: nil)
        func card(_ deck: UUID) -> BackupCard {
            BackupCard(id: UUID(), deckID: deck, question: "Q", answer: "A", createdAt: time,
                       updatedAt: nil, reading: nil, example: nil, tags: nil, importance: nil, sortOrder: nil, deletedAt: nil)
        }
        let blocked = card(a.id), identical = card(b.id), added = card(c.id)
        func rating(_ card: UUID) -> ReviewEntry {
            ReviewEntry(sessionID: UUID(), key: ReviewKey(cardID: card, direction: .forward), rating: .correct,
                        reviewedAt: time, dueAt: time.addingTimeInterval(86400), intervalDays: 1)
        }
        let blockedRating = rating(blocked.id), identicalRating = rating(identical.id), addedRating = rating(added.id)
        let source = BackupArchive(exportedAt: time, decks: [a, b, c], cards: [blocked, identical, added],
                                   ratings: [blockedRating, identicalRating, addedRating])
        let current = BackupArchive(exportedAt: time, decks: [changedA, b], cards: [identical], ratings: [identicalRating])
        let plan = try BackupRestore.plan(source: source, current: current)
        XCTAssertEqual(plan.decks, [c])
        XCTAssertEqual(plan.cards, [added])
        XCTAssertEqual(plan.ratings, [addedRating])
        XCTAssertEqual(plan.deckDisposition.conflictIDs, [a.id])
        XCTAssertEqual(plan.cardDisposition.blockedIDs, [blocked.id])
        XCTAssertEqual(plan.ratingDisposition.blockedIDs, [blockedRating.id])
        XCTAssertEqual(plan.deckDisposition.identicalIDs, [b.id])
        XCTAssertEqual(plan.cardDisposition.identicalIDs, [identical.id])
        XCTAssertEqual(plan.ratingDisposition.identicalIDs, [identicalRating.id])
        XCTAssertEqual(plan.additions, 3)
        XCTAssertEqual(plan.identical, 3)
        XCTAssertEqual(plan.conflicts, 1)
        XCTAssertEqual(plan.blocked, 2)
        XCTAssertEqual(plan.additions + plan.identical + plan.conflicts + plan.blocked,
                       source.decks.count + source.cards.count + source.ratings.count)
    }

}
