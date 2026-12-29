import XCTest
@testable import MillCore

final class CardSessionTests: XCTestCase {
    func testEmptyAndFirstCard() {
        var session = CardSession<Int>()
        session.reconcile(with: [])
        XCTAssertNil(session.currentID)
        session.reconcile(with: [1, 2])
        XCTAssertEqual(session.currentID, 1)
        XCTAssertFalse(session.isAnswerVisible)
    }
    func testRevealThenAdvanceAndWrap() {
        var session = CardSession<Int>()
        session.reconcile(with: [1, 2])
        XCTAssertFalse(session.advance(from: 1, in: [1, 2]))
        XCTAssertTrue(session.reveal(id: 1))
        XCTAssertFalse(session.reveal(id: 1))
        XCTAssertTrue(session.advance(from: 1, in: [1, 2]))
        XCTAssertEqual(session.currentID, 2)
        XCTAssertFalse(session.isAnswerVisible)
        XCTAssertFalse(session.advance(from: 1, in: [1, 2]))
        XCTAssertTrue(session.reveal(id: 2))
        XCTAssertTrue(session.advance(from: 2, in: [1, 2]))
        XCTAssertEqual(session.currentID, 1)
    }
    func testInsertionAndReorderingKeepCurrentCard() {
        var session = CardSession<Int>()
        session.reconcile(with: [1, 2])
        _ = session.reveal(id: 1)
        session.reconcile(with: [3, 2, 1])
        XCTAssertEqual(session.currentID, 1)
        XCTAssertTrue(session.isAnswerVisible)
    }
    func testDeletingRevealedCardClearsAnswer() {
        var session = CardSession<Int>()
        session.reconcile(with: [1, 2])
        _ = session.reveal(id: 1)
        session.reconcile(with: [2])
        XCTAssertEqual(session.currentID, 2)
        XCTAssertFalse(session.isAnswerVisible)
        XCTAssertFalse(session.reveal(id: 1))
        session.reconcile(with: [])
        XCTAssertNil(session.currentID)
    }
    func testSingleCardResetsAndRepeatedAdvanceDoesNotSkip() {
        var session = CardSession<Int>()
        session.reconcile(with: [1])
        _ = session.reveal(id: 1)
        XCTAssertTrue(session.advance(from: 1, in: [1]))
        XCTAssertEqual(session.currentID, 1)
        XCTAssertFalse(session.advance(from: 1, in: [1]))
    }
    func testDraftWhitespaceValidation() {
        XCTAssertFalse(CardDraft(question: "   ", answer: "a").isValid)
        XCTAssertFalse(CardDraft(question: "q", answer: "\n").isValid)
        let draft = CardDraft(question: "  質問 ", answer: " 答え\n")
        XCTAssertTrue(draft.isValid)
        XCTAssertEqual(draft.question, "質問")
        XCTAssertEqual(draft.answer, "答え")
    }
}
