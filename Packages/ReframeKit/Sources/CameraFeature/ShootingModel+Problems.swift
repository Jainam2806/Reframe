import ReframeCore

extension ShootingModel {
    public enum Problem: Equatable, Sendable {
        /// The shot is safe on the phone, but Photos has to be allowed before it shows up there.
        case photosNotAllowed
        /// Shots from before are still only on the phone, as many as this.
        case waiting(Int, isAllowed: Bool)
        case notSaved
        /// The photo is in Photos, but its look or border could not be made.
        case savedPlain
        /// Neither the phone nor Photos could take it.
        case lost
        case notTaken

        /// Only Settings can help.
        var needsSettings: Bool {
            switch self {
            case .photosNotAllowed, .waiting(_, isAllowed: false): true
            default: false
            }
        }
    }
}

extension ShootingModel {
    /// Something is on this phone alone, so the corner with the last photo gets a mark.
    var holdsPhotosBack: Bool { waitsForPhotos || leftover > 0 }

    func note(_ waited: WaitingShots) {
        leftover = waited.left
        // The next photo that has to wait still says why, because these are from another day.
        if !waited.isNotAllowed, waited.saved > 0 || waited.left == 0 { waitsForPhotos = false }
        if waited.withoutLook > 0 { problem = .savedPlain }
    }

    /// Somebody tapped the mark and there is no photo to open. Tries once more, and says what keeps them here.
    /// - Returns: True when all of them are in Photos now.
    func bringLeftover() async -> Bool {
        let waited = await saver.saveWaiting(asking: true)
        note(waited)
        if waited.left > 0 { problem = .waiting(waited.left, isAllowed: !waited.isNotAllowed) }
        return waited.left == 0
    }
}
