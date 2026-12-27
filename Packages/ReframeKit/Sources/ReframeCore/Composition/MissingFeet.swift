extension Composer {
    /// Asks for room while the feet of someone are missing who is in the picture from head to shin.
    ///
    /// How far the feet are away is only a guess, because nobody knows how tall somebody is in faces. Whether they are
    /// there is not: the body then ends above the edge of the picture. So this goes on until it does.
    static func bringBackFeet(
        of subject: Subject,
        after previous: FrameSuggestion.Choices?,
        pictureRatio: Double,
        advice: inout SizeAdvice,
        tuning: Tuning
    ) {
        guard subject.kind == .people, advice.choices.isCutOff else { return }
        let slack = previous?.losesFeet == true ? 1 - tuning.stubbornness : 1
        let cut = subject.people.filter { person in
            guard person.box.maxY >= tuning.cutBelow - (previous?.losesFeet == true ? 0.02 : 0) else { return false }
            return showsLegs(person, slack: slack, pictureRatio: pictureRatio, tuning: tuning)
        }
        // Between friends who are half in the picture, one of whom more is seen has not lost anything.
        let atTheBottom = subject.people.filter { $0.box.maxY >= tuning.cutBelow - 0.02 }.count
        guard !cut.isEmpty,
            cut.count * 2 >= atTheBottom + (previous?.losesFeet == true ? 0 : 1) || cut.count == atTheBottom
        else { return }
        let feet =
            cut.map { person in
                max(person.box.y + person.stature, person.box.maxY)
            }.max() ?? 1
        let top = cut.map(\.box.y).min() ?? 0
        let needed = (feet - top) / tuning.tallestPerson
        let wasTooClose = previous?.isTooClose == true
        var isTooClose = needed > (wasTooClose ? tuning.fits.lowerBound : tuning.fits.upperBound)
        if isTooClose, !wasTooClose {
            let isLong = cut.contains { $0.box.height > $0.box.width * pictureRatio * tuning.longBody }
            let spare = (subject.people.map(\.box.y).min() ?? 0) - tuning.headroom
            // Between the top of a temple and their shoes there may be no room for less than a step.
            let needsMore = subject.viewTop.map { feet - $0 > 1 - tuning.roomAboveViews - tuning.edgeRoom } ?? false
            if !needsMore, spare > (isLong ? tuning.roomAbove.upperBound : tuning.roomAbove.lowerBound) {
                isTooClose = false
            }
        }
        let wanted = max(isTooClose ? tuning.roomForFeet : 1, advice.scale, isTooClose ? needed : 1)
        advice.scale = min(wanted, tuning.scaleLimits.upperBound)
        advice.needsRoom = advice.needsRoom || isTooClose
        advice.choices.isTooClose = isTooClose
        advice.feet = feet
        advice.choices.losesFeet = true
        advice.choices.lacksFeet = cut.contains { $0.box.maxY >= tuning.runsOut }
    }

    /// - Parameter slack: Below 1 for somebody whose feet were missing a moment ago.
    private static func showsLegs(_ person: Person, slack: Double, pictureRatio: Double, tuning: Tuning) -> Bool {
        let shape = person.box.height / (person.box.width * pictureRatio)
        // Half a person looks twice as long.
        let isCutAtTheSide = person.box.x < 0.02 || person.box.maxX > 0.98
        guard let face = person.face else {
            let limits = tuning.longBodyFromBehind
            return slack < 1 ? shape >= limits.lowerBound : shape >= limits.upperBound && !isCutAtTheSide
        }
        let faces = person.box.height / face.height
        return faces >= tuning.showsLegs * slack
            || faces >= tuning.showsShortLegs * slack && shape >= tuning.longBody * slack && !isCutAtTheSide
    }
}
