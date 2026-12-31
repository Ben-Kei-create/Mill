import XCTest

final class MillUITests: XCTestCase {
    func testEnglishHomeAndReviewLabels() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        let add = app.buttons["addFirstCard"]
        XCTAssertTrue(add.waitForExistence(timeout: 10))
        XCTAssertEqual(add.label, "Add a card")
        XCTAssertTrue(app.buttons["reviewHome"].exists)
        XCTAssertEqual(app.buttons["reviewHome"].label, "Today's review")
        app.buttons["progressHome"].tap()
        XCTAssertTrue(app.navigationBars["Study history"].waitForExistence(timeout: 5))
        let heading = app.descendants(matching: .any)["progressTodayHeading"].firstMatch
        XCTAssertTrue(heading.waitForExistence(timeout: 5))
        XCTAssertEqual(heading.label.lowercased(), "learning today")
        let count = app.descendants(matching: .any)["progressCompletedCount"].firstMatch
        XCTAssertTrue(count.waitForExistence(timeout: 5))
        XCTAssertTrue(count.label.contains("Answers completed") || count.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Answers completed")).firstMatch.exists, count.debugDescription)
        app.navigationBars["Study history"].buttons.firstMatch.tap()
        app.buttons["reviewHome"].tap()
        XCTAssertTrue(app.buttons["startReview"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["startReview"].label, "Start review")
    }

    func testResetRequiresTwoConfirmationsAndCancelPreservesFixture() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        XCTAssertTrue(app.buttons["addFirstCard"].waitForExistence(timeout: 10))
        app.buttons["addFirstCard"].tap()
        let question = app.descendants(matching: .any)["newQuestion"].firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        question.tap(); question.typeText("Reset fixture")
        let answer = app.descendants(matching: .any)["newAnswer"].firstMatch
        answer.tap(); answer.typeText("Keep until explicitly confirmed")
        app.buttons["saveCard"].tap()
        XCTAssertTrue(app.staticTexts["Reset fixture"].waitForExistence(timeout: 5))
        app.buttons["Close"].tap()
        app.buttons["dataExport"].tap()
        let link = app.descendants(matching: .any)["learningReset"].firstMatch
        for _ in 0..<5 where !link.isHittable { app.swipeUp() }
        XCTAssertTrue(link.isHittable, link.debugDescription)
        link.tap()
        let review = app.buttons["resetFinalReview"]
        for _ in 0..<5 where !review.isHittable { app.swipeUp() }
        XCTAssertTrue(review.exists)
        XCTAssertFalse(review.isEnabled)
        let acknowledgement = app.buttons["resetAcknowledgement"]
        XCTAssertTrue(acknowledgement.waitForExistence(timeout: 5))
        XCTAssertTrue(acknowledgement.isHittable)
        acknowledgement.tap()
        let enabled = NSPredicate(format: "enabled == true")
        XCTAssertTrue(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: enabled, object: review)], timeout: 5) == .completed)
        XCTAssertEqual(acknowledgement.value as? String, "Acknowledged")
        review.tap()
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        XCTAssertTrue(alert.buttons["Erase"].exists)
        alert.buttons["Cancel"].tap()
        XCTAssertFalse(review.isEnabled)
        XCTAssertEqual(acknowledgement.value as? String, "Not acknowledged")
        app.navigationBars["Erase learning data"].buttons.firstMatch.tap()
        app.buttons["Close"].tap()
        XCTAssertTrue(app.staticTexts["cardQuestion"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["cardQuestion"].label, "Reset fixture")
    }

    func testCreateRevealAndCycleCard() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"]
        app.launch()
        XCTAssertTrue(app.buttons["addFirstCard"].waitForExistence(timeout: 10))
        app.buttons["addFirstCard"].tap()
        let question = app.descendants(matching: .any)["newQuestion"].firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        question.tap()
        question.typeText("Capital?")
        let answer = app.descendants(matching: .any)["newAnswer"].firstMatch
        answer.tap()
        answer.typeText("Tokyo")
        app.buttons["saveCard"].tap()
        XCTAssertTrue(app.staticTexts["Capital?"].waitForExistence(timeout: 5))
        app.buttons["閉じる"].tap()
        XCTAssertTrue(app.staticTexts["cardQuestion"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["cardAnswer"].exists)
        app.buttons["revealAnswer"].tap()
        XCTAssertTrue(app.staticTexts["cardAnswer"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["cardAnswer"].label, "Tokyo")
        app.buttons["nextCard"].tap()
        XCTAssertTrue(app.buttons["revealAnswer"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["cardAnswer"].exists)
    }

    func testDeleteCurrentCardReturnsToEmptyState() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"]
        app.launch()
        app.buttons["addFirstCard"].tap()
        let question = app.descendants(matching: .any)["newQuestion"].firstMatch
        question.tap()
        question.typeText("Q")
        let answer = app.descendants(matching: .any)["newAnswer"].firstMatch
        answer.tap()
        answer.typeText("A")
        app.buttons["saveCard"].tap()
        let row = app.buttons["manageCardRow"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.swipeLeft()
        // The system delete control is localized; its identifier or visible text may differ.
        let delete = app.buttons.matching(NSPredicate(format: "label IN %@", ["Delete", "削除"])).firstMatch
        XCTAssertTrue(delete.waitForExistence(timeout: 5))
        delete.tap()
        app.buttons["閉じる"].tap()
        XCTAssertTrue(app.buttons["addFirstCard"].waitForExistence(timeout: 5))
    }
    func testReviewRequiresRevealThenRecordsRating() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"]
        app.launch()
        XCTAssertTrue(app.buttons["addFirstCard"].waitForExistence(timeout: 10))
        app.buttons["addFirstCard"].tap()
        let question = app.descendants(matching: .any)["newQuestion"].firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        question.tap(); question.typeText("Q")
        let answer = app.descendants(matching: .any)["newAnswer"].firstMatch
        answer.tap(); answer.typeText("A")
        app.buttons["saveCard"].tap()
        XCTAssertTrue(app.staticTexts["Q"].waitForExistence(timeout: 5))
        app.buttons["閉じる"].tap()
        app.buttons["reviewHome"].tap()
        let start = app.buttons["startReview"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        start.tap()
        let correct = app.buttons["reviewRate_correct"]
        XCTAssertFalse(correct.exists)
        XCTAssertFalse(app.staticTexts["reviewBack"].exists)
        let speak = app.buttons["reviewSpeak"]
        XCTAssertTrue(speak.exists)
        XCTAssertEqual(speak.label, "問題を読み上げる")
        app.buttons["reviewReveal"].tap()
        XCTAssertEqual(speak.label, "答えを読み上げる")
        XCTAssertTrue(correct.waitForExistence(timeout: 5))
        correct.tap()
        XCTAssertTrue(app.staticTexts["セッション完了"].waitForExistence(timeout: 5))
        let undo = app.buttons["undoReview"]
        XCTAssertTrue(undo.waitForExistence(timeout: 5))
        undo.tap()
        XCTAssertTrue(app.buttons["reviewReveal"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["reviewBack"].exists)
        XCTAssertFalse(undo.exists)
        app.buttons["reviewReveal"].tap()
        XCTAssertTrue(correct.waitForExistence(timeout: 5))
        correct.tap()
        XCTAssertTrue(app.staticTexts["セッション完了"].waitForExistence(timeout: 5))
        app.buttons["復習の設定に戻る"].tap()
        XCTAssertFalse(start.isEnabled)
    }
}
