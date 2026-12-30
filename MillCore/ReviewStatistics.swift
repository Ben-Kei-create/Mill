import Foundation

public enum ReviewPeriod: String, CaseIterable {
    case week, month, all
    public var days: Int? { self == .week ? 7 : self == .month ? 30 : nil }
}

public struct ReviewDay: Identifiable, Equatable {
    public let date: Date
    public let correct: Int
    public let hard: Int
    public let again: Int
    public var id: Date { date }
    public var total: Int { correct + hard + again }
    public var correctRate: Double? { total == 0 ? nil : Double(correct) / Double(total) }
}

public struct WeakCardStat: Identifiable, Equatable {
    public let id: UUID
    public let count: Int
}

public enum ReviewStatistics {
    public static func filtered(_ entries: [ReviewEntry], period: ReviewPeriod, now: Date, calendar: Calendar) -> [ReviewEntry] {
        let start = period.days.flatMap { calendar.date(byAdding: .day, value: 1 - $0, to: calendar.startOfDay(for: now)) }
        return entries.filter { entry in entry.reviewedAt <= now && (start.map { entry.reviewedAt >= $0 } ?? true) }
    }
    public static func days(_ entries: [ReviewEntry], period: ReviewPeriod, now: Date, calendar: Calendar) -> [ReviewDay] {
        let grouped = Dictionary(grouping: filtered(entries, period: period, now: now, calendar: calendar), by: { calendar.startOfDay(for: $0.reviewedAt) })
        return grouped.keys.sorted(by: >).map { date in
            let rows = grouped[date] ?? []
            return ReviewDay(date: date, correct: rows.filter { $0.rating == .correct }.count,
                             hard: rows.filter { $0.rating == .hard }.count, again: rows.filter { $0.rating == .again }.count)
        }
    }
    /// A streak remains active until the end of today, even before today's first answer.
    public static func streak(_ entries: [ReviewEntry], now: Date, calendar: Calendar) -> Int {
        let dates = Set(entries.filter { $0.reviewedAt <= now }.map { calendar.startOfDay(for: $0.reviewedAt) })
        var day = calendar.startOfDay(for: now)
        if !dates.contains(day), let yesterday = calendar.date(byAdding: .day, value: -1, to: day) { day = yesterday }
        var count = 0
        while dates.contains(day) {
            count += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: day), previous < day else { break }
            day = previous
        }
        return count
    }
    public static func dueCount(cardIDs: Set<UUID>, entries: [ReviewEntry], now: Date) -> Int {
        Dictionary(grouping: entries.filter { cardIDs.contains($0.key.cardID) && $0.reviewedAt <= now }, by: \.key).filter { key, rows in
            ReviewEngine.latest(rows, for: key).map { $0.dueAt <= now } ?? false
        }.count
    }
    public static func weakKeys(_ entries: [ReviewEntry], direction: ReviewDirection) -> Set<UUID> {
        Set(Dictionary(grouping: entries.filter { $0.key.direction == direction }, by: \.key).compactMap { key, rows in
            guard let last = ReviewEngine.latest(rows, for: key), last.rating != .correct else { return nil }
            return key.cardID
        })
    }
    public static func misses(_ entries: [ReviewEntry], activeIDs: Set<UUID>, limit: Int = 10) -> [WeakCardStat] {
        guard limit > 0 else { return [] }
        let grouped = Dictionary(grouping: entries.filter { activeIDs.contains($0.key.cardID) && $0.rating == .again }, by: { $0.key.cardID })
        let stats: [WeakCardStat] = grouped.map { pair in
            WeakCardStat(id: pair.key, count: pair.value.count)
        }
        let sorted = stats.sorted { (lhs: WeakCardStat, rhs: WeakCardStat) -> Bool in
            if lhs.count != rhs.count { return lhs.count > rhs.count }
            return lhs.id.uuidString < rhs.id.uuidString
        }
        return Array(sorted.prefix(limit))
    }
    public static func establishedCount(cardIDs: Set<UUID>, entries: [ReviewEntry], direction: ReviewDirection) -> Int {
        Dictionary(grouping: entries.filter { cardIDs.contains($0.key.cardID) && $0.key.direction == direction }, by: \.key).filter { key, rows in
            ReviewEngine.state(ReviewEngine.latest(rows, for: key)) == .established
        }.count
    }
    /// Correct only the latest entry in its direction. Preserve identity and original time;
    /// recompute the schedule from earlier evidence. A later entry is never rewritten.
    public static func corrected(_ entry: ReviewEntry, rating: ReviewRating, history: [ReviewEntry], calendar: Calendar) -> ReviewEntry? {
        guard ReviewEngine.latest(history, for: entry.key)?.id == entry.id else { return nil }
        let preceding = history.filter { $0.id != entry.id && $0.reviewedAt <= entry.reviewedAt }
        let replacement = ReviewEngine.rate(key: entry.key, sessionID: entry.sessionID, rating: rating, history: preceding, now: entry.reviewedAt, calendar: calendar)
        return ReviewEntry(id: entry.id, sessionID: entry.sessionID, key: entry.key, rating: rating, reviewedAt: entry.reviewedAt, dueAt: replacement.dueAt, intervalDays: replacement.intervalDays)
    }
}

/// Separate from answer logs: time actually spent in an active foreground review screen.
public struct StudyTimeLedger: Codable, Equatable {
    public private(set) var secondsByDay: [Date: Double] = [:]
    public init() {}
    public mutating func add(from start: Date, to end: Date, calendar: Calendar) {
        guard end > start else { return }
        var cursor = start
        while cursor < end {
            let day = calendar.startOfDay(for: cursor)
            guard let nextDay = calendar.date(byAdding: .day, value: 1, to: day), nextDay > cursor else { break }
            let next = min(end, nextDay)
            secondsByDay[day, default: 0] += next.timeIntervalSince(cursor)
            cursor = next
        }
    }
    public func recentSeconds(days: Int, now: Date, calendar: Calendar) -> Int {
        guard days > 0, let start = calendar.date(byAdding: .day, value: 1 - days, to: calendar.startOfDay(for: now)) else { return 0 }
        return Int(secondsByDay.filter { $0.key >= start && $0.key <= now }.values.reduce(0,+))
    }
}
