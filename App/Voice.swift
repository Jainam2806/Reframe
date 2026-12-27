import AVFoundation
import ReframeCore
import SwiftUI
import UIKit

/// Speaks through the speaker. The silent switch keeps it quiet, because somebody set that for a reason.
@MainActor
final class Voice: CountdownVoice {
    private let synthesizer = AVSpeechSynthesizer()

    func say(_ words: String) {
        guard !UIAccessibility.isVoiceOverRunning else {
            AccessibilityNotification.Announcement(words).post()
            return
        }
        // Music goes on.
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
        let utterance = AVSpeechUtterance(string: words)
        utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        synthesizer.speak(utterance)
    }

    func hush() { synthesizer.stopSpeaking(at: .immediate) }
}
