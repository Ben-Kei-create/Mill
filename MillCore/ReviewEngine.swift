import Foundation

public enum ReviewDirection: String, Codable, CaseIterable, Hashable {
    case forward, reverse
}

public enum ReviewRating: String, Codable, CaseIterable {
    case again, hard, correct
}

public enum LearningState: Equatable {
    case new, learning, established
}

public struct ReviewKey: Hashable, Codable {
    public let cardID: UUID
    public let direction: ReviewDirection

    public init(cardID: UUID, direction: ReviewDirection) {
        self.cardID = cardID
        self.direction = direction
    }
}

public struct ReviewCandidate {
    public let id: UUID
    public let importance: Int
    public init(id: UUID, importance: Int) { self.id = id; self.importance = importance }
}

/// Immutable evidence for a rating. History is independent of card edits and filters.
public struct ReviewEntry: Equatable, Codable {
    public let id: UUID
    public let sessionID: UUID
    public let key: ReviewKey
    public let rating: ReviewRating
    public let reviewedAt: Date
    public let dueAt: Date
    public let intervalDays: Int

    public init(id: UUID = UUID(), sessionID: UUID, key: ReviewKey, rating: ReviewRating,
                reviewedAt: Date, dueAt: Date, intervalDays: Int) {
        self.id = id; self.sessionID = sessionID; self.key = key; self.rating = rating
        self.reviewedAt = reviewedAt; self.dueAt = dueAt; self.intervalDays = intervalDays
    }
}

public struct ReviewSession: Equatable, Codable {
    public let id: UUID
    public let direction: ReviewDirection
    public let cardIDs: [UUID]
    public init(id: UUID = UUID(), direction: ReviewDirection, cardIDs: [UUID]) {
        self.id = id; self.direction = direction; self.cardIDs = cardIDs
    }

    /// A saved plan need not maintain a second, crash-prone progress counter.
    /// Recover from committed ratings and ignore trashed or deleted cards.
    public func pending(availableIDs: Set<UUID>, history: [ReviewEntry]) -> [UUID] {
        let done = Set(history.filter { $0.sessionID == id && $0.key.direction == direction }.map(\.key.cardID))
        return cardIDs.filter { availableIDs.contains($0) && !done.contains($0) }
    }
}

public enum ReviewEngine {
    /// Planning estimate only; does not impose a timer on the learner.
    public static func estimatedMinutes(cardCount: Int) -> Int {
        guard cardCount > 0 else { return 0 }
        return (cardCount - 1) / 4 + 1
    }

    public static func latest(_ history: [ReviewEntry], for key: ReviewKey) -> ReviewEntry? {
        history.lazy.filter { $0.key == key }.max(by: chronological)
    }

    /// Index each direction once without allocating an array for every card.
    /// Equal dates retain the same stable ID tie-break as individual lookup.
    public static func latestByKey(_ history: [ReviewEntry]) -> [ReviewKey: ReviewEntry] {
        var latest: [ReviewKey: ReviewEntry] = [:]
        for entry in history {
            if let previous = latest[entry.key], !chronological(previous, entry) { continue }
            latest[entry.key] = entry
        }
        return latest
    }

    public static func state(_ entry: ReviewEntry?) -> LearningState {
        guard let entry else { return .new }
        return entry.rating == .correct && entry.intervalDays >= 7 ? .established : .learning
    }

    private static func chronological(_ a: ReviewEntry, _ b: ReviewEntry) -> Bool {
        if a.reviewedAt != b.reviewedAt { return a.reviewedAt < b.reviewedAt }
        return a.id.uuidString < b.id.uuidString
    }

    public static func rate(key: ReviewKey, sessionID: UUID, rating: ReviewRating, history: [ReviewEntry],
                            now: Date, calendar: Calendar) -> ReviewEntry {
        let last = latest(history, for: key)
        let sameDayFailures = history.filter { $0.key == key && $0.rating == .again && calendar.isDate($0.reviewedAt, inSameDayAs: now) }.count
        let interval: Int
        let due: Date
        switch rating {
        case .again:
            interval = 0
            // A second or later lapse on the same local day earns an earlier retry.
            due = now.addingTimeInterval(sameDayFailures == 0 ? 10 * 60 : 3 * 60)
        case .hard:
            interval = max(1, min(90, (last?.intervalDays ?? 0) / 2))
            due = calendar.date(byAdding: .day, value: interval, to: now) ?? now.addingTimeInterval(Double(interval) * 86400)
        case .correct:
            interval = min(90, max(1, min(90, last?.intervalDays ?? 0) * 2))
            due = calendar.date(byAdding: .day, value: interval, to: now) ?? now.addingTimeInterval(Double(interval) * 86400)
        }
        return ReviewEntry(sessionID: sessionID, key: key, rating: rating, reviewedAt: now, dueAt: due, intervalDays: interval)
    }

    public static func newCountToday(history: [ReviewEntry], now: Date, calendar: Calendar) -> Int {
        var firstByKey: [ReviewKey: ReviewEntry] = [:]
        for entry in history {
            if let previous = firstByKey[entry.key], !chronological(entry, previous) { continue }
            firstByKey[entry.key] = entry
        }
        return firstByKey.values.filter { calendar.isDate($0.reviewedAt, inSameDayAs: now) }.count
    }

    /// Oldest due first, then importance and ID. Independent of input ordering.
    /// Future cards are never added just to fill the session. The new-card limit
    /// is shared across directions, with each direction treated as its own skill.
    public static func plan(candidates: [ReviewCandidate], direction: ReviewDirection, history: [ReviewEntry],
                            now: Date, calendar: Calendar, dailyNewLimit: Int, sessionLimit: Int = 20) -> [UUID] {
        guard sessionLimit > 0 else { return [] }
        let latestByKey = Self.latestByKey(history)
        var due: [(ReviewCandidate, Date)] = []
        var fresh: [ReviewCandidate] = []
        var seen = Set<UUID>()
        for candidate in candidates where seen.insert(candidate.id).inserted {
            let key = ReviewKey(cardID: candidate.id, direction: direction)
            if let last = latestByKey[key] {
                if last.dueAt <= now { due.append((candidate, last.dueAt)) }
            } else { fresh.append(candidate) }
        }
        func priority(_ a: ReviewCandidate, _ b: ReviewCandidate) -> Bool {
            if a.importance != b.importance { return a.importance > b.importance }
            return a.id.uuidString < b.id.uuidString
        }
        due.sort { $0.1 != $1.1 ? $0.1 < $1.1 : priority($0.0, $1.0) }
        fresh.sort(by: priority)
        let newAllowance = max(0, max(0, dailyNewLimit) - newCountToday(history: history, now: now, calendar: calendar))
        return Array((due.map { $0.0.id } + fresh.prefix(newAllowance).map(\.id)).prefix(sessionLimit))
    }
}
