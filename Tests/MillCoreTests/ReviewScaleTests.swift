import XCTest
@testable import MillCore

final class ReviewScaleTests: XCTestCase {
    func testIndexMatchesIndividualLookupWithEqualTimestampAndMixedDirections() {
        let card = UUID()
        let session = UUID()
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let forward = ReviewKey(cardID: card, direction: .forward)
        let reverse = ReviewKey(cardID: card, direction: .reverse)
        let entries = [
            ReviewEntry(id: UUID(uuidString: "00000000-0000-0000-0000-000000000002")!, sessionID: session, key: forward, rating: .again, reviewedAt: date, dueAt: date, intervalDays: 0),
            ReviewEntry(id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!, sessionID: session, key: forward, rating: .hard, reviewedAt: date, dueAt: date, intervalDays: 1),
            ReviewEntry(sessionID: session, key: reverse, rating: .correct, reviewedAt: date, dueAt: date, intervalDays: 7)
        ]
        let index = ReviewEngine.latestByKey(entries)
        XCTAssertEqual(index[forward], ReviewEngine.latest(entries, for: forward))
        XCTAssertEqual(index[reverse], ReviewEngine.latest(entries, for: reverse))
        XCTAssertEqual(index, ReviewEngine.latestByKey(Array(entries.reversed())))
    }

    func testPlanAndIndexAtOneHundredThousandReviews() {
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let session = UUID()
        let ids = (0..<1_000).map { _ in UUID() }
        let candidates = ids.map { ReviewCandidate(id: $0, importance: 0) }
        let history = (0..<100).flatMap { day in
            ids.enumerated().map { i, card in
                let timestamp = date.addingTimeInterval(Double(day - 100) * 86400)
                let direction: ReviewDirection = day.isMultiple(of: 2) ? .forward : .reverse
                let due = day == 98 && i < 10 ? date.addingTimeInterval(-60) : date.addingTimeInterval(86400)
                return ReviewEntry(sessionID: session, key: .init(cardID: card, direction: direction), rating: .correct,
                                   reviewedAt: timestamp, dueAt: due, intervalDays: 7)
            }
        }
        XCTAssertEqual(history.count, 100_000)
        let expected = ids.prefix(10).sorted { $0.uuidString < $1.uuidString }
        measure {
            let index = ReviewEngine.latestByKey(history)
            XCTAssertEqual(index.count, 2_000)
            let plan = ReviewEngine.plan(candidates: candidates, direction: .forward, history: history,
                                         now: date, calendar: .current, dailyNewLimit: 10)
            XCTAssertEqual(plan, expected)
            XCTAssertEqual(ReviewStatistics.dueCount(cardIDs: Set(ids), entries: history, now: date), 10)
        }
    }
}
