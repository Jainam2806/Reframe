import Foundation

/// Something that Reframe can do and nobody would find by looking at the screen.
public enum Lesson: String, CaseIterable, Codable, Sendable {
    // What fits a certain photo comes before what always fits.
    case difference, withMe, groupTimer, twoTaps, swipe
    /// Said beside advice, not after a photo.
    case why

    /// Short, because it is read in passing.
    public var words: String {
        switch self {
        case .difference: "See the difference"
        case .withMe: "Want to be in it too?"
        case .groupTimer: "The timer gets you in too"
        case .twoTaps: "Two taps follow one friend"
        case .swipe: "Swipe the picture for colours"
        case .why: "Tap the words to see why"
        }
    }

    public var symbol: String {
        switch self {
        case .difference: "arrow.left.arrow.right"
        case .withMe: "person.fill.badge.plus"
        case .groupTimer: "timer"
        case .twoTaps: "hand.tap"
        case .swipe: "hand.draw"
        case .why: "questionmark"
        }
    }
}

/// Teaches one thing at a time, right after a photo that it would have helped with.
///
/// Whoever has found something by themselves never hears about it, and nobody hears the same thing more than twice.
public struct Lessons: Codable, Equatable, Sendable {
    public struct Moment: Equatable, Sendable {
        public var side: CameraSide
        /// How many people the photo is about.
        public var people: Int
        /// Whether there is a picture from before the advice to show next to it.
        public var hasBefore: Bool

        public init(side: CameraSide = .back, people: Int = 0, hasBefore: Bool = false) {
            self.side = side
            self.people = people
            self.hasBefore = hasBefore
        }
    }

    private var photos = 0
    private var learned: Set<Lesson> = []
    private var said: [Lesson: Int] = [:]
    /// Photos when something was said last.
    private var lastSaid: Int?

    private static let mostTimes = 2
    /// The first photos are for the photos.
    private static let start = 3
    private static let rest = 8

    public init() {}

    /// Somebody did it, so there is nothing to teach.
    public mutating func learn(_ lesson: Lesson) { learned.insert(lesson) }

    /// Call after each photo.
    /// - Returns: What fits this moment. Call `say` when it was really shown.
    public mutating func photoTaken(_ moment: Moment) -> Lesson? {
        photos += 1
        // The proof that it works comes with the photo that shows it.
        if moment.hasBefore, !learned.contains(.difference) { return .difference }
        guard photos >= Self.start, lastSaid.map({ photos - $0 >= Self.rest }) ?? true else { return nil }
        // The ones that were never said come first.
        return Lesson.allCases.filter { lesson in
            !learned.contains(lesson) && said[lesson, default: 0] < Self.mostTimes && fits(lesson, moment)
        }
        .min { said[$0, default: 0] < said[$1, default: 0] }
    }

    /// Somebody hears advice for a while and does nothing. Perhaps it makes no sense to them.
    public var teachesWhy: Bool { !learned.contains(.why) && said[.why, default: 0] < Self.mostTimes }

    public mutating func say(_ lesson: Lesson) {
        said[lesson, default: 0] += 1
        guard lesson != .why else { return }
        lastSaid = photos
        // One look is enough to believe it.
        if lesson == .difference { learn(lesson) }
    }

    private func fits(_ lesson: Lesson, _ moment: Moment) -> Bool {
        switch lesson {
        case .difference, .why: false
        case .withMe: moment.side == .back && (1...2).contains(moment.people)
        case .groupTimer: moment.side == .back && moment.people >= 3
        case .twoTaps: moment.side == .back && moment.people >= 2
        case .swipe: true
        }
    }
}
