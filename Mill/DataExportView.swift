import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import MillCore

struct MillExportDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json, .commaSeparatedText] }
    let data: Data

    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw BackupError.invalidRecords }
        self.data = data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

struct DataExportView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(sort: \Deck.createdAt) private var decks: [Deck]
    @Query(sort: \Word.createdAt) private var words: [Word]
    @Query(sort: \ReviewLog.reviewedAt) private var ratings: [ReviewLog]
    @State private var deckID: UUID?
    @State private var document: MillExportDocument?
    @State private var contentType: UTType = .json
    @State private var filename = "Mill-backup"
    @State private var exporting = false
    @State private var status: String?

    private var activeCount: Int { words.filter { $0.deletedAt == nil && (deckID == nil || $0.deckID == deckID) }.count }

    var body: some View {
        NavigationStack {
            Form {
                Section("表計算・カードの移行") {
                    Picker("出力する単語帳", selection: $deckID) {
                        Text("すべて").tag(UUID?.none)
                        ForEach(decks) { deck in Text(deck.name).tag(Optional(deck.id)) }
                    }
                    Text("対象：\(activeCount)枚。質問、答え、読み、例文、タグ、単語帳名、重要度。ゴミ箱と復習履歴は含みません。CSV取込は1単語帳ずつで、単語帳名や重要度は復元しません。")
                    Text("数式として実行されるおそれのある文字列には、先頭にアポストロフィを付けます。原文の保存にはJSONを選んでください。")
                        .font(.caption).foregroundStyle(.secondary)
                    Button("CSVを書き出す") { prepare(asJSON: false) }.disabled(activeCount == 0)
                }
                Section("学習データのバックアップ") {
                    Text("単語帳\(decks.count)件、すべてのカード\(words.count)枚（ゴミ箱含む）、復習履歴\(ratings.count)件。")
                        .accessibilityIdentifier("backupDataSummary")
                    Text("端末のファイルに保存します。通知設定や途中セッション・学習時間は含みません。")
                        .font(.caption).foregroundStyle(.secondary)
                    Button("JSONを書き出す") { prepare(asJSON: true) }
                    NavigationLink("JSONから追加復元") { DataRestoreView() }
                        .accessibilityIdentifier("backupRestore")
                }
                Section("プライバシーと端末内データ") {
                    Text("この版ではカードと復習履歴をアプリのサーバーに送信せず、広告SDKやクラウド同期も使用しません。")
                    Text("バックアップは質問や答えを含む読取可能なファイルです。共有やクラウド保存先を選択すると、そのサービスの設定が適用されます。")
                        .font(.caption).foregroundStyle(.secondary)
                    NavigationLink("学習データを消去") { LearningDataResetView() }
                        .accessibilityIdentifier("learningReset")
                }
                if let status { Section { Text(status).foregroundStyle(.secondary) } }
            }
            .navigationTitle("データ保存")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("閉じる") { dismiss() } } }
            .fileExporter(isPresented: $exporting, document: document, contentType: contentType, defaultFilename: filename) { result in
                switch result {
                case .success: status = String(localized: "ファイルを書き出しました。")
                case .failure: status = String(localized: "ファイルを保存できませんでした。元のデータは変更していません。")
                }
            }
        }
    }

    private func prepare(asJSON: Bool) {
        do {
            let archive = try BackupStore.snapshot(context)
            let data: Data
            if asJSON { data = try archive.json() } else { data = try archive.csv(deckID: deckID) }
            document = MillExportDocument(data: data)
            contentType = asJSON ? .json : .commaSeparatedText
            filename = asJSON ? "Mill-backup" : "Mill-cards"
            status = nil; exporting = true
        } catch {
            status = String(localized: "データの整合性を確認できないため書き出しを中止しました。元のデータは保持されています。")
        }
    }
}
