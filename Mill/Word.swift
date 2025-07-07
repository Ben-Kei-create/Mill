
import Foundation
import SwiftData

@Model
final class Word {
    var question: String
    var answer: String
    var createdAt: Date
    
    init(question: String, answer: String) {
        self.question = question
        self.answer = answer
        self.createdAt = Date()
    }
}
