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
    func testCalendarDayAcrossDSTAndTimezoneChange() throws {
        var local = Calendar(identifier: .gregorian)
        local.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        let before = try XCTUnwrap(local.date(from: .init(year: 2026, month: 3, day: 7, hour: 12)))
        let key = ReviewKey(cardID: card, direction: .forward)
        let rated = ReviewEngine.rate(key: key, sessionID: sessionID, rating: .correct, history: [], now: before, calendar: local)
        XCTAssertEqual(local.component(.hour, from: rated.dueAt), 12)
        XCTAssertEqual(rated.dueAt.timeIntervalSince(before), 23 * 3600)
        // The local day boundary changes daily count; switching calendar does not change stored dueAt.
        let next = before.addingTimeInterval(12 * 3600)
        XCTAssertFalse(local.isDate(before, inSameDayAs: next))
        XCTAssertEqual(ReviewEngine.newCountToday(history: [rated], now: next, calendar: local), 0)
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let utcBefore = try XCTUnwrap(utc.date(from: .init(year: 2026, month: 3, day: 7, hour: 20)))
        XCTAssertEqual(before, utcBefore)
        XCTAssertEqual(ReviewEngine.plan(candidates: [.init(id: card, importance: 0)], direction: .forward,
                                         history: [rated], now: rated.dueAt.addingTimeInterval(-1), calendar: utc, dailyNewLimit: 0), [])
        XCTAssertEqual(ReviewEngine.plan(candidates: [.init(id: card, importance: 0)], direction: .forward,
                                         history: [rated], now: rated.dueAt, calendar: utc, dailyNewLimit: 0), [card])
    }
}
