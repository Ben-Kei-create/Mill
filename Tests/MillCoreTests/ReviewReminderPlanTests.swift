import XCTest
@testable import MillCore

final class ReviewReminderPlanTests: XCTestCase {
    func testValidationAndCalendarComponents() throws {
        XCTAssertNil(ReviewReminderPlan(hour: 24, minute: 0, deckID: nil))
        XCTAssertNil(ReviewReminderPlan(hour: 0, minute: -1, deckID: nil))
        let id = UUID()
        let plan = try XCTUnwrap(ReviewReminderPlan(hour: 19, minute: 30, deckID: id))
        XCTAssertEqual(plan.dateComponents.hour, 19)
        XCTAssertEqual(plan.dateComponents.minute, 30)
        XCTAssertNil(plan.dateComponents.timeZone)
        XCTAssertEqual(plan.route, id.uuidString)
        XCTAssertTrue(ReviewReminderPlan.validRoute(plan.route))
        XCTAssertFalse(ReviewReminderPlan.validRoute("unknown"))
        XCTAssertTrue(ReviewReminderPlan.validRoute("all"))
        XCTAssertNotEqual(ReviewReminderPlan.sessionStorageKey(plan.route), ReviewReminderPlan.sessionStorageKey("all"))
    }
}
