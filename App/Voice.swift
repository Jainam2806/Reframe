import AVFoundation
import ReframeCore
import SwiftUI
import UIKit

/// Speaks through the speaker. The silent switch keeps it quiet, because somebody set that for a reason.
@MainActor
final class Voice: CountdownVoice {
    private let speaker = Speaker()

    func say(_ words: String) {
        guard !UIAccessibility.isVoiceOverRunning else {
            AccessibilityNotification.Announcement(words).post()
            return
        }
        Task { [asked = ContinuousClock.now] in await speaker.say(words, asked: asked) }
    }

    func hush() { Task { await speaker.hush() } }
}

/// Away from the screen, because the first words can take the system a long moment, and the count must not wait.
private actor Speaker {
    private lazy var synthesizer = AVSpeechSynthesizer()
    private var hasSpoken = false

    func say(_ words: String, asked: ContinuousClock.Instant) {
        // Music goes on.
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
        let utterance = AVSpeechUtterance(string: words)
        utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        // A number that comes late is wrong.
        guard asked.duration(to: .now) < .seconds(1) else { return }
        hasSpoken = true
        synthesizer.speak(utterance)
    }

    func hush() {
        guard hasSpoken else { return }
        synthesizer.stopSpeaking(at: .immediate)
    }
}
