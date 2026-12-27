import ReframeCore

/// The reason that somebody asked for, and the advice it was about.
struct Explanation: Equatable {
    let words: String
    let move: Move?
}

extension GuideModel {
    /// Why the advice on the screen is what it is. Nil when there is none, or when something else is said.
    var reason: Reason? {
        guard preferences.showsGuidance, notice == nil else { return nil }
        return isStraightening ? .horizonIsTilted : guidance.reason
    }

    /// Other advice needs its own place at once, and so does the light.
    var shownReason: String? {
        guard let explanation, reason != nil, explanation.move == guidance.advice?.move else { return nil }
        return explanation.words
    }

    /// Shows the reason where the advice was, for a moment. A second tap brings the advice back.
    /// - Returns: The words.
    @discardableResult
    func explain(for time: Duration = .seconds(3)) -> String? {
        let isShown = shownReason != nil
        explanationEnd?.cancel()
        explanation = nil
        guard !isShown, let reason else { return nil }
        let words = GuidanceWords.why(reason)
        explanation = Explanation(words: words, move: guidance.advice?.move)
        explanationEnd = Task {
            try? await Task.sleep(for: time)
            if !Task.isCancelled { explanation = nil }
        }
        return words
    }
}
