import ReframeCore

import struct Foundation.Data

/// The last photo, with what was asked for when it was taken.
public struct TakenPhoto: Equatable, Sendable, Identifiable {
    public let photo: CapturedPhoto
    public let finish: PhotoFinish
    let number: Int
    var side = CameraSide.back
    public var id: Int { number }

    /// The small version if there is one, because it can be shown at once.
    var quickData: Data { (photo.thumbnail ?? photo.file).data }
}
