import Foundation

/// One optional, calendar-local daily reminder. No card text in notification payloads.
public struct ReviewReminderPlan: Equatable {
    public static let identifier = "mill.review.daily.v1"
    public let hour: Int
    public let minute: Int
    public let deckID: UUID?

    public init?(hour: Int, minute: Int, deckID: UUID?) {
        guard (0..<24).contains(hour), (0..<60).contains(minute) else { return nil }
        self.hour = hour
        self.minute = minute
        self.deckID = deckID
    }

    public var dateComponents: DateComponents { DateComponents(hour: hour, minute: minute) }
    public var route: String { deckID?.uuidString ?? "all" }
    public static func validRoute(_ route: String) -> Bool { route == "all" || UUID(uuidString: route) != nil }
    public static func sessionStorageKey(_ route: String) -> String {
        "review.session.reminder.v1." + (UUID(uuidString: route)?.uuidString ?? "all")
    }
}
