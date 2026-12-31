import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import MillCore

private enum DuplicatePolicy: String, CaseIterable {
    case skip = "重複をスキップ", update = "既存の答えを更新", keep = "別カードとして追加"
}

private struct ImportFailure: Identifiable {
    let row: CSVRow
    let reason: String
    let retryable: Bool
    var id: Int { row.id }
}

struct CSVImportView: View {
    let deckID: UUID
    let deckName: String
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var words: [Word]
    @State private var rows: [CSVRow] = []
    @State private var hasHeader = true
    @State private var mapping = CSVMapping()
    @State private var duplicatePolicy = DuplicatePolicy.skip
    @State private var showFilePicker = false
    @State private var error: String?
    @State private var importing = false
    @State private var report = false
    @State private var added = 0
    @State private var updated = 0
    @State private var skipped = 0
    @State private var failures: [ImportFailure] = []

    private var dataRows: [CSVRow] { hasHeader ? Array(rows.dropFirst()) : rows }
    private var columns: [Int] { Array(0..<(rows.map { $0.cells.count }.max() ?? 0)) }
    private var validDataCount: Int { dataRows.filter { CSVRowValidator.card(from: $0, mapping: mapping) != nil }.count }
    private struct DuplicatePreview: Identifiable {
        let id: Int
        let question: String
        let oldAnswer: String
        let newAnswer: String
    }
    private var duplicates: [DuplicatePreview] {
        var known: [String: String] = [:]
        for word in CardStore.ordered(words) where word.deckID == deckID && word.deletedAt == nil {
            let key = DraftRules.normalizedQuestion(word.question)
            if known[key] == nil { known[key] = word.answer }
        }
        var result: [DuplicatePreview] = []
        for row in dataRows {
            guard let card = CSVRowValidator.card(from: row, mapping: mapping) else { continue }
            let key = DraftRules.normalizedQuestion(card.draft.question)
            if let old = known[key] {
                result.append(.init(id: row.id, question: card.draft.question, oldAnswer: old, newAnswer: card.draft.answer))
                if duplicatePolicy != .skip { known[key] = card.draft.answer }
            } else { known[key] = card.draft.answer }
        }
        return result
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("取込先：\(deckName)") {
                    Text("UTF-8またはBOM付きUTF-16、2MBまで。CSVの列を指定し、保存前に内容を確認します。")
                        .font(.subheadline).foregroundStyle(.secondary)
                    Button(rows.isEmpty ? LocalizedStringKey("CSVを選択") : LocalizedStringKey("別のCSVを選択")) { showFilePicker = true }
                        .disabled(importing)
                        .accessibilityIdentifier("chooseCSV")
                }
                if !rows.isEmpty && !report {
                    Section("列の対応") {
                        Toggle("1行目は列名", isOn: $hasHeader)
                        Picker("質問", selection: $mapping.question) { ForEach(columns, id: \.self) { Text(columnTitle($0)).tag($0) } }
                        Picker("答え", selection: $mapping.answer) { ForEach(columns, id: \.self) { Text(columnTitle($0)).tag($0) } }
                        optionalPicker("読み（任意）", selection: $mapping.reading)
                        optionalPicker("例文（任意）", selection: $mapping.example)
                        optionalPicker("タグ（任意）", selection: $mapping.tags)
                        if !mapping.isValid { Text("同じ列を複数の項目に割り当てないでください。").foregroundStyle(.orange) }
                    }
                    Section("取込プレビュー") {
                        LabeledContent("全レコード", value: "\(dataRows.count)")
                        LabeledContent("取込可能", value: "\(validDataCount)")
                        LabeledContent("要修正", value: "\(dataRows.count - validDataCount)")
                        LabeledContent("重複候補（同じ質問）", value: "\(duplicates.count)")
                        Picker("重複の扱い", selection: $duplicatePolicy) { ForEach(DuplicatePolicy.allCases, id: \.self) { Text(LocalizedStringKey($0.rawValue)).tag($0) } }
                        if duplicatePolicy == .update {
                            Text("既存カードの答えと読み・例文・タグ（割り当てた列のみ）を更新し、復習履歴と重要度は残します。CSV内の重複は後の行が優先されます。")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        if !duplicates.isEmpty {
                            DisclosureGroup("重複の比較（最大8件）") {
                                ForEach(duplicates.prefix(8)) { duplicate in
                                    VStack(alignment: .leading) {
                                        Text(duplicate.question).font(.headline)
                                        Text("現在：\(duplicate.oldAnswer)")
                                        Text("CSV：\(duplicate.newAnswer)")
                                    }.font(.subheadline)
                                }
                            }
                        }
                        ForEach(dataRows.prefix(8)) { row in
                            VStack(alignment: .leading, spacing: 3) {
                                Text("レコード \(row.id)").font(.caption).foregroundStyle(.secondary)
                                if let card = CSVRowValidator.card(from: row, mapping: mapping) {
                                    Text(card.draft.question).font(.headline)
                                    Text(card.draft.answer).foregroundStyle(.secondary)
                                } else { Text("質問・答え・列数・文字数を確認してください。") }
                            }
                        }
                        Button("この内容で取り込む") { startImport(dataRows, retry: false) }
                            .disabled(importing || validDataCount == 0 || !mapping.isValid || dataRows.count > 2000)
                            .accessibilityIdentifier("confirmCSVImport")
                        if dataRows.count > 2000 { Text("データ行を2,000件以下に分割してください。") }
                    }.disabled(importing)
                }
                if importing { ProgressView("保存中…") }
                if report {
                    Section("取込結果") {
                        LabeledContent("追加", value: "\(added)")
                        LabeledContent("更新", value: "\(updated)")
                        LabeledContent("スキップ", value: "\(skipped)")
                        LabeledContent("失敗", value: "\(failures.count)")
                        ForEach(failures) { failure in
                            VStack(alignment: .leading) {
                                Text("レコード\(failure.row.id)").font(.headline)
                                Text(failure.reason).font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                        if failures.contains(where: \.retryable) {
                            Button("保存失敗の行だけ再試行") { startImport(failures.filter(\.retryable).map(\.row), retry: true) }
                                .disabled(importing)
                        }
                        if failures.contains(where: { !$0.retryable }) {
                            Text("入力に問題がある行は、元CSVの該当レコードを修正してから再取込してください。成功済みの行は再試行しません。")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("CSV取込")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("閉じる") { dismiss() }.disabled(importing) } }
            .interactiveDismissDisabled(importing)
            .fileImporter(isPresented: $showFilePicker, allowedContentTypes: [.commaSeparatedText, .plainText], onCompletion: loadFile)
            .alert("CSVを読み込めませんでした", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK", role: .cancel) { error = nil }
            } message: { Text(error ?? "") }
        }
    }

    private func columnTitle(_ index: Int) -> String {
        let header = rows.first.flatMap { $0.cells.indices.contains(index) ? $0.cells[index] : nil } ?? ""
        return hasHeader && !header.isEmpty ? String(localized: "\(index + 1)：\(header)") : String(localized: "列 \(index + 1)")
    }
    private func optionalPicker(_ title: LocalizedStringKey, selection: Binding<Int?>) -> some View {
        Picker(title, selection: selection) {
            Text("取込しない").tag(Int?.none)
            ForEach(columns, id: \.self) { Text(columnTitle($0)).tag(Optional($0)) }
        }
    }

    private func loadFile(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            guard size <= CSVParser.byteLimit else { throw CSVImportError.tooLarge }
            let next = try CSVParser.parse(Data(contentsOf: url))
            guard (next.map({ $0.cells.count }).max() ?? 0) >= 2 else { throw CSVImportError.tooFewColumns }
            rows = next; hasHeader = true; mapping = CSVMapping(); report = false; failures = []
            added = 0; updated = 0; skipped = 0
        } catch { self.error = csvErrorMessage(error) }
    }

    private func csvErrorMessage(_ error: Error) -> String {
        guard let error = error as? CSVImportError else { return error.localizedDescription }
        switch error {
        case .unsupportedEncoding: return String(localized: "文字コードを読み取れません。UTF-8またはBOM付きUTF-16で保存してください。")
        case .malformedQuote(let record): return String(localized: "レコード\(record)の引用符が正しく閉じられていません。")
        case .tooManyRecords: return String(localized: "1回に読み込めるのは最大2,000データ行です。ファイルを分割してください。")
        case .tooManyColumns(let record): return String(localized: "レコード\(record)が64列を超えています。必要な列だけに絞ってください。")
        case .tooFewColumns: return String(localized: "質問と答えに対応する2列以上が必要です。")
        case .empty: return String(localized: "CSVが空です。")
        case .tooLarge: return String(localized: "CSVは2MB以下に分割してください。")
        }
    }

    @MainActor
    private func startImport(_ selectedRows: [CSVRow], retry: Bool) {
        guard !importing, mapping.isValid else { return }
        importing = true; report = true
        if retry { failures.removeAll(where: \.retryable) }
        else { failures = []; added = 0; updated = 0; skipped = 0 }
        // One save per row isolates failure and permits a safe retry of exactly
        // those rows, with no replay of successful inserts or updates.
        Task { @MainActor in
            var known: [String: Word] = [:]
            for word in CardStore.ordered(words) where word.deckID == deckID && word.deletedAt == nil {
                let key = DraftRules.normalizedQuestion(word.question)
                if known[key] == nil { known[key] = word }
            }
            var order = CardStore.nextOrder(in: words, deckID: deckID)
            var deferredKeys = Set<String>()
            for row in selectedRows {
                guard let card = CSVRowValidator.card(from: row, mapping: mapping) else {
                    failures.append(.init(row: row, reason: String(localized: "質問・答えが空、2,000文字超過、または割り当て列が不足。"), retryable: false))
                    continue
                }
                let key = DraftRules.normalizedQuestion(card.draft.question)
                if duplicatePolicy == .update && deferredKeys.contains(key) {
                    failures.append(.init(row: row, reason: String(localized: "同じ質問の先行レコードが保存できなかったため、更新を保留しました。"), retryable: true))
                    continue
                }
                if let existing = known[key], duplicatePolicy != .keep {
                    if duplicatePolicy == .skip { skipped += 1; continue }
                    existing.answer = card.draft.answer
                    if mapping.reading != nil { existing.reading = card.reading }
                    if mapping.example != nil { existing.example = card.example }
                    if mapping.tags != nil { existing.tags = card.tags }
                    existing.updatedAt = Date()
                    do { try context.save(); updated += 1 }
                    catch { context.rollback(); deferredKeys.insert(key); failures.append(.init(row: row, reason: String(localized: "既存カードを更新できませんでした。"), retryable: true)) }
                } else {
                    let word = Word(question: card.draft.question, answer: card.draft.answer, deckID: deckID,
                                    sortOrder: order, reading: card.reading, example: card.example, tags: card.tags)
                    context.insert(word)
                    do { try context.save(); added += 1; order += 1; known[key] = word }
                    catch { context.rollback(); if duplicatePolicy == .update { deferredKeys.insert(key) }; failures.append(.init(row: row, reason: String(localized: "カードを保存できませんでした。"), retryable: true)) }
                }
                await Task.yield()
            }
            importing = false
        }
    }
}
