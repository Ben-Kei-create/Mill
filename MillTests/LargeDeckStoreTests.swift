import Foundation
import SwiftData
import XCTest
@testable import Mill

@MainActor
final class LargeDeckStoreTests: XCTestCase {
    func testReopenThousandCardsAndPrepareFirstCard() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("fixture.store")
        let config = ModelConfiguration(url: url, cloudKitDatabase: .none)
        func seed() throws -> UUID {
            let container = try ModelContainer(for: Word.self, Deck.self, ReviewLog.self, configurations: config)
            let context = container.mainContext
            let deck = Deck(name: "fixture")
            context.insert(deck)
            var lastID: UUID?
            for i in 0..<1_000 {
                let card = Word(question: "Fixture \(i)", answer: "Answer \(i)", deckID: deck.id, sortOrder: i)
                context.insert(card); lastID = card.stableID
            }
            try context.save()
            return try XCTUnwrap(lastID)
        }
        let expected = try seed()
        // Observe reopen through model preparation and the same card ordering as home.
        // A simulator measurement is not a physical-device startup guarantee.
        let start = Date()
        let reopened = try ModelContainer(for: Word.self, Deck.self, ReviewLog.self, configurations: config)
        let context = reopened.mainContext
        try CardStore.prepare(context)
        let cards = CardStore.ordered(try context.fetch(FetchDescriptor<Word>()).filter { $0.deletedAt == nil })
        let elapsed = Date().timeIntervalSince(start)
        XCTAssertEqual(cards.count, 1_000)
        XCTAssertEqual(cards.first?.stableID, expected)
        XCTAssertEqual(cards.first?.question, "Fixture 999")
        XCTAssertEqual(Set(cards.compactMap(\.stableID)).count, 1_000)
        // Synthetic counts and timing only, never card contents.
        print("Mill 1000-card disk reopen and first-card preparation: \(elapsed) seconds")
    }
}
