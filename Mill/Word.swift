import Foundation
import SwiftData

/// Existing question, answer and creation date remain unchanged.
/// New properties are optional to permit additive migration of older stores.
@Model
final class Word {
    var question: String
    var answer: String
    var createdAt: Date
    var stableID: UUID?
    var deckID: UUID?
    var updatedAt: Date?
    var reading: String?
    var example: String?
    var tags: String?
    var importance: Int?
    var sortOrder: Int?
    var deletedAt: Date?

    init(question: String, answer: String, deckID: UUID? = nil,
         sortOrder: Int? = nil, reading: String? = nil, example: String? = nil,
         tags: String? = nil, importance: Int = 0) {
        self.question = question
        self.answer = answer
        self.createdAt = Date()
        self.stableID = UUID()
        self.deckID = deckID
        self.updatedAt = createdAt
        self.reading = reading
        self.example = example
        self.tags = tags
        self.importance = importance
        self.sortOrder = sortOrder
    }
}
