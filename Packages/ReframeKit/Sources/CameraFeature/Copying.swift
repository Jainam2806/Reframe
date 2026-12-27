import Foundation
import ReframeCore

/// A photo to frame like. It is kept only until the person stops, or leaves the app for a while.
struct CopiedPhoto: Equatable {
    let target: FramingTarget
    /// Small, to look at.
    let picture: Data
    let number: Int

    static func == (first: CopiedPhoto, second: CopiedPhoto) -> Bool { first.number == second.number }
}

extension GuideModel {
    var target: FramingTarget? { copied?.target }

    /// Guides to the framing of a photo from now on. The last pick counts, however long it takes to load.
    /// - Returns: False when nothing in the photo is clear enough to copy, or another one was picked meanwhile.
    @discardableResult
    public func copyFraming(of load: () async -> Data?) async -> Bool {
        copyNumber += 1
        let number = copyNumber
        tellAloud("Looking at your photo", for: .seconds(4))
        let photo = await load()
        guard number == copyNumber else { return false }
        var framing: PhotoFraming?
        if let photo { framing = await reader?.framing(of: photo) }
        guard number == copyNumber else { return false }
        guard let framing else {
            tellAloud("Can't copy this one", for: .seconds(2.5))
            return false
        }
        copied = CopiedPhoto(target: framing.target, picture: framing.picture, number: number)
        // Without these nobody would be guided.
        if !preferences.showsGuidance { preferences.showsGuidance = true }
        if preferences.isShootingProducts { preferences.isShootingProducts = false }
        tellAloud("Framing like your photo", for: .seconds(2))
        telemetry.log("copies a photo")
        return true
    }

    func stopCopying() {
        copyNumber += 1
        copied = nil
    }

    /// Nobody remembers after a night what they wanted to copy.
    func forgetOldCopy(after pause: Duration) {
        if copied != nil, pause > .seconds(900) { stopCopying() }
    }

    /// What to point at while there is nothing in view to copy the photo with.
    var copyHint: String? {
        target.map { $0.kind == .people ? "Point at a person" : "Point at the object" }
    }
}

/// Finds one person in every photo, a little to the right.
public struct SimulatedPhotoReader: PhotoReader {
    public init() {}

    public static var photo: Data { SimulatedPhoto.data(number: 1) }

    public func framing(of photo: Data) async -> PhotoFraming? {
        let reading = SceneReading(
            time: 0,
            faces: [FrameRect(x: 0.63, y: 0.31, width: 0.08, height: 0.06)],
            bodies: [FrameRect(x: 0.57, y: 0.29, width: 0.2, height: 0.6)]
        )
        guard !photo.isEmpty, let target = FramingTarget(photo: reading, ratio: 3.0 / 4) else { return nil }
        return PhotoFraming(target: target, picture: photo)
    }
}
