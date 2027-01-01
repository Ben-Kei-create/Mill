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
            ("単語帳", "Deck"),
            ("日本の首都は？", "What is the capital of Japan?"),
            ("東京", "Tokyo"),
            ("問題→答え", "Question → Answer"),
            ("答え→問題", "Answer → Question"),
            ("削除", "Delete"),
            ("既存の答え：%@", "Existing answer: %@"),
            ("%lld件（最大%lld件）", "%lld (max %lld)"),
            ("作ったカードで復習する", "Review my cards"),
            ("自作カード %lld / 3枚", "%lld / 3 cards created"),
            ("今日の復習", "Today's review"),
            ("思い出せた", "Remembered"),
            ("JSONから復元", "Restore from JSON"),
            ("今日の学習", "Learning today"),
            ("CSVを選択", "Choose CSV"),
            ("CSVが空です。", "The CSV is empty."),
            ("レコード%lldの引用符が正しく閉じられていません。", "Unclosed or misplaced quotation marks in record %lld.")
        ] {
            XCTAssertEqual(en.localizedString(forKey: key, value: nil, table: nil), translation)
            XCTAssertEqual(ja.localizedString(forKey: key, value: nil, table: nil), key)
        }
        XCTAssertEqual(en.localizedString(forKey: "%lld%% 正解", value: nil, table: nil), "%lld%% correct")
        XCTAssertEqual(en.localizedString(forKey: "残り %lld / %lld", value: nil, table: nil), "Remaining %lld / %lld")
    }
}
