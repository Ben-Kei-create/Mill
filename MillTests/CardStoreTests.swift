import XCTest
import SwiftData
import MillCore
@testable import Mill

@MainActor
final class CardStoreTests: XCTestCase {
    private func memoryStore() throws -> ModelContainer {
        try ModelContainer(for: Word.self, Deck.self, ReviewLog.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    }

    func testPrepareBackfillsLegacyShapeWithoutErasingContent() throws {
        let container = try memoryStore()
        let context = container.mainContext
        let first = Word(question: "既存の質問", answer: "既存の答え")
        first.stableID = nil
        first.deckID = nil
        first.updatedAt = nil
        first.importance = nil
        first.sortOrder = nil
        let originalDate = first.createdAt
        let second = Word(question: "別の質問", answer: "別の答え")
        second.stableID = nil
        second.deckID = nil
        context.insert(first)
        context.insert(second)
        try context.save()

        try CardStore.prepare(context)
        let decks = try context.fetch(FetchDescriptor<Deck>())
        XCTAssertEqual(decks.count, 1)
        XCTAssertEqual(first.question, "既存の質問")
        XCTAssertEqual(first.answer, "既存の答え")
        XCTAssertEqual(first.createdAt, originalDate)
        XCTAssertEqual(first.deckID, decks.first?.id)
        XCTAssertNotNil(first.stableID)
        XCTAssertNotNil(second.stableID)
        XCTAssertNotEqual(first.stableID, second.stableID)
        XCTAssertNotNil(first.sortOrder)

        let id = first.stableID
        try CardStore.prepare(context)
        XCTAssertEqual(first.stableID, id)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Deck>()), 1)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Word>()), 2)
    }

    func testDuplicateDetectionIsScopedToDeckAndIgnoresTrashAndSelf() throws {
        let container = try memoryStore()
        let context = container.mainContext
        let a = Deck(name: "A")
        let b = Deck(name: "B")
        context.insert(a)
        context.insert(b)
        let first = Word(question: " ＡＢＣ ", answer: "a", deckID: a.id, sortOrder: 1)
        let second = Word(question: "abc", answer: "b", deckID: b.id, sortOrder: 1)
        context.insert(first)
        context.insert(second)
        try context.save()
        XCTAssertEqual(CardStore.duplicate(question: "abc", deckID: a.id, in: [first, second])?.stableID, first.stableID)
        XCTAssertNil(CardStore.duplicate(question: "abc", deckID: a.id, in: [first, second], except: first.persistentModelID))
        first.deletedAt = Date()
        XCTAssertNil(CardStore.duplicate(question: "abc", deckID: a.id, in: [first, second]))
        XCTAssertEqual(CardStore.duplicate(question: "ABC", deckID: b.id, in: [first, second])?.stableID, second.stableID)
    }

    func testRepairDuplicateStableIDs() throws {
        let container = try memoryStore()
        let context = container.mainContext
        let a = Word(question: "a", answer: "A")
        let b = Word(question: "b", answer: "B")
        b.stableID = a.stableID
        context.insert(a)
        context.insert(b)
        try CardStore.prepare(context)
        XCTAssertNotNil(a.stableID)
        XCTAssertNotNil(b.stableID)
        XCTAssertNotEqual(a.stableID, b.stableID)
    }
    func testReviewLogRoundTripAndTrashKeepsHistory() throws {
        let container = try memoryStore()
        let context = container.mainContext
        let card = Word(question: "Q", answer: "A")
        context.insert(card)
        let key = ReviewKey(cardID: try XCTUnwrap(card.stableID), direction: .reverse)
        let entry = ReviewEngine.rate(key: key, sessionID: UUID(), rating: .hard, history: [], now: Date(timeIntervalSince1970: 1_800_000_000), calendar: Calendar(identifier: .gregorian))
        context.insert(ReviewLog(entry))
        try context.save()
        card.deletedAt = Date()
        try context.save()
        XCTAssertEqual(try context.fetch(FetchDescriptor<ReviewLog>()).compactMap(\.entry), [entry])
        XCTAssertEqual(card.stableID, key.cardID)
    }
    func testBatchMovePreservesStableIDsOrderAndHistory() throws {
        let container = try memoryStore()
        let context = container.mainContext
        let a = Deck(name: "A"), b = Deck(name: "B")
        context.insert(a); context.insert(b)
        let first = Word(question: "same", answer: "1", deckID: a.id, sortOrder: 1)
        let second = Word(question: "Q", answer: "2", deckID: a.id, sortOrder: 2)
        let existing = Word(question: "same", answer: "target", deckID: b.id, sortOrder: 5)
        for card in [first, second, existing] { context.insert(card) }
        let stable = try XCTUnwrap(first.stableID)
        let history = ReviewEngine.rate(key: ReviewKey(cardID: stable, direction: .forward), sessionID: UUID(), rating: .correct,
                                        history: [], now: Date(timeIntervalSince1970: 1_800_000_000), calendar: Calendar(identifier: .gregorian))
        context.insert(ReviewLog(history))
        try context.save()
        try CardStore.move([first, second], to: b.id, allWords: [first, second, existing], context: context)
        XCTAssertEqual(first.stableID, stable)
        XCTAssertEqual(first.deckID, b.id)
        XCTAssertEqual(first.answer, "1")
        XCTAssertEqual(existing.answer, "target")
        XCTAssertEqual(CardStore.ordered([existing, first, second]).map(\.question), ["Q", "same", "same"])
        XCTAssertEqual(try context.fetch(FetchDescriptor<ReviewLog>()).compactMap(\.entry), [history])
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Word>()), 3)
    }
    func testOnlyEmptyNonLastDeckCanBeDeletedWithoutDanglingCards() throws {
        let container = try memoryStore()
        let context = container.mainContext
        let active = Deck(name: "Active"), trashed = Deck(name: "Trash"), empty = Deck(name: "Empty")
        let activeID = active.id, trashedID = trashed.id, emptyID = empty.id
        for deck in [active, trashed, empty] { context.insert(deck) }
        let card = Word(question: "A", answer: "B", deckID: activeID)
        let trash = Word(question: "T", answer: "T", deckID: trashedID)
        trash.deletedAt = Date()
        context.insert(card); context.insert(trash)
        let key = ReviewKey(cardID: try XCTUnwrap(trash.stableID), direction: .forward)
        let entry = ReviewEngine.rate(key: key, sessionID: UUID(), rating: .correct, history: [], now: .now, calendar: .current)
        context.insert(ReviewLog(entry))
        try context.save()
        XCTAssertFalse(try CardStore.deleteEmptyDeck(id: activeID, context: context))
        XCTAssertFalse(try CardStore.deleteEmptyDeck(id: trashedID, context: context))
        XCTAssertTrue(try CardStore.deleteEmptyDeck(id: emptyID, context: context))
        XCTAssertFalse(try CardStore.deleteEmptyDeck(id: emptyID, context: context))
        let deckIDs = Set(try context.fetch(FetchDescriptor<Deck>()).map(\.id))
        let cards = try context.fetch(FetchDescriptor<Word>())
        XCTAssertEqual(deckIDs, [activeID, trashedID])
        XCTAssertTrue(cards.allSatisfy { $0.deckID.map(deckIDs.contains) == true })
        XCTAssertEqual(try context.fetch(FetchDescriptor<ReviewLog>()).compactMap(\.entry), [entry])
        XCTAssertNotNil(trash.deletedAt)
    }

    func testLastDeckAndUnsavedChangesAreProtected() throws {
        let container = try memoryStore()
        let context = container.mainContext
        let one = Deck(name: "One")
        context.insert(one); try context.save()
        XCTAssertFalse(try CardStore.deleteEmptyDeck(id: one.id, context: context))
        let two = Deck(name: "Two")
        context.insert(two); try context.save()
        one.name = "Unsaved"
        XCTAssertFalse(try CardStore.deleteEmptyDeck(id: two.id, context: context))
        XCTAssertTrue(context.hasChanges)
        context.rollback()
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Deck>()), 2)
    }
}
