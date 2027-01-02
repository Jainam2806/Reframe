import Foundation
import ReframeCore

extension GuideModel {
    /// Opens a photo from the library to give it another look, shape or border. The one in the library stays as it is.
    /// The last pick counts, however long it takes to load.
    /// - Returns: False when it cannot be opened, or another one was picked meanwhile.
    @discardableResult
    public func openOlder(_ load: () async -> Data?) async -> Bool {
        olderNumber -= 1
        let number = olderNumber
        tellAloud(Self.opening, for: .seconds(60))
        let data = await load()
        guard number == olderNumber else { return false }
        var facts: PhotoFacts?
        if let data { facts = await reader?.facts(of: data) }
        guard number == olderNumber else { return false }
        guard let data, let facts else {
            tellAloud("Can't open this one", for: .seconds(2.5))
            return false
        }
        guard !facts.isTooLarge else {
            tellAloud("This one is too large", for: .seconds(2.5))
            return false
        }
        let framing = await reader?.framing(of: data)
        guard number == olderNumber else { return false }
        let photo = CapturedPhoto(
            file: PhotoFile(data: data),
            thumbnail: facts.picture.map { PhotoFile(data: $0) }
        )
        // It may have a look already, so it starts without another one.
        var shot = TakenPhoto(photo: photo, finish: PhotoFinish(subject: framing?.target.place), number: number)
        (shot.place, shot.side) = (facts.place, facts.side)
        shot.isOlder = true
        shot.people = framing?.target.kind == .people ? 1 : 0
        notice = nil
        olderShot = shot
        return true
    }

    /// Whoever asks for the camera, or comes back after a while, does not wait for an old photo any more.
    func forgetOlder() {
        olderNumber -= 1
        olderShot = nil
        if notice == Self.opening { notice = nil }
    }

    private static let opening = "Opening your photo"
}
