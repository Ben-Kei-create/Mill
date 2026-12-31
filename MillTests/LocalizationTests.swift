import XCTest
@testable import Mill

final class LocalizationTests: XCTestCase {
    func testAppBundleContainsJapaneseAndEnglishLabels() throws {
        let app = Bundle.main
        let enURL = try XCTUnwrap(app.url(forResource: "en", withExtension: "lproj"))
        let jaURL = try XCTUnwrap(app.url(forResource: "ja", withExtension: "lproj"))
        let en = try XCTUnwrap(Bundle(url: enURL))
        let ja = try XCTUnwrap(Bundle(url: jaURL))
        for (key, translation) in [
            ("単語を追加", "Add a card"),
            ("今日の復習", "Today's review"),
            ("思い出せた", "Remembered"),
            ("JSONから復元", "Restore from JSON")
        ] {
            XCTAssertEqual(en.localizedString(forKey: key, value: nil, table: nil), translation)
            XCTAssertEqual(ja.localizedString(forKey: key, value: nil, table: nil), key)
        }
        XCTAssertEqual(en.localizedString(forKey: "残り %lld / %lld", value: nil, table: nil), "Remaining %lld / %lld")
    }
}
