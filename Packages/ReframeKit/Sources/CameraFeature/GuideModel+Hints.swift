import ReframeCore

extension GuideModel {
    /// How the zoom can fix a size that is wrong, so that a tap on the words is enough.
    struct SizeFix: Equatable {
        /// How much more of the view the better frame takes in. Under 1 means less.
        var share: Double
        /// The zoom that this was measured at. A second tap on the same advice then changes nothing.
        var zoom: Double
    }

    struct SpokenNotice: Equatable {
        let words: String
        let number: Int
    }

    var isGuiding: Bool { preferences.showsGuidance && !isQuiet }

    /// Whether to say when somebody blinked. Without guidance nobody wants words, and products have no eyes.
    /// A break from the words still wants a photo with open eyes.
    var watchesEyes: Bool { preferences.showsGuidance && !preferences.isShootingProducts }

    /// Every product needs its marks, and a stranger with the phone needs the words.
    var canBeQuiet: Bool { isGuiding && !preferences.isShootingProducts && !isHandedOver }

    /// Somebody wants to shoot without being told anything. It ends with a tap, or the next time the app is used, so
    /// nobody loses the guidance for good.
    func beQuiet() {
        guard canBeQuiet else { return }
        isQuiet = true
        endLesson()
        tellAloud("Quiet until next time", for: .seconds(1.2))
    }

    func speakAgain() {
        isQuiet = false
        tellAloud("Advice is back", for: .seconds(1.2))
    }

    /// For VoiceOver, after it has said that the photo is right.
    var spokenHint: String? { isGuiding ? GuidanceWords.spokenBeside(guidance) : nil }

    func sayWho() {
        let words = peopleInView.map(GuidanceWords.people) ?? "Still looking"
        tellAloud(words, for: .seconds(1.5))
    }

    /// What to do when nothing is found, for people who have not seen the guidance work yet.
    var hint: String? {
        guard isSearching else { return nil }
        if isDark, !preferences.isShootingProducts { return GuidanceWords.tooDark }
        if let copyHint, !preferences.isShootingProducts { return copyHint }
        if preferences.isShootingProducts { return preferences.hasLinedUp ? nil : "Point at a product" }
        guard preferences.hasLinedUp else { return "Point at a person or a view" }
        // A comfort for a moment. After that it would be one more thing to read.
        return hasComforted ? nil : GuidanceWords.nothingToSay
    }

    /// - Parameter light: 0 to 1, or nil when nobody looked. The front camera is never asked.
    func note(light: Double?, side: CameraSide) {
        // Between the two it stays as it was, so a lamp that flickers does not change the words.
        if side == .front || light.map({ $0 > LightFacts.dark * 1.3 }) == true {
            if isDark { isDark = false }
        } else if let light, light < LightFacts.dark, !isDark {
            isDark = true
        }
    }
}
