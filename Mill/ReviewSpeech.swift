import AVFoundation
import SwiftUI

/// Only speaks explicitly supplied visible text. No networking and no automatic playback.
final class ReviewSpeech: ObservableObject {
    private let synthesizer = AVSpeechSynthesizer()

    func speak(_ visibleText: String, language: String, speed: Double) {
        stop()
        guard !visibleText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let utterance = AVSpeechUtterance(string: visibleText)
        if language != "system" {
            utterance.voice = AVSpeechSynthesisVoice(language: language)
        }
        utterance.rate = max(AVSpeechUtteranceMinimumSpeechRate,
                             min(AVSpeechUtteranceMaximumSpeechRate, AVSpeechUtteranceDefaultSpeechRate * Float(speed)))
        synthesizer.speak(utterance)
    }

    func stop() {
        if synthesizer.isSpeaking || synthesizer.isPaused {
            synthesizer.stopSpeaking(at: .immediate)
        }
    }
}
