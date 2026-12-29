import Foundation
import SwiftData

@Model
final class Deck {
    var id: UUID
    var name: String
    var createdAt: Date

    init(name: String, id: UUID = UUID()) {
        self.id = id
        self.name = name
        self.createdAt = Date()
    }
}
