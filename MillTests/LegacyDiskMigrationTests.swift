import Foundation
import SwiftData
import XCTest
@testable import Mill

/// The legacy model is copied from main at 2cda5be (before additive fields).
/// Nesting keeps its Swift name separate while retaining entity name "Word".
private enum LegacyMillV1 {
    @Model
    final class Word {
        var question: String
        var answer: String
        var createdAt: Date

        init(question: String, answer: String) {
            self.question = question
            self.answer = answer
            self.createdAt = Date()
        }
    }
}

@MainActor
final class LegacyDiskMigrationTests: XCTestCase {
    func testOriginalThreeFieldStoreMigratesAndReopensWithoutLosingCards() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("mill-legacy-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("legacy.store")
        let config = ModelConfiguration(url: url, cloudKitDatabase: .none)
        let questions = ["  同じ問題\n", "  同じ問題\n", "🍎 Café"]
        let answers = ["答え A", "答え B", "e\u{301}"]
        let dates = (0..<questions.count).map { Date(timeIntervalSince1970: 1_700_000_000 + Double($0) * 60) }

        // Create a real SQLite-backed store with only the original model.
        // No current-schema objects or manually nulled fields are used.
        func seedLegacyStore() throws {
            let legacy = try ModelContainer(for: LegacyMillV1.Word.self, configurations: config)
            let context = legacy.mainContext
            for index in questions.indices {
                let word = LegacyMillV1.Word(question: questions[index], answer: answers[index])
                word.createdAt = dates[index]
                context.insert(word)
            }
            try context.save()
            XCTAssertEqual(try context.fetchCount(FetchDescriptor<LegacyMillV1.Word>()), questions.count)
        }
        try seedLegacyStore()
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))

        // Same current model set and implicit migration path as MillApp.
        // The fixture is isolated; never open or modify any user's data here.
        func upgradeAndRead() throws -> (UUID, [UUID]) {
            let current = try ModelContainer(for: Word.self, Deck.self, ReviewLog.self, configurations: config)
            let context = current.mainContext
            let migrated = try context.fetch(FetchDescriptor<Word>(sortBy: [SortDescriptor(\.createdAt)]))
            XCTAssertEqual(migrated.map(\.question), questions)
            XCTAssertEqual(migrated.map(\.answer), answers)
            XCTAssertEqual(migrated.map { Array($0.question.utf8) }, questions.map { Array($0.utf8) })
            XCTAssertEqual(migrated.map { Array($0.answer.utf8) }, answers.map { Array($0.utf8) })
            XCTAssertEqual(migrated.map(\.createdAt), dates)
            try CardStore.prepare(context)
            let decks = try context.fetch(FetchDescriptor<Deck>())
            XCTAssertEqual(decks.count, 1)
            let deckID = try XCTUnwrap(decks.first?.id)
            let rows = try context.fetch(FetchDescriptor<Word>(sortBy: [SortDescriptor(\.createdAt)]))
            let ids = try rows.map { try XCTUnwrap($0.stableID) }
            XCTAssertEqual(Set(ids).count, questions.count)
            XCTAssertTrue(rows.allSatisfy { $0.deckID == deckID && $0.deletedAt == nil && $0.importance == 0 })
            XCTAssertEqual(rows.map(\.updatedAt), dates.map { Optional($0) })
            XCTAssertEqual(rows.map(\.sortOrder), [0, 1, 2])
            XCTAssertEqual(CardStore.ordered(rows).map(\.answer), Array(answers.reversed()))
            XCTAssertEqual(try context.fetchCount(FetchDescriptor<ReviewLog>()), 0)
            return (deckID, ids)
        }

        let firstOpen = try upgradeAndRead()
        let secondOpen = try upgradeAndRead()
        XCTAssertEqual(firstOpen.0, secondOpen.0)
        XCTAssertEqual(firstOpen.1, secondOpen.1)
    }
}
