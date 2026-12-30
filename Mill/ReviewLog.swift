import Foundation
import SwiftData
import MillCore

@Model
final class ReviewLog {
    var id: UUID
    var sessionID: UUID
    var cardID: UUID
    var direction: String
    var rating: String
    var reviewedAt: Date
    var dueAt: Date
    var intervalDays: Int

    init(_ entry: ReviewEntry) {
        id = entry.id; sessionID = entry.sessionID; cardID = entry.key.cardID
        direction = entry.key.direction.rawValue; rating = entry.rating.rawValue
        reviewedAt = entry.reviewedAt; dueAt = entry.dueAt; intervalDays = entry.intervalDays
    }

    var entry: ReviewEntry? {
        guard let direction = ReviewDirection(rawValue: self.direction), let rating = ReviewRating(rawValue: self.rating) else { return nil }
        return ReviewEntry(id: id, sessionID: sessionID, key: ReviewKey(cardID: cardID, direction: direction),
                           rating: rating, reviewedAt: reviewedAt, dueAt: dueAt, intervalDays: intervalDays)
    }
}
