import Foundation
import ReframeCore

/// A photo to frame like. It is kept only until the person stops, or leaves the app for a while.
struct CopiedPhoto: Equatable {
    let target: FramingTarget
    /// Small, to look at.
    let picture: Data
    let number: Int
    /// Somebody else has the phone, so that the photographer can be in the photo.
    var isHandOver = false
    var start = ContinuousClock.now

    static func == (first: CopiedPhoto, second: CopiedPhoto) -> Bool { first.number == second.number }
}

extension GuideModel {
    var target: FramingTarget? {
        var target = copied?.target
        target?.savesTheMirror = preferences.savesTheMirror
        return target
    }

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
        start(CopiedPhoto(target: framing.target, picture: framing.picture, number: number))
        tellAloud("Framing like your photo", for: .seconds(2))
        telemetry.log("copies a photo")
        return true
    }

    /// Guides somebody else to the photo that was just taken, so that the photographer can be in it.
    @discardableResult
    func handOver(_ shot: TakenPhoto) async -> Bool {
        copyNumber += 1
        let number = copyNumber
        let framing = await reader?.framing(of: shot.quickData)
        guard number == copyNumber else { return false }
        // A place without anybody says nothing about where a person should be.
        guard let framing, framing.target.kind == .people else {
            tellAloud("First take one with someone in it", for: .seconds(3))
            return false
        }
        let target = framing.target.taken(with: shot.side)
        start(CopiedPhoto(target: target, picture: framing.picture, number: number, isHandOver: true))
        tellAloud("Now hand over the phone", for: .seconds(3))
        learn(.withMe)
        telemetry.log("hands over")
        return true
    }

    /// True while somebody else takes the photo.
    var isHandedOver: Bool { copied?.isHandOver == true }

    /// After the last photo the phone goes back, and the next view has nothing to do with this one.
    func countHandOver(patience: Duration = .seconds(60)) {
        handOverEnd?.cancel()
        guard isHandedOver, let number = copied?.number else { return }
        handOverEnd = Task {
            try? await Task.sleep(for: patience)
            if !Task.isCancelled, copied?.number == number { endHandOver() }
        }
    }

    /// The phone is back, and its owner looks at the photos.
    func endHandOver() { if isHandedOver { stopCopying() } }

    /// What could still be done about a photo that was taken in a hurry.
    func recut(of shot: TakenPhoto) async -> Recut? {
        // Products have a cut of their own.
        guard shot.finish.product == nil else { return nil }
        // The front camera looks the other way, so it was turned the other way. In a mirror that comes out even.
        let tilt = shot.finish.tilt.map { shot.isTurnedRound ? -$0 : $0 }
        guard let framing = await reader?.framing(of: shot.quickData) else {
            return Recut.suggest(for: nil, tilt: tilt, ratio: 3.0 / 4)
        }
        return framing.target.recut(tilt: tilt, side: shot.side)
    }

    private func start(_ copy: CopiedPhoto) {
        copied = copy
        // Without these nobody would be guided.
        if !preferences.showsGuidance { preferences.showsGuidance = true }
        isQuiet = false
        if preferences.isShootingProducts { preferences.isShootingProducts = false }
    }

    func stopCopying() {
        copyNumber += 1
        copied = nil
    }

    /// Nobody remembers after a night what they wanted to copy.
    func forgetOldCopy(at time: ContinuousClock.Instant = .now) {
        // The guidance may have been off when the copy was made.
        guard let copied, max(copied.start, lastReading).duration(to: time) > .seconds(900) else { return }
        stopCopying()
    }

    /// What to point at while there is nothing in view to copy the photo with.
    var copyHint: String? {
        target.map { $0.kind == .people ? "Point at a person" : "Point at the object" }
    }
}

extension GuideModel {
    /// Shows something for a moment and has VoiceOver say it, because no button does.
    func tellAloud(_ words: String, for time: Duration) {
        tell(words, for: time)
        spokenNotice = SpokenNotice(words: words, number: (spokenNotice?.number ?? 0) + 1)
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

    public func facts(of photo: Data) async -> PhotoFacts? {
        photo.isEmpty ? nil : PhotoFacts(width: 3_000, height: 4_000)
    }
}
