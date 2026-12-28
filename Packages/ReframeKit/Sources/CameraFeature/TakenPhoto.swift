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
    /// Kept apart from the photo itself, so that nothing that is shared can carry it.
    var place: PhotoPlace?
    /// How the picture looked when the advice began, small.
    var before: Data?
    /// How many people it is about. Nil when nobody looked.
    var people: Int?
    public var id: Int { number }

    /// The small version if there is one, because it can be shown at once.
    var quickData: Data { (photo.thumbnail ?? photo.file).data }

    mutating func note(_ moment: ShotMoment) async {
        people = moment.people
        before = await moment.before?.value
    }
}
