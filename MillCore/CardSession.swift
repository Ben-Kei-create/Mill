import Foundation

/// The active card is identified by its store ID, never by a mutable array index.
/// Revealing and advancing are deliberately separate, idempotent actions.
public struct CardSession<ID: Hashable>: Equatable {
    public private(set) var currentID: ID?
    public private(set) var isAnswerVisible = false

    public init() {}

    public mutating func reconcile(with ids: [ID]) {
        if let currentID, ids.contains(currentID) { return }
        currentID = ids.first
        isAnswerVisible = false
    }

    @discardableResult
    public mutating func reveal(id: ID) -> Bool {
        guard currentID == id, !isAnswerVisible else { return false }
        isAnswerVisible = true
        return true
    }

    @discardableResult
    public mutating func advance(from id: ID, in ids: [ID]) -> Bool {
        guard currentID == id, isAnswerVisible,
              let index = ids.firstIndex(of: id) else { return false }
        currentID = ids[(index + 1) % ids.count]
        isAnswerVisible = false
        return true
    }
}

public struct CardDraft: Equatable {
    public static let maximumLength = 2000
    public let question: String
    public let answer: String

    public init(question: String, answer: String) {
        self.question = question.trimmingCharacters(in: .whitespacesAndNewlines)
        self.answer = answer.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public var isValid: Bool { !question.isEmpty && !answer.isEmpty && !exceedsLimit }
    public var exceedsLimit: Bool { question.count > Self.maximumLength || answer.count > Self.maximumLength }
}
