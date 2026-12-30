import Foundation

public enum CSVImportError: Error, Equatable, LocalizedError {
    case unsupportedEncoding, malformedQuote(record: Int), tooManyRecords, tooManyColumns(record: Int), tooFewColumns, empty, tooLarge
    public var errorDescription: String? {
        switch self {
        case .unsupportedEncoding: return "文字コードを読み取れません。UTF-8またはBOM付きUTF-16で保存してください。"
        case .malformedQuote(let record): return "レコード\(record)の引用符が正しく閉じられていません。"
        case .tooManyRecords: return "1回に読み込めるのは最大2,000データ行です。ファイルを分割してください。"
        case .tooManyColumns(let record): return "レコード\(record)が64列を超えています。必要な列だけに絞ってください。"
        case .tooFewColumns: return "質問と答えに対応する2列以上が必要です。"
        case .empty: return "CSVが空です。"
        case .tooLarge: return "CSVは2MB以下に分割してください。"
        }
    }
}

public struct CSVRow: Equatable, Identifiable {
    public let id: Int
    public let cells: [String]
    public init(id: Int, cells: [String]) { self.id = id; self.cells = cells }
}

public enum CSVParser {
    public static let byteLimit = 2_000_000
    public static func parse(_ data: Data) throws -> [CSVRow] {
        guard data.count <= byteLimit else { throw CSVImportError.tooLarge }
        var bytes = data
        var encoding = String.Encoding.utf8
        if bytes.starts(with: [0xEF, 0xBB, 0xBF]) { bytes.removeFirst(3) }
        else if bytes.starts(with: [0xFF, 0xFE]) { bytes.removeFirst(2); encoding = .utf16LittleEndian }
        else if bytes.starts(with: [0xFE, 0xFF]) { bytes.removeFirst(2); encoding = .utf16BigEndian }
        guard let text = String(data: bytes, encoding: encoding), !text.contains("\0") else { throw CSVImportError.unsupportedEncoding }
        // Character iteration recognizes CRLF as a grapheme; treat all three
        // line-ending variants consistently, including inside quoted fields.
        enum State { case start, plain, quoted, afterQuote }
        var state = State.start
        var cells: [String] = [], rows: [CSVRow] = []
        var cell = ""
        var number = 1
        func finishCell() throws {
            guard cells.count < 64 else { throw CSVImportError.tooManyColumns(record: number) }
            cells.append(cell); cell = ""; state = .start
        }
        func finishRow() throws {
            try finishCell()
            if cells.contains(where: { !$0.isEmpty }) {
                guard rows.count < 2001 else { throw CSVImportError.tooManyRecords }
                rows.append(CSVRow(id: number, cells: cells))
            }
            cells = []; number += 1
        }
        for ch in text {
            let lineEnding = ch == "\n" || ch == "\r" || ch == "\r\n"
            switch state {
            case .start:
                if ch == "\"" { state = .quoted }
                else if ch == "," { try finishCell() }
                else if lineEnding { try finishRow() }
                else { cell.append(ch); state = .plain }
            case .plain:
                if ch == "\"" { throw CSVImportError.malformedQuote(record: number) }
                else if ch == "," { try finishCell() }
                else if lineEnding { try finishRow() }
                else { cell.append(ch) }
            case .quoted:
                if ch == "\"" { state = .afterQuote }
                else { cell.append(lineEnding ? "\n" : ch) }
            case .afterQuote:
                if ch == "\"" { cell.append(ch); state = .quoted }
                else if ch == "," { try finishCell() }
                else if lineEnding { try finishRow() }
                else { throw CSVImportError.malformedQuote(record: number) }
            }
        }
        if state == .quoted { throw CSVImportError.malformedQuote(record: number) }
        if !cells.isEmpty || !cell.isEmpty || state != .start { try finishRow() }
        guard !rows.isEmpty else { throw CSVImportError.empty }
        return rows
    }
}

public struct CSVMapping: Equatable {
    public var question: Int
    public var answer: Int
    public var reading: Int?
    public var example: Int?
    public var tags: Int?
    public init(question: Int = 0, answer: Int = 1, reading: Int? = nil, example: Int? = nil, tags: Int? = nil) {
        self.question = question; self.answer = answer; self.reading = reading; self.example = example; self.tags = tags
    }
    public var isValid: Bool {
        let columns = [question, answer] + [reading, example, tags].compactMap { $0 }
        return columns.allSatisfy { $0 >= 0 } && Set(columns).count == columns.count
    }
}

public struct ImportedCard: Equatable {
    public let draft: CardDraft
    public let reading: String?
    public let example: String?
    public let tags: String?
}

public enum CSVRowValidator {
    public static func card(from row: CSVRow, mapping: CSVMapping) -> ImportedCard? {
        guard mapping.isValid, row.cells.indices.contains(mapping.question), row.cells.indices.contains(mapping.answer) else { return nil }
        let draft = CardDraft(question: row.cells[mapping.question], answer: row.cells[mapping.answer])
        guard draft.isValid else { return nil }
        let optionalIndices = [mapping.reading, mapping.example, mapping.tags].compactMap { $0 }
        guard optionalIndices.allSatisfy(row.cells.indices.contains) else { return nil }
        func field(_ index: Int?) -> String? { index.flatMap { DraftRules.optionalText(row.cells[$0]) } }
        return ImportedCard(draft: draft, reading: field(mapping.reading), example: field(mapping.example),
                            tags: field(mapping.tags).flatMap { DraftRules.optionalText(DraftRules.normalizedTags($0).joined(separator: ", ")) })
    }
}
