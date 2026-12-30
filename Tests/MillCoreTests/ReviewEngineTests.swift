import XCTest
@testable import MillCore

final class ReviewEngineTests: XCTestCase {
    private let card = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
    private let other = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!
    private let third = UUID(uuidString: "00000000-0000-0000-0000-000000000003")!
    private let sessionID = UUID(uuidString: "00000000-0000-0000-0000-000000000009")!
    private var calendar: Calendar {
        var result = Calendar(identifier: .gregorian)
        result.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        return result
    }
    private var now: Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: 30, hour: 23, minute: 55))! }

    func testCorrectHardAndRepeatedLapses() {
        let key = ReviewKey(cardID: card, direction: .forward)
        let initial = ReviewEngine.rate(key: key, sessionID: sessionID, rating: .correct, history: [], now: now, calendar: calendar)
        XCTAssertEqual(initial.intervalDays, 1)
        XCTAssertEqual(initial.dueAt, calendar.date(byAdding: .day, value: 1, to: now))
        let next = ReviewEngine.rate(key: key, sessionID: sessionID, rating: .correct, history: [initial], now: initial.dueAt, calendar: calendar)
        XCTAssertEqual(next.intervalDays, 2)
        let hard = ReviewEngine.rate(key: key, sessionID: sessionID, rating: .hard, history: [initial, next], now: next.dueAt, calendar: calendar)
        XCTAssertEqual(hard.intervalDays, 1)
        let lapse = ReviewEngine.rate(key: key, sessionID: sessionID, rating: .again, history: [], now: now, calendar: calendar)
        XCTAssertEqual(lapse.dueAt.timeIntervalSince(now), 600)
        let secondTime = now.addingTimeInterval(60)
        let secondLapse = ReviewEngine.rate(key: key, sessionID: sessionID, rating: .again, history: [lapse], now: secondTime, calendar: calendar)
        XCTAssertEqual(secondLapse.dueAt.timeIntervalSince(secondTime), 180)
        let tomorrow = now.addingTimeInterval(600)
        let nextDay = ReviewEngine.rate(key: key, sessionID: sessionID, rating: .again, history: [lapse], now: tomorrow, calendar: calendar)
        XCTAssertEqual(nextDay.dueAt.timeIntervalSince(tomorrow), 600)
    }

    func testDueCardsPriorityAndDayBoundaryForNewLimit() {
        let key = ReviewKey(cardID: card, direction: .forward)
        let lapse = ReviewEngine.rate(key: key, sessionID: sessionID, rating: .again, history: [], now: now, calendar: calendar)
        let candidates = [ReviewCandidate(id: third, importance: 0), ReviewCandidate(id: other, importance: 1), ReviewCandidate(id: card, importance: 0)]
        XCTAssertEqual(ReviewEngine.plan(candidates: candidates, direction: .forward, history: [lapse], now: now, calendar: calendar, dailyNewLimit: 1), [])
        let tomorrow = now.addingTimeInterval(600)
        XCTAssertEqual(ReviewEngine.plan(candidates: candidates, direction: .forward, history: [lapse], now: tomorrow, calendar: calendar, dailyNewLimit: 1), [card, other])
        XCTAssertEqual(ReviewEngine.plan(candidates: candidates.reversed().map { $0 }, direction: .forward, history: [lapse], now: tomorrow, calendar: calendar, dailyNewLimit: 1), [card, other])
        XCTAssertEqual(ReviewEngine.plan(candidates: candidates, direction: .forward, history: [lapse], now: tomorrow, calendar: calendar, dailyNewLimit: 0), [card])
        XCTAssertEqual(ReviewEngine.plan(candidates: candidates, direction: .reverse, history: [lapse], now: tomorrow, calendar: calendar, dailyNewLimit: 1), [other])
    }

    func testDirectionAndResumeUseCommittedHistory() throws {
        let planned = ReviewSession(id: sessionID, direction: .forward, cardIDs: [card, other, third])
        let restored = try JSONDecoder().decode(ReviewSession.self, from: JSONEncoder().encode(planned))
        XCTAssertEqual(restored, planned)
        let key = ReviewKey(cardID: card, direction: .forward)
        let entry = ReviewEngine.rate(key: key, sessionID: sessionID, rating: .correct, history: [], now: now, calendar: calendar)
        XCTAssertEqual(restored.pending(availableIDs: [card, other], history: [entry]), [other])
        XCTAssertEqual(ReviewEngine.state(entry), .learning)
        XCTAssertEqual(ReviewEngine.state(ReviewEngine.latest([entry], for: ReviewKey(cardID: card, direction: .reverse))), .new)
        XCTAssertEqual(ReviewEngine.newCountToday(history: [entry], now: now, calendar: calendar), 1)
        XCTAssertEqual(ReviewEngine.newCountToday(history: [entry], now: now.addingTimeInterval(600), calendar: calendar), 0)
    }
    func testPlanningEstimateHasNoMinimumForEmptySession() {
        XCTAssertEqual(ReviewEngine.estimatedMinutes(cardCount: 0), 0)
        XCTAssertEqual(ReviewEngine.estimatedMinutes(cardCount: 1), 1)
        XCTAssertEqual(ReviewEngine.estimatedMinutes(cardCount: 4), 1)
        XCTAssertEqual(ReviewEngine.estimatedMinutes(cardCount: 5), 2)
        XCTAssertEqual(ReviewEngine.estimatedMinutes(cardCount: 20), 5)
    }
}
