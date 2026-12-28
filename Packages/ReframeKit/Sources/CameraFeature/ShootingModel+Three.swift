import Foundation
import ReframeCore

/// Three quick photos of a group. In one of them everybody has their eyes open, more often than in one alone.
extension ShootingModel {
    static let series = 3

    /// Whoever switched the flash on wants it, and it has to load again after each photo.
    var canShootThree: Bool { inFlight + Self.series <= Self.mostInFlight && canShoot && flash != .on }

    /// - Parameters:
    ///   - pause: Between two of them, so that a blink is not in all three. It takes about a third of a second.
    ///   - tell: Called once with how they turned out, before the best one is saved.
    func shootThree(
        as finish: PhotoFinish,
        pause: Duration = .milliseconds(180),
        moment: ShotMoment = ShotMoment(),
        tell: @escaping @MainActor (ShotVerdict) -> Void = { _ in }
    ) async {
        guard canShootThree else { return await shoot(as: finish, moment: moment, tell: tell) }
        let endWork = beginWork()
        defer { endWork() }
        settling?.cancel()
        needsWholePhotos = !finish.changesNothing
        let (takenAt, side) = (places.here, abilities.side)
        let looks = eyes.map { eyes in Task { await eyes.eyesInView() } }
        let (files, add) = AsyncStream<PhotoFile>.makeStream()
        let (answers, answer) = AsyncStream<Int>.makeStream()
        let saving = Task { [saver] in
            await saver.save(oneOf: files, as: finish.changesNothing && !finish.isForTheAlbum ? nil : finish) {
                for await index in answers { return index }
                return 0
            }
        }

        let presses = await pressThree(pause: pause)
        var shots: [TakenPhoto] = []
        for press in presses {
            let photo = await press.photo.value
            inFlight -= 1
            guard var photo else { continue }
            photo.file.place = takenAt ?? places.here
            add.yield(photo.file)
            var shot = TakenPhoto(photo: photo, finish: finish, number: press.number, side: side)
            // The first one goes to the corner at once. Another one may take its place in a moment.
            shot.isSpare = !shots.isEmpty
            shot.isUndecided = true
            shot.place = photo.file.place
            await shot.note(moment)
            shots.append(shot)
            keepInRoll(shot)
        }
        add.finish()
        if shots.isEmpty { problem = .notTaken }
        let best = await choose(from: shots, looks: looks, side: side)
        tell(shots.isEmpty ? .failed : best.closed > 0 ? .blinked : .good)
        answer.yield(best.index)
        answer.finish()
        let ids = shots.map(\.id)
        change(ids) { $0.isSpare = $0.id != ids[best.index] }
        // Whoever has already taken another one needs no advice to do so.
        if best.closed > 0, shotCount == presses.last?.number, !isSwitching { blinks += 1 }
        let saved = await saving.value
        change(ids) { shot in
            shot.isUndecided = false
            if saved.isWhole { shot.isSpare = false }
        }
        guard !shots.isEmpty else { return }
        await report { () async throws(PhotoSaveError) in if let error = saved.error { throw error } }
    }

    private typealias Press = (number: Int, photo: Task<CapturedPhoto?, Never>)

    private func pressThree(pause: Duration) async -> [Press] {
        var presses: [Press] = []
        for _ in 0..<Self.series {
            // Whoever turns the camera around has what they wanted.
            guard !isSwitching else { break }
            inFlight += 1
            shotCount += 1
            // Three flashes in a row would close more eyes than they light.
            let work = Task { [camera, needsWholePhotos] in
                try? await camera.takePhoto(flash: .off, whole: needsWholePhotos)
            }
            presses.append((shotCount, work))
            try? await Task.sleep(for: pause)
        }
        return presses
    }

    private func change(_ shots: [Int], _ work: (inout TakenPhoto) -> Void) {
        for index in roll.indices where shots.contains(roll[index].id) { work(&roll[index]) }
    }

    private func choose(
        from shots: [TakenPhoto],
        looks: Task<[[EyeReading]], Never>?,
        side: CameraSide
    ) async -> (index: Int, closed: Int) {
        guard let eyes, let looks else { return (0, 0) }
        // When the app is left, no more pictures come.
        let limit = Task {
            try? await Task.sleep(for: .seconds(2))
            looks.cancel()
        }
        let live = await looks.value
        limit.cancel()
        guard shots.count > 1 else { return (0, 0) }
        var photos: [[EyeReading]] = []
        for shot in shots { photos.append(await eyes.eyes(in: shot.photo.file)) }
        // The front camera shows a mirror picture and saves a true one.
        return BestShot.pick(from: photos, live: side == .front ? live.map { $0.map(\.mirrored) } : live)
    }

    /// The ones that are only in Reframe for now.
    var spares: Set<Int> { Set(roll.filter { $0.isSpare && !$0.isUndecided }.map(\.id)) }

    var undecided: Set<Int> { Set(roll.filter(\.isUndecided).map(\.id)) }

    /// Saves one that was not the best after all, as it looks now.
    /// - Returns: False when it is not in Photos, or not yet.
    @discardableResult
    func keep(_ shot: TakenPhoto, as finish: PhotoFinish? = nil) async -> Bool {
        guard let index = roll.firstIndex(where: { $0.id == shot.id && $0.isSpare && !$0.isUndecided }) else {
            return false
        }
        roll[index].isSpare = false
        let finish = finish ?? shot.finish
        let isPlain = finish.changesNothing && !finish.isForTheAlbum
        var isSaved = false
        await report { () async throws(PhotoSaveError) in
            try await saver.save(shot.photo.file, as: isPlain ? nil : finish)
            isSaved = true
        }
        return isSaved
    }
}
