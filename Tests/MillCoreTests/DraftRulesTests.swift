import XCTest
@testable import MillCore

final class DraftRulesTests: XCTestCase {
    func testDuplicateComparisonNormalizesWhitespaceCaseWidth() {
        XCTAssertEqual(DraftRules.normalizedQuestion("  ＡＢＣ　DEF"), DraftRules.normalizedQuestion("abc def"))
        XCTAssertNotEqual(DraftRules.normalizedQuestion("反作用"), DraftRules.normalizedQuestion("作用"))
    }
    func testTagsAreCanonicalAndPreserveFirstSpelling() {
        XCTAssertEqual(DraftRules.normalizedTags("物理、 力学，物理,\n Physics, physics"), ["物理", "力学", "Physics"])
        XCTAssertEqual(DraftRules.normalizedTags(" , 、 "), [])
    }
    func testOptionalMetadata() {
        XCTAssertNil(DraftRules.optionalText(" \n "))
        XCTAssertEqual(DraftRules.optionalText(" 例文 "), "例文")
    }
}
