import ReframeCore

extension ShootingModel {
    /// The newest one that is saved.
    public var lastShot: TakenPhoto? { roll.last { !$0.isSpare } }

    func keepInRoll(_ shot: TakenPhoto) {
        if !shot.isSpare { arrivals += 1 }
        // A press that came later can be finished first.
        roll.insert(shot, at: roll.firstIndex { $0.id > shot.id } ?? roll.endIndex)
        if roll.count > Self.longestRoll { roll.removeFirst() }
    }

    /// Saves another version of a photo that is in Photos already. The original is there, so this one goes alone.
    /// - Returns: False when it could not be made or saved.
    func save(_ shot: TakenPhoto, as finish: PhotoFinish) async -> Bool {
        guard let data = await finisher?.version(of: shot.photo.file.data, as: finish, longestSide: nil) else {
            return false
        }
        var file = PhotoFile(data: data)
        file.place = shot.place
        // It is finished already, and only has to land in the same place.
        var album: PhotoFinish?
        if finish.isForTheAlbum {
            album = PhotoFinish()
            album?.isForTheAlbum = true
        }
        var isSaved = false
        await report { () async throws(PhotoSaveError) in
            try await saver.save(file, as: album)
            isSaved = true
        }
        return isSaved
    }

    /// Does the saving and says what went wrong, if anything did.
    func report(_ saving: () async throws(PhotoSaveError) -> Void) async {
        do {
            try await saving()
        } catch {
            guard error == .notAllowed else {
                problem =
                    switch error {
                    case .withoutLook: .savedPlain
                    case .lost: .lost
                    default: .notSaved
                    }
                return
            }
            // Explained once each time the app opens. After that a mark on the last photo is enough, or nobody could
            // shoot a series.
            if !waitsForPhotos { problem = .photosNotAllowed }
            waitsForPhotos = true
            return
        }
        waitsForPhotos = false
        // Photos took this one, so it may take the ones from before as well.
        if leftover > 0 { note(await saver.saveWaiting(asking: false)) }
        guard !hasSaved else { return }
        hasSaved = true
        // Photos may have been allowed just now, and then it can finish the next ones at full size.
        await camera.prepareToFinishPhotos(needsWholePhotos)
    }
}

extension ShootingModel {
    /// False when the zoom is at its end already.
    func canTakeIn(_ share: Double) -> Bool {
        share > 1 ? factor > 1.01 : factor < abilities.maximumFactor * 0.99
    }

    /// Asks for the access that an album needs. Returns whether the person agreed.
    func allowAlbum() async -> Bool {
        let isAllowed = await saver.allowAlbum()
        await camera.prepareToFinishPhotos(needsWholePhotos)
        return isAllowed
    }
}
