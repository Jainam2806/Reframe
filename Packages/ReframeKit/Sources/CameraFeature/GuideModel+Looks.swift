import ReframeCore

import struct Foundation.Date

extension GuideModel {
    public struct LookSwipe: Equatable, Sendable {
        public let isForward: Bool
        /// Tells two swipes in the same direction apart.
        let number: Int
    }

    /// Changes to the next look or back, without leaving the picture.
    func swipeLook(isForward: Bool) {
        // A stranger's thumb is no reason for black and white.
        guard !isHandedOver else { return }
        var next = preferences
        next.currentLook = next.currentLook.neighbour(isForward: isForward)
        next.hasSwipedLooks = true
        next.lessons.learn(.swipe)
        preferences = next
        // Words about a look are out of date now. Anything else may stay.
        if let notice, notice == lookNotice { self.notice = nil }
        lookSwipe = LookSwipe(isForward: isForward, number: (lookSwipe?.number ?? 0) + 1)
    }

    /// Says which look is on after a break and when the app opens. Somebody else may have changed it with a thumb, and
    /// a small dot is easy to miss. The same look is named once in half a day, because its owner knows it.
    /// - Parameter pause: How long nobody was here. Nil when the app was never left.
    func comeBack(after pause: Duration?, at date: Date = .now) {
        lastUse = .now
        let isNew = !hasOpened || pause.map { $0 > .seconds(60) } ?? false
        hasOpened = true
        // A dirty lens matters more.
        guard isNew, notice == nil, preferences.currentLook != .natural, !isHandedOver else { return }
        let (look, named) = (preferences.currentLook, preferences.namedLook)
        if let named, named.id == look.id, abs(date.timeIntervalSince(named.date)) < 43_200 { return }
        preferences.namedLook = CameraPreferences.NamedLook(id: look.id, date: date)
        let words = "Look: \(look.name)"
        lookNotice = words
        tell(words, for: .seconds(2.5))
    }

    func pickLook(_ look: FilmLook) {
        preferences.currentLook = look
        lookNotice = look.name
        hasPickedLook = true
        tell(look.name)
    }

    /// The row of looks was closed. Until the first swipe, that is the moment to mention the quicker way.
    func looksClosed() {
        guard hasPickedLook, !preferences.hasSwipedLooks else { return }
        let words = "Swipe the picture to change it"
        lookNotice = words
        tell(words, for: .seconds(2.5))
    }
}
