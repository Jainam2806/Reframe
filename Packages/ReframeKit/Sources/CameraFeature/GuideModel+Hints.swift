import ReframeCore

extension GuideModel {
    /// What to do when nothing is found, for people who have not seen the guidance work yet.
    var hint: String? {
        guard isSearching else { return nil }
        if isDark, !preferences.isShootingProducts { return GuidanceWords.tooDark }
        if let copyHint, !preferences.isShootingProducts { return copyHint }
        if preferences.isShootingProducts { return preferences.hasLinedUp ? nil : "Point at a product" }
        return preferences.hasLinedUp ? GuidanceWords.nothingToSay : "Point at a person or a view"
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
