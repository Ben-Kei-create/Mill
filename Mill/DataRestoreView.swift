import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import MillCore

struct DataRestoreView: View {
    @Environment(\.modelContext) private var context
    @State private var importing = false
    @State private var archive: BackupArchive?
    @State private var preview: BackupRestorePlan?
    @State private var status: String?

    var body: some View {
        Form {
            Section("バックアップを読み込む") {
                Text("MillのJSONから追加のみ復元します。同じID・異なる内容は上書きせず、関連データも保留します。既存の単語帳や履歴は削除されません。")
                Button("JSONファイルを選ぶ") { importing = true }
            }
            if let preview {
                Section("復元前の確認") {
                    LabeledContent("追加する単語帳", value: String(localized: "\(preview.decks.count)件"))
                    LabeledContent("追加するカード", value: String(localized: "\(preview.cards.count)枚"))
                    LabeledContent("うちゴミ箱", value: String(localized: "\(preview.cards.filter { $0.deletedAt != nil }.count)枚"))
                    LabeledContent("追加する復習履歴", value: String(localized: "\(preview.ratings.count)件"))
                    LabeledContent("すでに同一", value: String(localized: "\(preview.identical)件"))
                    LabeledContent("内容が衝突", value: String(localized: "\(preview.conflicts)件"))
                    LabeledContent("衝突した親に関連", value: String(localized: "\(preview.blocked)件"))
                    DisclosureGroup("記録種類ごとの内訳") {
                        breakdown("単語帳", added: preview.decks.count, disposition: preview.deckDisposition)
                        breakdown("カード", added: preview.cards.count, disposition: preview.cardDisposition)
                        breakdown("復習履歴", added: preview.ratings.count, disposition: preview.ratingDisposition)
                    }
                    Text("同一の名前でもIDが異なる単語帳は別の単語帳として追加されます。通知・途中の復習・学習時間は復元対象外です。")
                        .font(.caption).foregroundStyle(.secondary)
                    Button("確認したデータだけ追加する", action: restore).disabled(preview.additions == 0)
                    Button("取り消す") { archive = nil; self.preview = nil; status = nil }
                }
            }
            if let status { Section { Text(status).foregroundStyle(.secondary) } }
        }
        .navigationTitle("JSONから復元")
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            archive = nil; preview = nil; status = nil
            do {
                let url = try result.get()
                let accessed = url.startAccessingSecurityScopedResource()
                defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize
                guard let size, size <= BackupRestore.maximumBytes else { throw BackupError.invalidRecords }
                let value = try BackupRestore.decode(Data(contentsOf: url))
                preview = try BackupStore.plan(value, context: context)
                archive = value
            } catch {
                status = String(localized: "Millの対応するJSONを読み込めませんでした。現在のデータは変更していません。")
            }
        }
    }

    private func breakdown(_ title: LocalizedStringKey, added: Int, disposition: BackupRestoreDisposition) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            LabeledContent("追加", value: String(localized: "\(added)件"))
            LabeledContent("すでに同一", value: String(localized: "\(disposition.identicalIDs.count)件"))
            LabeledContent("内容が衝突", value: String(localized: "\(disposition.conflictIDs.count)件"))
            LabeledContent("衝突した親に関連", value: String(localized: "\(disposition.blockedIDs.count)件"))
        }
        .padding(.vertical, 4)
    }

    private func restore() {
        guard let archive, let preview else { return }
        do {
            if try BackupStore.apply(archive, reviewedPlan: preview, context: context) {
                status = String(localized: "\(preview.additions)件を追加しました。元のデータは保持されています。")
                self.archive = nil; self.preview = nil
            } else {
                self.preview = try BackupStore.plan(archive, context: context)
                status = String(localized: "現在のデータが変化したため、更新された差分を確認してください。")
            }
        } catch {
            status = String(localized: "復元できませんでした。追加処理は取り消し、元のデータを保持しました。")
        }
    }
}
