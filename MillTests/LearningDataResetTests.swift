import XCTest
import SwiftData
import MillCore
@testable import Mill

@MainActor
final class LearningDataResetTests: XCTestCase {
    func testFreshPreviewResetsOnlyLearningRowsAndLeavesEmptyDeck() throws {
        let container = try ModelContainer(for: Word.self, Deck.self, ReviewLog.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = container.mainContext
        let deck = Deck(name: "fixture")
        let word = Word(question: "Q", answer: "A", deckID: deck.id)
        let trash = Word(question: "Trash", answer: "B", deckID: deck.id)
        trash.deletedAt = .now
        let key = ReviewKey(cardID: try XCTUnwrap(word.stableID), direction: .forward)
        let entry = ReviewEngine.rate(key: key, sessionID: UUID(), rating: .correct, history: [],
            now: .now, calendar: .current)
        context.insert(deck); context.insert(word); context.insert(trash); context.insert(ReviewLog(entry))
        try context.save()
        let originalDeckID = deck.id
        let preview = try LearningDataReset.preview(context)
        XCTAssertEqual(preview.cardIDs.count, 2)
        XCTAssertEqual(preview.trashIDs.count, 1)
        XCTAssertEqual(preview.ratingIDs.count, 1)
        XCTAssertTrue(try LearningDataReset.apply(preview, context: context))
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Word>()), 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<ReviewLog>()), 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Deck>()), 1)
        XCTAssertNotEqual(try context.fetch(FetchDescriptor<Deck>()).first?.id, originalDeckID)
    }

    func testStalePreviewDoesNotDeleteEvenIfCountIsUnchanged() throws {
        let container = try ModelContainer(for: Word.self, Deck.self, ReviewLog.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = container.mainContext
        let deck = Deck(name: "fixture")
        let first = Word(question: "Q", answer: "A", deckID: deck.id)
        context.insert(deck); context.insert(first); try context.save()
        let preview = try LearningDataReset.preview(context)
        context.delete(first); context.insert(Word(question: "new", answer: "B", deckID: deck.id))
        try context.save()
        XCTAssertFalse(try LearningDataReset.apply(preview, context: context))
        XCTAssertEqual(try context.fetch(FetchDescriptor<Word>()).map(\.question), ["new"])
    }

    func testCleanupIsScopedToStudyPreferences() throws {
        let name = "Mill.reset-tests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        for key in ["review.studyTimes.v1", "review.session.v1", "review.session.reminder.v1.all",
                    "review.session.reminder.v1.\(UUID().uuidString)", "review.speech.speed", "unrelated"] {
            defaults.set("fixture", forKey: key)
        }
        LearningDataReset.clearStudyPreferences(defaults)
        XCTAssertFalse(defaults.dictionaryRepresentation().keys.contains { $0.hasPrefix("review.session.") })
        XCTAssertNil(defaults.object(forKey: "review.studyTimes.v1"))
        XCTAssertEqual(defaults.string(forKey: "review.speech.speed"), "fixture")
        XCTAssertEqual(defaults.string(forKey: "unrelated"), "fixture")
    }
}
