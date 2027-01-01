import ReframeCore

extension GuideModel {
    /// How many people a photo that is taken now is about. Nil when nobody has looked, or not for long enough.
    var peopleInView: Int? {
        guard preferences.showsGuidance else { return nil }
        let knowsTheView = guidance.subject != nil || guidance.advice != nil || guidance.isAligned || isSearching
        return knowsTheView ? guidance.people : nil
    }

    /// Offers something after a photo that it fits, at most once each time the app is used.
    /// - Parameters:
    ///   - pause: Whoever took the photo looks at it first, and hears about closed eyes first.
    ///   - canShow: Asked again after the pause. What nobody could see was not said.
    func teach(
        after shot: TakenPhoto,
        pause: Duration = .seconds(1.5),
        canShow: @escaping @MainActor () -> Bool = { true }
    ) {
        endLesson()
        // A stranger with the phone has one thing to do.
        guard preferences.showsGuidance, !preferences.isShootingProducts, !isHandedOver else { return }
        let moment = Lessons.Moment(side: shot.side, people: shot.people ?? 0, hasBefore: shot.before != nil)
        guard let next = preferences.lessons.photoTaken(moment), !hasTaught else { return }
        teaching = Task {
            try? await Task.sleep(for: pause)
            // Photos may be asking for access just now, or the photo is open.
            for _ in 0..<20 where !Task.isCancelled && !(canShow() && notice == nil) {
                try? await Task.sleep(for: .milliseconds(500))
            }
            guard !Task.isCancelled, canShow(), notice == nil, !isHandedOver, copied == nil else { return }
            hasTaught = true
            preferences.lessons.say(next)
            lesson = next
            try? await Task.sleep(for: lessonTime)
            if !Task.isCancelled { lesson = nil }
        }
    }

    /// Advice has stood for a while. The reason helps some people, and others only need to know that they may shoot.
    func noteStuck(_ isStuck: Bool) {
        // What nobody could see was not said.
        let isFree = notice == nil && lesson == nil && !isHandedOver && preferences.showsGuidance && warning == nil
        guard isStuck, isFree, preferences.lessons.teachesWhy else {
            besideAdvice = isStuck ? GuidanceWords.anyway : nil
            return
        }
        preferences.lessons.say(.why)
        besideAdvice = Lesson.why.words
    }

    func endLesson() {
        teaching?.cancel()
        teaching = nil
        if lesson != nil { lesson = nil }
    }

    func learn(_ lesson: Lesson) {
        var lessons = preferences.lessons
        lessons.learn(lesson)
        // Saving costs a little, and most of the time there is no news.
        if lessons != preferences.lessons { preferences.lessons = lessons }
    }
}
