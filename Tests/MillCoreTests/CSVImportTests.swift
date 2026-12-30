import Foundation
import XCTest
@testable import MillCore

final class CSVImportTests: XCTestCase {
    func testQuotedCommasEscapesAndMultiline() throws {
        let csv = "\u{FEFF}Question,Answer,Reading\r\n\"Q,1\",\"A\"\"B\r\nnext\",よみ\r\n"
        let rows = try CSVParser.parse(Data(csv.utf8))
        XCTAssertEqual(rows.count, 2)
        XCTAssertEqual(rows[1].cells, ["Q,1", "A\"B\nnext", "よみ"])
        let card = try XCTUnwrap(CSVRowValidator.card(from: rows[1], mapping: CSVMapping(reading: 2)))
        XCTAssertEqual(card.draft.answer, "A\"B\nnext")
        XCTAssertEqual(card.reading, "よみ")
    }

    func testUTF16AndInvalidCSV() throws {
        let encoded = try XCTUnwrap("質問,答え\nA,B".data(using: .utf16LittleEndian))
        XCTAssertEqual(try CSVParser.parse(Data([0xFF, 0xFE]) + encoded)[1].cells, ["A", "B"])
        XCTAssertThrowsError(try CSVParser.parse(Data("a,\"unclosed".utf8)))
        XCTAssertThrowsError(try CSVParser.parse(Data("a,\"b\"c".utf8)))
        XCTAssertThrowsError(try CSVParser.parse(Data([0xFF, 0xAB, 0x00])))
        XCTAssertThrowsError(try CSVParser.parse(Data(repeating: 0, count: CSVParser.byteLimit + 1)))
        XCTAssertThrowsError(try CSVParser.parse(Data(Array(repeating: "x", count: 65).joined(separator: ",").utf8)))
    }

    func testMappingValidationAndLongInput() {
        let row = CSVRow(id: 4, cells: ["答え", "質問", "タグ、タグ"])
        let card = CSVRowValidator.card(from: row, mapping: CSVMapping(question: 1, answer: 0, tags: 2))
        XCTAssertEqual(card?.draft.question, "質問")
        XCTAssertEqual(card?.tags, "タグ")
        XCTAssertNil(CSVRowValidator.card(from: row, mapping: CSVMapping(question: 0, answer: 0)))
        XCTAssertNil(CSVRowValidator.card(from: row, mapping: CSVMapping(reading: 3)))
        XCTAssertFalse(CardDraft(question: String(repeating: "字", count: 2001), answer: "A").isValid)
        XCTAssertTrue(CardDraft(question: String(repeating: "字", count: 2000), answer: "A").isValid)
    }
}
