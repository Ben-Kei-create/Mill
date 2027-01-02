import XCTest

final class MillUITests: XCTestCase {
    func testEnglishSampleAndDuplicatePromptPreserveOriginalCard() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        continueAfterFailure = false
        let sample = app.buttons["addSampleCard"]
        XCTAssertTrue(sample.waitForExistence(timeout: 10))
        sample.tap()
        let question = app.staticTexts["cardQuestion"]
        XCTAssertTrue(question.waitForExistence(timeout: 10))
        XCTAssertEqual(question.label, "What is the capital of Japan?")
        app.buttons["revealAnswer"].tap()
        XCTAssertTrue(app.staticTexts["cardAnswer"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["cardAnswer"].label, "Tokyo")
        app.buttons["manageCards"].tap()
        let questionField = app.descendants(matching: .any)["newQuestion"].firstMatch
        let answerField = app.descendants(matching: .any)["newAnswer"].firstMatch
        XCTAssertTrue(questionField.waitForExistence(timeout: 5))
        questionField.tap()
        questionField.typeText("What is the capital of Japan?")
        answerField.tap()
        answerField.typeText("Do not replace")
        app.buttons["saveCard"].tap()
        let existing = app.staticTexts["Existing answer: Tokyo"]
        XCTAssertTrue(existing.waitForExistence(timeout: 10), "Duplicate explanation should use English and preserve the original answer")
        let capture = XCTAttachment(screenshot: app.screenshot())
        capture.name = "english-duplicate-prompt"
        capture.lifetime = .keepAlways
        self.add(capture)
        app.buttons["Cancel"].firstMatch.tap()
        app.buttons["Close"].tap()
        let discard = app.buttons["Discard changes"]
        XCTAssertTrue(discard.waitForExistence(timeout: 5))
        discard.tap()
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        if !app.staticTexts["cardAnswer"].exists { app.buttons["revealAnswer"].tap() }
        XCTAssertEqual(app.staticTexts["cardAnswer"].label, "Tokyo")
    }

    func testFirstRunAuthorsThreeCardsAndCompletesRealReview() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        continueAfterFailure = false
        let add = app.buttons["addFirstCard"]
        XCTAssertTrue(add.waitForExistence(timeout: 10))
        add.tap()
        let question = app.descendants(matching: .any)["newQuestion"].firstMatch
        let count = app.staticTexts["firstRunCardCount"]
        let review = app.descendants(matching: .any)["firstRunReview"].firstMatch
        let cards = ["Moon": "Satellite", "Sun": "Star", "Earth": "Planet"]
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        XCTAssertFalse(review.exists)
        func capture(_ name: String) {
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = name
            shot.lifetime = .keepAlways
            self.add(shot)
        }
        for (index, front) in ["Moon", "Sun", "Earth"].enumerated() {
            // SwiftUI Form lazily removes offscreen rows from the AX tree.
            // Resolve fresh after each save and use the user's scroll gesture
            // if the keyboard dismissal/layout has left the field offscreen.
            let question = app.descendants(matching: .any)["newQuestion"].firstMatch
            for _ in 0..<5 where !question.exists || !question.isHittable { app.swipeDown() }
            if !question.exists || !question.isHittable { capture("first-run-question-unreachable-\(index)") }
            XCTAssertTrue(question.exists && question.isHittable)
            XCTAssertTrue((question.value as? String ?? "").isEmpty || question.value as? String == "Question")
            question.tap()
            question.typeText(front)
            let answer = app.descendants(matching: .any)["newAnswer"].firstMatch
            XCTAssertTrue(answer.waitForExistence(timeout: 5))
            answer.tap()
            answer.typeText(try XCTUnwrap(cards[front]))
            app.buttons["saveCard"].tap()
            for _ in 0..<5 where !count.exists || !count.isHittable { app.swipeDown() }
            XCTAssertTrue(count.waitForExistence(timeout: 5))
            let updated = NSPredicate(format: "label == %@", "\(index + 1) / 3 cards created")
            XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: updated, object: count)], timeout: 8), .completed)
            capture("first-run-card-\(index+1)-saved")
        }
        for _ in 0..<5 where !review.isHittable { app.swipeUp() }
        XCTAssertTrue(review.isHittable && review.isEnabled)
        review.tap()
        let start = app.buttons["startReview"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        start.tap()
        var seen = Set<String>()
        for remaining in [3, 2, 1] {
            let front = app.staticTexts["reviewFront"]
            XCTAssertTrue(front.waitForExistence(timeout: 10))
            XCTAssertEqual(app.staticTexts["reviewRemaining"].label, "Remaining \(remaining) / 3")
            XCTAssertTrue(seen.insert(front.label).inserted)
            let expectedAnswer = try XCTUnwrap(cards[front.label])
            XCTAssertFalse(app.staticTexts["reviewBack"].exists)
            app.buttons["reviewReveal"].tap()
            let back = app.staticTexts["reviewBack"]
            XCTAssertTrue(back.waitForExistence(timeout: 5))
            XCTAssertEqual(back.label, expectedAnswer)
            let rate = app.buttons["reviewRate_correct"]
            for _ in 0..<5 where !rate.isHittable { app.swipeUp() }
            XCTAssertTrue(rate.isHittable)
            rate.tap()
        }
        XCTAssertEqual(seen, Set(cards.keys))
        XCTAssertTrue(app.staticTexts["Session complete"].waitForExistence(timeout: 10))
        capture("first-run-review-complete")
        // The ordinary review setup reflects actual ratings rather than a
        // wizard completion flag. All three are now scheduled for later.
        app.buttons["Back to review settings"].tap()
        XCTAssertFalse(start.isEnabled)
    }

    // Exercise accessibility5 in a fresh, in-memory DEBUG store. This
    // checks reachability, not an actual VoiceOver focus-order test.
    func testMaximumTextLongCardAndReviewActionsRemainReachable() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--max-text", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        continueAfterFailure = false

        func capture(_ name: String) {
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = name
            shot.lifetime = .keepAlways
            add(shot)
        }
        func tapReachable(_ item: XCUIElement, in scroll: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
            XCTAssertTrue(scroll.waitForExistence(timeout: 10), file: file, line: line)
            // Move towards the actual target, including after long content
            // expands when the answer is revealed.
            for _ in 0..<24 {
                if item.exists && item.isHittable { break }
                let towardBottom = item.exists ? item.frame.midY > scroll.frame.midY : true
                if towardBottom { scroll.swipeUp() } else { scroll.swipeDown() }
            }
            if !item.exists || !item.isHittable { capture("unreachable-max-text-control") }
            XCTAssertTrue(item.exists && item.isHittable && item.isEnabled, item.debugDescription, file: file, line: line)
            item.tap()
        }

        let home = app.scrollViews["accessibleHomeScroll"]
        XCTAssertTrue(home.waitForExistence(timeout: 20))
        let front = app.staticTexts["cardQuestion"]
        XCTAssertTrue(front.waitForExistence(timeout: 10))
        XCTAssertTrue(front.label.hasPrefix("Long question:"))
        XCTAssertFalse(app.staticTexts["cardAnswer"].exists)
        tapReachable(app.buttons["revealAnswer"], in: home)
        XCTAssertTrue(app.staticTexts["cardAnswer"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["cardAnswer"].label.hasPrefix("Long answer:"))
        capture("max-text-home-reveal")
        tapReachable(app.buttons["nextCard"], in: home)
        XCTAssertFalse(app.staticTexts["cardAnswer"].exists)
        tapReachable(app.buttons["reviewHome"], in: home)

        let review = app.scrollViews["reviewScroll"]
        tapReachable(app.buttons["startReview"], in: review)
        XCTAssertTrue(app.staticTexts["reviewFront"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["reviewFront"].label.hasPrefix("Long question:"))
        XCTAssertFalse(app.staticTexts["reviewBack"].exists)
        XCTAssertFalse(app.buttons["reviewRate_correct"].exists)
        tapReachable(app.buttons["reviewReveal"], in: review)
        XCTAssertTrue(app.staticTexts["reviewBack"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["reviewBack"].label.hasPrefix("Long answer:"))
        capture("max-text-review-reveal")
        tapReachable(app.buttons["reviewRate_correct"], in: review)
        XCTAssertTrue(app.buttons["undoReview"].waitForExistence(timeout: 10))
        capture("max-text-review-completed")
    }

    func testUnsavedCardSurvivesBackgroundAndCloseCancellation() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        let add = app.buttons["addFirstCard"]
        XCTAssertTrue(add.waitForExistence(timeout: 10))
        add.tap()
        let question = app.descendants(matching: .any)["newQuestion"].firstMatch
        let answer = app.descendants(matching: .any)["newAnswer"].firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        question.tap(); question.typeText("Draft question")
        answer.tap(); answer.typeText("Draft answer")
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(question.waitForExistence(timeout: 10))
        XCTAssertEqual(question.value as? String, "Draft question")
        XCTAssertEqual(answer.value as? String, "Draft answer")
        app.buttons["Close"].tap()
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        alert.buttons["Keep editing"].tap()
        XCTAssertEqual(question.value as? String, "Draft question")
        XCTAssertEqual(answer.value as? String, "Draft answer")
        app.buttons["saveCard"].tap()
        XCTAssertTrue(app.staticTexts["Draft question"].waitForExistence(timeout: 5))
        app.buttons["Close"].tap()
        XCTAssertTrue(app.staticTexts["cardQuestion"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["cardQuestion"].label, "Draft question")
    }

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

    func testLargeDeckShowsBoundedRowsAndFindsOffPageCard() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--large-fixture", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        let start = Date()
        app.launch()
        let card = app.staticTexts["cardQuestion"]
        XCTAssertTrue(card.waitForExistence(timeout: 20))
        XCTAssertEqual(card.label, "Fixture 999")
        print("Mill 1000-card in-memory seeded launch to first card: \(Date().timeIntervalSince(start)) seconds")
        app.buttons["manageCards"].tap()
        let more = app.buttons["manageShowMore"]
        for _ in 0..<8 where !more.isHittable { app.swipeUp() }
        XCTAssertTrue(more.isHittable, more.debugDescription)
        let count = app.staticTexts["manageVisibleCount"]
        XCTAssertTrue(count.exists)
        XCTAssertEqual(count.label.replacingOccurrences(of: ",", with: ""), "Showing 50 / 1000")
        more.tap()
        XCTAssertEqual(count.label.replacingOccurrences(of: ",", with: ""), "Showing 100 / 1000")

        let search = app.textFields["searchCards"]
        for _ in 0..<5 where !search.isHittable { app.swipeDown() }
        XCTAssertTrue(search.isHittable)
        search.tap(); search.typeText("Fixture 0")
        XCTAssertTrue(app.staticTexts["Fixture 0"].waitForExistence(timeout: 5))
        XCTAssertEqual(count.label, "Showing 1 / 1")
    }

    func testLargeDeckMeasuresActualManagementListScrolling() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--large-fixture", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        continueAfterFailure = false
        XCTAssertTrue(app.buttons["manageCards"].waitForExistence(timeout: 20))
        app.buttons["manageCards"].tap()
        let more = app.buttons["manageShowMore"]
        for _ in 0..<8 where !more.isHittable { app.swipeUp() }
        XCTAssertTrue(more.isHittable, more.debugDescription)
        more.tap()
        let count = app.staticTexts["manageVisibleCount"]
        XCTAssertEqual(count.label.replacingOccurrences(of: ",", with: ""), "Showing 100 / 1000")

        // Match the management button's synthetic UUID, not visible text
        // shared by the underlying home card. Short in-sheet gestures avoid
        // overshooting the first loaded row after expanding a page.
        func row(_ index: Int) -> XCUIElement {
            app.buttons[String(format: "manageCardRow-00000000-0000-4000-8000-%012d", index)]
        }
        let first = row(999)
        let later = row(989)
        let upper = app.coordinate(withNormalizedOffset: CGVector(dx: 0.48, dy: 0.45))
        let lower = app.coordinate(withNormalizedOffset: CGVector(dx: 0.48, dy: 0.70))
        func scrollForward() { lower.press(forDuration: 0.05, thenDragTo: upper) }
        func scrollBack() { upper.press(forDuration: 0.05, thenDragTo: lower) }
        func restoreInitialRegion() {
            // A large viewport may show rows 999 and 989 simultaneously.
            // Do not stop as soon as 999 re-enters; move back until 989
            // leaves as well. If we reach the header with 999 still below
            // the viewport, a short forward gesture puts it back in view.
            for _ in 0..<18 {
                let firstVisible = first.isHittable
                let laterVisible = later.isHittable
                if firstVisible && !laterVisible { return }
                if !firstVisible && !laterVisible && more.isHittable {
                    scrollForward()
                } else {
                    scrollBack()
                }
            }
            XCTAssertTrue(first.isHittable, "Return to the first management row")
            XCTAssertFalse(later.isHittable, "Return to the initial list region")
        }
        restoreInitialRegion()
        XCTAssertTrue(first.label.contains("Fixture 999"), first.debugDescription)

        // Retain the same loaded 100 rows. Prove a distinct later row
        // becomes visible and the first leaves, then return each iteration.
        // The paging/search regression is a separate test; no performance
        // baseline is valid unless this traversal actually succeeds.
        let options = XCTMeasureOptions()
        options.iterationCount = 3
        measure(metrics: [XCTMemoryMetric(application: app), XCTClockMetric()], options: options) {
            XCTAssertTrue(first.isHittable, "Start at the first management row")
            XCTAssertFalse(later.isHittable, "Start outside the later list region")
            for _ in 0..<12 where !later.isHittable || first.isHittable { scrollForward() }
            XCTAssertTrue(later.isHittable, "Reach a different management row")
            XCTAssertFalse(first.isHittable, "The first row must leave the viewport")
            restoreInitialRegion()
        }
        let capture = XCTAttachment(screenshot: app.screenshot())
        capture.name = "large-deck-scroll-return"
        capture.lifetime = .keepAlways
        add(capture)
    }

    func testReminderScopeExcludesOtherDeckAndTrashAndHandlesMissingDeck() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--reminder-fixture", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        continueAfterFailure = false
        let scope = app.staticTexts["reminderReviewScope"]
        XCTAssertTrue(scope.waitForExistence(timeout: 15))
        XCTAssertEqual(scope.label, "Target fixture deck")
        let start = app.buttons["startReview"]
        for _ in 0..<5 where !start.isHittable { app.swipeUp() }
        XCTAssertTrue(start.isHittable, start.debugDescription)
        start.tap()
        let front = app.staticTexts["reviewFront"]
        XCTAssertTrue(front.waitForExistence(timeout: 10))
        XCTAssertEqual(front.label, "Target question")
        XCTAssertEqual(app.staticTexts["reviewRemaining"].label, "Remaining 1 / 1")
        XCTAssertTrue(scope.exists)
        XCTAssertFalse(app.staticTexts["Other question"].isHittable)
        XCTAssertFalse(app.staticTexts["Trashed question"].isHittable)
        let reveal = app.buttons["reviewReveal"]
        for _ in 0..<5 where !reveal.isHittable { app.swipeUp() }
        reveal.tap()
        XCTAssertEqual(app.staticTexts["reviewBack"].label, "Target answer")
        let correct = app.buttons["reviewRate_correct"]
        for _ in 0..<5 where !correct.isHittable { app.swipeUp() }
        XCTAssertTrue(correct.isHittable, correct.debugDescription)
        correct.tap()
        XCTAssertTrue(app.staticTexts["Session complete"].waitForExistence(timeout: 10))
        XCTAssertFalse(front.exists)
        let capture = XCTAttachment(screenshot: app.screenshot())
        capture.name = "reminder-target-completed"
        capture.lifetime = .keepAlways
        add(capture)

        app.terminate()
        app.launchArguments += ["--missing-reminder"]
        app.launch()
        let missing = app.alerts["Reminder deck not found"]
        XCTAssertTrue(missing.waitForExistence(timeout: 15))
        missing.buttons["Close"].tap()
        XCTAssertFalse(scope.exists)
        XCTAssertTrue(app.buttons["reviewHome"].waitForExistence(timeout: 5))
    }

    func testBackupPreviewCancelThenAddOnlyAndReplayPreservesOriginal() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--backup-fixture", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        continueAfterFailure = false

        func capture(_ name: String) {
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = name; shot.lifetime = .keepAlways; add(shot)
        }
        func near(_ element: XCUIElement, downward: Bool = true) {
            for _ in 0..<12 where !element.isHittable {
                if downward { app.swipeUp() } else { app.swipeDown() }
            }
            XCTAssertTrue(element.isHittable, element.debugDescription)
        }
        func count(_ identifier: String, equals number: String, downward: Bool = true) {
            let element = app.descendants(matching: .any)[identifier].firstMatch
            near(element, downward: downward)
            XCTAssertEqual(element.value as? String, number, identifier)
        }
        func openRestore() {
            let route = app.descendants(matching: .any)["backupRestore"].firstMatch
            near(route)
            route.tap()
            XCTAssertTrue(app.buttons["restoreFixture"].waitForExistence(timeout: 5))
        }
        func backToExport() {
            app.navigationBars["Restore from JSON"].buttons.firstMatch.tap()
            XCTAssertTrue(app.buttons["Close"].waitForExistence(timeout: 10))
        }
        func summary(_ expected: String) {
            let row = app.staticTexts["backupDataSummary"]
            near(row)
            XCTAssertEqual(row.label, expected)
        }

        XCTAssertTrue(app.buttons["dataExport"].waitForExistence(timeout: 10))
        app.buttons["dataExport"].tap()
        summary("2 decks, 2 cards including trash, and 0 review records.")
        openRestore()
        // First reject a synthetically newer backup before any record changes.
        let unsupported = app.buttons["restoreUnsupportedFixture"]
        near(unsupported); unsupported.tap()
        let incompatible = app.staticTexts["restoreStatus"]
        XCTAssertTrue(incompatible.waitForExistence(timeout: 10))
        near(incompatible)
        XCTAssertEqual(incompatible.label, "This backup version is unsupported. Check for a Mill update. Your current data is unchanged.")
        XCTAssertFalse(app.buttons["restoreApply"].exists)
        capture("backup-unsupported-version")
        backToExport()
        summary("2 decks, 2 cards including trash, and 0 review records.")
        openRestore()
        app.buttons["restoreFixture"].tap()
        count("restoreDeckCount", equals: "1")
        count("restoreCardCount", equals: "1")
        count("restoreRatingCount", equals: "1")
        count("restoreIdenticalCount", equals: "2")
        count("restoreConflictCount", equals: "2")
        count("restoreBlockedCount", equals: "2")
        capture("backup-preview-summary")
        let disclosure = app.buttons["restoreBreakdown"]
        near(disclosure)
        XCTAssertEqual(disclosure.value as? String, "Collapsed")
        XCTAssertFalse(app.descendants(matching: .any)["restoreDeckConflicts"].exists)
        disclosure.tap()
        XCTAssertEqual(disclosure.value as? String, "Expanded")
        count("restoreDeckConflicts", equals: "1")
        count("restoreCardConflicts", equals: "1")
        count("restoreCardBlocked", equals: "1")
        count("restoreRatingAdded", equals: "1")
        count("restoreRatingBlocked", equals: "1")
        capture("backup-preview-kind-breakdown")

        let cancel = app.buttons["restoreCancel"]
        near(cancel); cancel.tap()
        XCTAssertFalse(app.buttons["restoreApply"].exists)
        backToExport()
        summary("2 decks, 2 cards including trash, and 0 review records.")
        capture("backup-cancel-keeps-records")
        openRestore()
        app.buttons["restoreFixture"].tap()
        let apply = app.buttons["restoreApply"]
        near(apply); XCTAssertTrue(apply.isEnabled); apply.tap()
        let status = app.staticTexts["restoreStatus"]
        XCTAssertTrue(status.waitForExistence(timeout: 10))
        XCTAssertEqual(status.label, "Added 3 records. Your original data is preserved.")
        capture("backup-add-records")

        // The same encoded archive is retained in this view; replay is
        // idempotent and never changes the conflicting original data.
        let fixture = app.buttons["restoreFixture"]
        near(fixture, downward: false); fixture.tap()
        count("restoreDeckCount", equals: "0")
        count("restoreCardCount", equals: "0")
        count("restoreRatingCount", equals: "0")
        count("restoreConflictCount", equals: "2")
        count("restoreBlockedCount", equals: "2")
        near(apply); XCTAssertFalse(apply.isEnabled)
        capture("backup-replay-no-additions")
        near(cancel); cancel.tap()
        backToExport()
        summary("3 decks, 3 cards including trash, and 1 review records.")
        app.buttons["Close"].tap()
        app.buttons["manageCards"].tap()
        let original = app.buttons["manageCardRow-00000000-0000-4000-8000-000000009001"]
        near(original)
        XCTAssertTrue(original.staticTexts["Keep original answer"].exists || original.label.contains("Keep original answer"))
        XCTAssertFalse(original.label.contains("Do not overwrite answer"))
        capture("backup-original-answer-preserved")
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
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "manageCardRow-")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.swipeLeft()
        // The system delete control is localized; its identifier or visible text may differ.
        let delete = app.buttons.matching(NSPredicate(format: "label IN %@", ["Delete", "削除"])).firstMatch
        XCTAssertTrue(delete.waitForExistence(timeout: 5))
        delete.tap()
        app.buttons["閉じる"].tap()
        XCTAssertTrue(app.buttons["addFirstCard"].waitForExistence(timeout: 5))
    }
    func testRecallShowsPromptBeforeAnswerAndHidesAllMetadataUntilRevealInBothDirections() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--recall-details-fixture",
                               "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        continueAfterFailure = false

        let homeFront = app.staticTexts["cardQuestion"]
        XCTAssertTrue(homeFront.waitForExistence(timeout: 10))
        XCTAssertEqual(homeFront.label, "Front fixture")
        XCTAssertFalse(app.staticTexts["cardAnswer"].exists)
        XCTAssertFalse(app.staticTexts["cardReading"].exists)
        XCTAssertFalse(app.staticTexts["cardExample"].exists)
        app.buttons["revealAnswer"].tap()
        XCTAssertTrue(app.staticTexts["cardAnswer"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["cardAnswer"].label, "Back fixture")
        XCTAssertEqual(app.staticTexts["cardReading"].label, "Reading fixture")
        XCTAssertEqual(app.staticTexts["cardExample"].label, "Example fixture")
        app.buttons["nextCard"].tap()
        XCTAssertFalse(app.staticTexts["cardReading"].exists)
        XCTAssertFalse(app.staticTexts["cardExample"].exists)

        app.buttons["reviewHome"].tap()
        let start = app.buttons["startReview"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        let scroll = app.scrollViews["reviewScroll"]
        for (index, expected) in [("Front fixture", "Back fixture"), ("Back fixture", "Front fixture")].enumerated() {
            if index == 1 {
                let reverse = app.buttons["Answer → Question"]
                for _ in 0..<5 where !reverse.isHittable { scroll.swipeDown() }
                XCTAssertTrue(reverse.isHittable && reverse.isEnabled)
                reverse.tap()
            }
            for _ in 0..<5 where !start.isHittable { scroll.swipeUp() }
            XCTAssertTrue(start.isHittable && start.isEnabled)
            start.tap()
            let front = app.staticTexts["reviewFront"]
            let back = app.staticTexts["reviewBack"]
            let reading = app.descendants(matching: .any)["reviewReading"].firstMatch
            let example = app.staticTexts["reviewExample"]
            let rate = app.buttons["reviewRate_correct"]
            XCTAssertTrue(front.waitForExistence(timeout: 5))
            XCTAssertEqual(front.label, expected.0)
            XCTAssertFalse(back.exists)
            XCTAssertFalse(reading.exists)
            XCTAssertFalse(app.staticTexts["Reading fixture"].exists)
            XCTAssertFalse(example.exists)
            XCTAssertFalse(rate.exists)
            app.buttons["reviewReveal"].tap()
            XCTAssertTrue(back.waitForExistence(timeout: 5))
            XCTAssertEqual(front.label, expected.0)
            XCTAssertEqual(back.label, expected.1)
            XCTAssertLessThan(front.frame.minY, back.frame.minY, "Prompt must precede the revealed answer")
            XCTAssertTrue(example.waitForExistence(timeout: 5))
            XCTAssertTrue(reading.exists || app.staticTexts["Reading fixture"].exists)
            XCTAssertEqual(example.label, "Example: Example fixture")
            let evidence = XCTAttachment(screenshot: app.screenshot())
            evidence.name = index == 0 ? "forward-prompt-before-answer" : "reverse-prompt-before-answer"
            evidence.lifetime = .keepAlways
            self.add(evidence)
            for _ in 0..<6 where !rate.isHittable { scroll.swipeUp() }
            XCTAssertTrue(rate.isHittable && rate.isEnabled)
            rate.tap()
            XCTAssertTrue(app.staticTexts["Session complete"].waitForExistence(timeout: 10))
            if index == 0 { app.buttons["Back to review settings"].tap() }
        }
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
        for _ in 0..<6 where !correct.isHittable { app.scrollViews["reviewScroll"].swipeUp() }
        XCTAssertTrue(correct.isHittable)
        correct.tap()
        XCTAssertTrue(app.staticTexts["セッション完了"].waitForExistence(timeout: 5))
        let undo = app.buttons["undoReview"]
        XCTAssertTrue(undo.waitForExistence(timeout: 5))
        undo.tap()
        XCTAssertTrue(app.buttons["reviewReveal"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["reviewBack"].exists)
        XCTAssertFalse(undo.exists)
        for _ in 0..<6 where !app.buttons["reviewReveal"].isHittable { app.scrollViews["reviewScroll"].swipeDown() }
        XCTAssertTrue(app.buttons["reviewReveal"].isHittable)
        app.buttons["reviewReveal"].tap()
        XCTAssertTrue(correct.waitForExistence(timeout: 5))
        for _ in 0..<6 where !correct.isHittable { app.scrollViews["reviewScroll"].swipeUp() }
        XCTAssertTrue(correct.isHittable)
        correct.tap()
        XCTAssertTrue(app.staticTexts["セッション完了"].waitForExistence(timeout: 5))
        app.buttons["復習の設定に戻る"].tap()
        XCTAssertFalse(start.isEnabled)
    }
}
