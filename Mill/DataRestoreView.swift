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
    @State private var showBreakdown = false
    #if DEBUG
    @State private var syntheticArchive: Data?
    #endif

    var body: some View {
        Form {
            Section("バックアップを読み込む") {
                Text("MillのJSONから追加のみ復元します。同じID・異なる内容は上書きせず、関連データも保留します。既存の単語帳や履歴は削除されません。")
                Button("JSONファイルを選ぶ") { importing = true }
                #if DEBUG
                // Test-only entry point in an isolated in-memory store. It
                // exercises the same JSON decoder, planner and apply action,
                // not the OS security-scoped file picker.
                if ProcessInfo.processInfo.arguments.contains("--ui-testing") &&
                   ProcessInfo.processInfo.arguments.contains("--backup-fixture") {
                    Button { loadSyntheticArchive() } label: { Text(verbatim: "Load synthetic backup") }
                        .accessibilityIdentifier("restoreFixture")
                    Button {
                        // A structurally valid archive from a hypothetical newer version.
                        loadSelectedData(Data(#"{"version":999,"exportedAt":0,"decks":[],"cards":[],"ratings":[]}"#.utf8))
                    } label: { Text(verbatim: "Load unsupported backup") }
                        .accessibilityIdentifier("restoreUnsupportedFixture")
                }
                #endif
            }
            if let preview {
                Section("復元前の確認") {
                    countRow("追加する単語帳", count: preview.decks.count, id: "restoreDeckCount")
                    countRow("追加するカード", count: preview.cards.count, id: "restoreCardCount", cards: true)
                    countRow("うちゴミ箱", count: preview.cards.filter { $0.deletedAt != nil }.count, id: "restoreTrashCount", cards: true)
                    countRow("追加する復習履歴", count: preview.ratings.count, id: "restoreRatingCount")
                    countRow("すでに同一", count: preview.identical, id: "restoreIdenticalCount")
                    countRow("内容が衝突", count: preview.conflicts, id: "restoreConflictCount")
                    countRow("衝突した親に関連", count: preview.blocked, id: "restoreBlockedCount")
                    Button {
                        showBreakdown.toggle()
                    } label: {
                        HStack {
                            Text("記録種類ごとの内訳")
                            Spacer()
                            Image(systemName: showBreakdown ? "chevron.up" : "chevron.down")
                                .accessibilityHidden(true)
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityValue(showBreakdown ? Text("表示中") : Text("非表示"))
                    .accessibilityIdentifier("restoreBreakdown")
                    if showBreakdown {
                        breakdown("単語帳", added: preview.decks.count, disposition: preview.deckDisposition, prefix: "restoreDeck")
                        breakdown("カード", added: preview.cards.count, disposition: preview.cardDisposition, prefix: "restoreCard")
                        breakdown("復習履歴", added: preview.ratings.count, disposition: preview.ratingDisposition, prefix: "restoreRating")
                    }
                    Text("同一の名前でもIDが異なる単語帳は別の単語帳として追加されます。通知・途中の復習・学習時間は復元対象外です。")
                        .font(.caption).foregroundStyle(.secondary)
                    Button("確認したデータだけ追加する", action: restore).disabled(preview.additions == 0)
                        .accessibilityIdentifier("restoreApply")
                    Button("取り消す") { archive = nil; self.preview = nil; status = nil; showBreakdown = false }
                        .accessibilityIdentifier("restoreCancel")
                }
            }
            if let status { Section { Text(status).foregroundStyle(.secondary).accessibilityIdentifier("restoreStatus") } }
        }
        .navigationTitle("JSONから復元")
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            // Cancelling the picker is not an import attempt. Keep the
            // previously reviewed plan intact; a selected new file replaces it.
            switch result {
            case .failure(let error):
                let nsError = error as NSError
                if nsError.domain == NSCocoaErrorDomain && nsError.code == CocoaError.Code.userCancelled.rawValue { return }
                clearPreview()
                status = String(localized: "ファイルを開けませんでした。現在のデータは変更していません。")
            case .success(let url):
                clearPreview()
                do {
                    let accessed = url.startAccessingSecurityScopedResource()
                    defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                    let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize
                    guard let size else {
                        status = String(localized: "ファイルを開けませんでした。現在のデータは変更していません。")
                        return
                    }
                    guard size <= BackupRestore.maximumBytes else {
                        status = String(localized: "20MBを超えるバックアップは読み込めません。現在のデータは変更していません。")
                        return
                    }
                    loadSelectedData(try Data(contentsOf: url))
                } catch {
                    status = String(localized: "ファイルを開けませんでした。現在のデータは変更していません。")
                }
            }
        }
    }

    private func clearPreview() {
        archive = nil; preview = nil; status = nil; showBreakdown = false
    }

    private func loadSelectedData(_ data: Data) {
        clearPreview()
        guard data.count <= BackupRestore.maximumBytes else {
            status = String(localized: "20MBを超えるバックアップは読み込めません。現在のデータは変更していません。")
            return
        }
        do {
            try loadArchive(data)
        } catch BackupError.unsupportedVersion {
            status = String(localized: "このバックアップのバージョンには対応していません。Millの更新を確認してください。現在のデータは変更していません。")
        } catch {
            status = String(localized: "Millの対応するJSONを読み込めませんでした。現在のデータは変更していません。")
        }
    }

    private func loadArchive(_ data: Data) throws {
        let value = try BackupRestore.decode(data)
        preview = try BackupStore.plan(value, context: context)
        archive = value
    }

    private func countRow(_ title: LocalizedStringKey, count: Int, id: String, cards: Bool = false) -> some View {
        let value = cards ? String(localized: "\(count)枚") : String(localized: "\(count)件")
        return LabeledContent { Text(value) } label: { Text(title) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(title))
            .accessibilityValue(value)
            .accessibilityIdentifier(id)
    }

    private func breakdown(_ title: LocalizedStringKey, added: Int, disposition: BackupRestoreDisposition, prefix: String) -> some View {
        Group {
            Text(title).font(.headline)
            countRow("追加", count: added, id: prefix + "Added")
            countRow("すでに同一", count: disposition.identicalIDs.count, id: prefix + "Identical")
            countRow("内容が衝突", count: disposition.conflictIDs.count, id: prefix + "Conflicts")
            countRow("衝突した親に関連", count: disposition.blockedIDs.count, id: prefix + "Blocked")
        }
    }

    #if DEBUG
    private func loadSyntheticArchive() {
        archive = nil; preview = nil; status = nil; showBreakdown = false
        do {
            if syntheticArchive == nil {
                let live = try BackupStore.snapshot(context)
                guard let original = live.decks.first(where: { $0.name == "Original restore fixture" }),
                      let conflicting = live.decks.first(where: { $0.name == "Conflicting restore fixture" }),
                      let oldCard = live.cards.first(where: { $0.question == "Original question" }),
                      let sameCard = live.cards.first(where: { $0.question == "Identical question" })
                else { throw BackupError.invalidRecords }
                let date = Date(timeIntervalSince1970: 1_700_000_000)
                let newDeck = BackupDeck(id: UUID(), name: "Restored fixture deck",
                                         createdAt: max(original.createdAt, conflicting.createdAt).addingTimeInterval(1),
                                         colorName: nil, iconName: nil)
                let conflictDeck = BackupDeck(id: conflicting.id, name: "Do not overwrite deck",
                                              createdAt: conflicting.createdAt, colorName: conflicting.colorName,
                                              iconName: conflicting.iconName)
                let changedCard = BackupCard(id: oldCard.id, deckID: oldCard.deckID, question: oldCard.question,
                                             answer: "Do not overwrite answer", createdAt: oldCard.createdAt,
                                             updatedAt: oldCard.updatedAt, reading: oldCard.reading,
                                             example: oldCard.example, tags: oldCard.tags, importance: oldCard.importance,
                                             sortOrder: oldCard.sortOrder, deletedAt: oldCard.deletedAt)
                func card(_ name: String, in deck: UUID) -> BackupCard {
                    BackupCard(id: UUID(), deckID: deck, question: name, answer: "Synthetic answer",
                               createdAt: date, updatedAt: date, reading: nil, example: nil,
                               tags: nil, importance: 0, sortOrder: 0, deletedAt: nil)
                }
                let newCard = card("Restored question", in: newDeck.id)
                let blocked = card("Never restore this question", in: conflictDeck.id)
                func rating(for card: BackupCard) -> ReviewEntry {
                    ReviewEntry(sessionID: UUID(), key: ReviewKey(cardID: card.id, direction: .forward),
                                rating: .correct, reviewedAt: date, dueAt: date.addingTimeInterval(86_400), intervalDays: 1)
                }
                syntheticArchive = try BackupArchive(exportedAt: date, decks: [original, conflictDeck, newDeck],
                                                     cards: [sameCard, changedCard, blocked, newCard],
                                                     ratings: [rating(for: newCard), rating(for: blocked)]).json()
            }
            guard let syntheticArchive else { throw BackupError.invalidRecords }
            loadSelectedData(syntheticArchive)
        } catch {
            status = String(localized: "Millの対応するJSONを読み込めませんでした。現在のデータは変更していません。")
        }
    }
    #endif

    private func restore() {
        guard let archive, let preview else { return }
        do {
            if try BackupStore.apply(archive, reviewedPlan: preview, context: context) {
                status = String(localized: "\(preview.additions)件を追加しました。元のデータは保持されています。")
                self.archive = nil; self.preview = nil; showBreakdown = false
            } else {
                self.preview = try BackupStore.plan(archive, context: context)
                status = String(localized: "現在のデータが変化したため、更新された差分を確認してください。")
            }
        } catch {
            status = String(localized: "復元できませんでした。追加処理は取り消し、元のデータを保持しました。")
        }
    }
}
