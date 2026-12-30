import XCTest
@testable import MillCore

final class ReviewStatisticsTests: XCTestCase {
    private var calendar: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(secondsFromGMT: 0)!; return c }
    private let midnight = Date(timeIntervalSince1970: 1_767_225_600) // 2026-01-01 UTC
    func testStreakAndPeriodAndDailyRates() {
        let key = ReviewKey(cardID: UUID(), direction: .forward), session = UUID()
        let early = ReviewEngine.rate(key: key, sessionID: session, rating: .again, history: [], now: midnight.addingTimeInterval(-3600), calendar: calendar)
        let correct = ReviewEngine.rate(key: key, sessionID: session, rating: .correct, history: [early], now: midnight.addingTimeInterval(60), calendar: calendar)
        let now = midnight.addingTimeInterval(120)
        XCTAssertEqual(ReviewStatistics.streak([early, correct], now: now, calendar: calendar), 2)
        XCTAssertEqual(ReviewStatistics.days([early, correct], period: .week, now: now, calendar: calendar).first?.correctRate, 1)
        XCTAssertEqual(ReviewStatistics.misses([early, correct], activeIDs: [key.cardID]).first?.count, 1)
        XCTAssertEqual(ReviewStatistics.weakKeys([early, correct], direction: .forward), [])
        XCTAssertNil(ReviewStatistics.corrected(early, rating: .correct, history: [early, correct], calendar: calendar))
        let adjusted = ReviewStatistics.corrected(correct, rating: .again, history: [early, correct], calendar: calendar)
        XCTAssertEqual(adjusted?.id, correct.id)
        XCTAssertEqual(adjusted?.reviewedAt, correct.reviewedAt)
        XCTAssertEqual(adjusted?.intervalDays, 0)
        XCTAssertEqual(adjusted?.rating, .again)
    }
    func testForegroundLedgerSplitsMidnightAndRoundTrips() throws {
        var ledger = StudyTimeLedger()
        ledger.add(from: midnight.addingTimeInterval(-30), to: midnight.addingTimeInterval(90), calendar: calendar)
        XCTAssertEqual(ledger.recentSeconds(days: 1, now: midnight.addingTimeInterval(100), calendar: calendar), 90)
        XCTAssertEqual(ledger.recentSeconds(days: 7, now: midnight.addingTimeInterval(100), calendar: calendar), 120)
        XCTAssertEqual(try JSONDecoder().decode(StudyTimeLedger.self, from: JSONEncoder().encode(ledger)), ledger)
    }
}
