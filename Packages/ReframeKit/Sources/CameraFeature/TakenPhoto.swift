import ReframeCore

import struct Foundation.Data

/// What was in view when the shutter was pressed.
public struct ShotMoment: Sendable {
    /// How many people the photo is about. Nil when nobody looked.
    public var people: Int?
    /// How the picture looked when the advice began, if that is worth showing.
    public var before: Task<Data?, Never>?

    public init(people: Int? = nil, before: Task<Data?, Never>? = nil) {
        self.people = people
        self.before = before
    }
}

/// What was done to photos after they were taken. It is kept while the app is open, so closing a photo loses nothing.
struct ShotEdits: Equatable {
    /// By photo. Everything else stays as it was taken.
    var finishes: [Int: PhotoFinish] = [:]
    /// What was found to be better.
    var recuts: [Int: Recut] = [:]
    /// The versions that are in Photos, next to the first one.
    private(set) var saved: [Int: [PhotoFinish]] = [:]
    /// Photos with a version on its way there.
    var saving: Set<Int> = []

    /// What Photos has of a spare that was kept, which may look different from how it was taken.
    private var kept: [Int: PhotoFinish] = [:]

    /// The version that Photos may not have. Nil when it shows what is there already.
    /// - Parameter isUpright: An upright photo already has the shape of a post.
    func version(of shot: TakenPhoto, isUpright: Bool = false) -> PhotoFinish? {
        let version = (finishes[shot.id] ?? shot.finish).simplest(isUpright: isUpright)
        return version == (kept[shot.id] ?? shot.finish).simplest(isUpright: isUpright) ? nil : version
    }

    mutating func keep(_ version: PhotoFinish, of shot: TakenPhoto) { kept[shot.id] = version }

    func isSaved(_ version: PhotoFinish, of shot: TakenPhoto) -> Bool { saved[shot.id, default: []].contains(version) }

    mutating func note(_ version: PhotoFinish, isSavedFor shot: TakenPhoto) {
        saved[shot.id, default: []].append(version)
    }
}

extension PhotoFinish {
    /// Without a cut that takes nothing away, so nobody gets the same photo twice.
    func simplest(isUpright: Bool) -> PhotoFinish {
        guard isUpright, shape == .post, border == .none, recut == nil else { return self }
        var finish = self
        finish.shape = .original
        return finish
    }
}

/// The last photo, with what was asked for when it was taken.
public struct TakenPhoto: Equatable, Sendable, Identifiable {
    public var photo: CapturedPhoto
    public let finish: PhotoFinish
    let number: Int
    var side = CameraSide.back
    /// Another one of the same moment was better. This one is only in Reframe, until it is kept or gives way to newer
    /// photos.
    var isSpare = false
    /// One of a few, and which one is saved is not certain yet.
    var isUndecided = false
    /// It comes from the library, where it stays as it is.
    var isOlder = false
    /// Kept apart from the photo itself, so that nothing that is shared can carry it.
    var place: PhotoPlace?
    /// How the picture looked when the advice began, small.
    var before: Data?
    /// How many people it is about. Nil when nobody looked.
    var people: Int?
    public var id: Int { number }

    /// The small version if there is one, because it can be shown at once.
    var quickData: Data { (photo.thumbnail ?? photo.file).data }

    /// The other way round than the screen was, because the front camera shows a mirror and saves the real picture.
    var isTurnedRound: Bool { side == .front && !finish.savesTheMirror }
    var isMirrored: Bool { side == .front && finish.savesTheMirror }

    /// Whether somebody who was behind the camera may want to be in it too. Whoever took a selfie is.
    var canBeTakenAgain: Bool { finish.product == nil && side == .back && people != 0 }

    mutating func note(_ moment: ShotMoment) async {
        people = moment.people
        before = await moment.before?.value
    }
}
