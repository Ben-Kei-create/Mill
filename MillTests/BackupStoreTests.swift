import XCTest
import SwiftData
import MillCore
@testable import Mill

@MainActor
final class BackupStoreTests: XCTestCase {
    private func container() throws -> ModelContainer {
        try ModelContainer(for: Word.self, Deck.self, ReviewLog.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    }

    func testRestoreIntoNewStorePreservesDataAndIsIdempotent() throws {
        let original = try container()
        let source = original.mainContext
        let a = Deck(name: "A"), b = Deck(name: "B")
        source.insert(a); source.insert(b)
        let first = Word(question: "=1+1", answer: "2", deckID: a.id, sortOrder: 3, reading: "読み", example: "例", tags: "数", importance: 2)
        let second = Word(question: "=1+1", answer: "別", deckID: b.id, sortOrder: 1)
        second.deletedAt = Date()
        source.insert(first); source.insert(second)
        let rating = ReviewEngine.rate(key: ReviewKey(cardID: try XCTUnwrap(second.stableID), direction: .reverse),
                                       sessionID: UUID(), rating: .hard, history: [], now: Date(), calendar: .current)
        source.insert(ReviewLog(rating))
        try source.save()
        let exported = try BackupStore.snapshot(source)
        let archive = try BackupRestore.decode(exported.json())
        let restored = try container()
        let target = restored.mainContext
        let plan = try BackupStore.plan(archive, context: target)
        XCTAssertEqual(plan.additions, 5)
        XCTAssertTrue(try BackupStore.apply(archive, reviewedPlan: plan, context: target))
        let result = try BackupStore.snapshot(target)
        XCTAssertEqual(result.decks, exported.decks)
        XCTAssertEqual(result.cards, exported.cards)
        XCTAssertEqual(result.ratings, exported.ratings)
        let next = try BackupStore.plan(archive, context: target)
        XCTAssertEqual(next.additions, 0)
        XCTAssertEqual(next.identical, 5)
        XCTAssertTrue(try BackupStore.apply(archive, reviewedPlan: next, context: target))
        XCTAssertEqual(try target.fetchCount(FetchDescriptor<Word>()), 2)
    }

    func testStalePlanDoesNotMutateAndConflictBlocksDescendants() throws {
        let target = try container()
        let context = target.mainContext
        let deck = BackupDeck(id: UUID(), name: "Source", createdAt: Date(), colorName: nil, iconName: nil)
        let card = BackupCard(id: UUID(), deckID: deck.id, question: "Q", answer: "A", createdAt: Date(),
                              updatedAt: nil, reading: nil, example: nil, tags: nil, importance: 0, sortOrder: 0, deletedAt: nil)
        let archive = BackupArchive(exportedAt: Date(), decks: [deck], cards: [card], ratings: [])
        let before = try BackupStore.plan(archive, context: context)
        let existing = Deck(name: "Keep this", id: deck.id)
        context.insert(existing)
        try context.save()
        XCTAssertFalse(try BackupStore.apply(archive, reviewedPlan: before, context: context))
        let revised = try BackupStore.plan(archive, context: context)
        XCTAssertEqual(revised.conflicts, 1)
        XCTAssertEqual(revised.blocked, 1)
        XCTAssertEqual(revised.additions, 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Word>()), 0)
        XCTAssertEqual(existing.name, "Keep this")
    }
}
