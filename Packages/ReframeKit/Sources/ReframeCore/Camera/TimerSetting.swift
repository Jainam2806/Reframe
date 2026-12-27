/// How long the camera waits after the press.
public enum TimerSetting: Int, CaseIterable, Sendable {
    case off = 0
    /// To hold the phone still, or for an arm that needs a moment.
    case short = 3
    /// To run around the phone and stand with the others.
    case long = 10

    public var next: TimerSetting {
        switch self {
        case .off: .short
        case .short: .long
        case .long: .off
        }
    }
}

/// The one thing to tell people who stand in front of the camera and cannot see the screen.
///
/// It names what to do and not left or right, because nobody knows whose left is meant.
public enum CallOut: Equatable, Sendable {
    case closerTogether
    case moreToTheMiddle

    public var words: String {
        switch self {
        case .closerTogether: "Closer together"
        case .moreToTheMiddle: "More to the middle"
        }
    }
}

extension Subject {
    /// How many faces are large enough to see their eyes.
    var readableFaces: Int { people.filter { ($0.face?.width ?? 0) >= BlinkCheck.smallestFace }.count }

    /// Nil when everybody is in the picture.
    var callOut: CallOut? {
        guard kind == .people else { return nil }
        let isOut = people.contains { person in
            guard min(person.box.x, 1 - person.box.maxX) <= 0.012 else { return false }
            // Shoulders run out of every close photo. Half a face is what nobody wants.
            guard let face = person.face else { return people.count > 1 && person.box.maxY < 0.95 }
            return min(face.x, 1 - face.maxX) < face.width * 0.1
        }
        guard isOut else { return nil }
        return people.count > 1 ? .closerTogether : .moreToTheMiddle
    }
}

/// Counts down so that people hear it. Nothing is said while the phone is silenced.
public protocol CountdownVoice: Sendable {
    @MainActor func say(_ words: String)
    /// Stops in the middle of a word.
    @MainActor func hush()
}
