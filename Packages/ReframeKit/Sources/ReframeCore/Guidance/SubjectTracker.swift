import Foundation

/// Remembers who the photo is about from one frame to the next.
///
/// Detection misses people for a moment, for example when someone blinks or turns away, and strangers walk through.
/// Each person therefore has a memory of their own, and joining or leaving the group takes time.
struct SubjectTracker: Sendable {
    struct Tuning: Sendable {
        /// Seconds a person, a face or a thing stays when it is not found.
        var patience = 0.6
        /// Seconds someone new has to stay before they join the group.
        var joinDelay = 1.5
        /// Faster sideways than this, in picture widths a second, is walking by.
        var strollingSpeed = 0.12
        /// How tall someone has to be next to the tallest to belong, and to stop belonging.
        /// On the front camera one person is at arm's length, so friends behind look much smaller.
        var joinShare = 0.5
        var leaveShare = 0.38
        var frontJoinShare = 0.3
        var frontLeaveShare = 0.22
        /// Seconds a different thing has to stand out before the advice changes to it.
        var switchDelay = 0.4
        var sameThing = 0.25
        var objectConfidence = 0.5
        /// Something that fills the picture is a background. Something tiny is a detail.
        var objectArea = 0.008...0.8
    }

    /// The subject now, and whether it was really seen in this frame rather than remembered.
    struct Result {
        var subject: Subject
        var isFresh: Bool
        /// True when people joined or left, or a different thing took over.
        var hasChanged: Bool
    }

    private struct Track: Sendable {
        let number: Int
        var person: Person
        var boxFilter = RectFilter()
        var faceFilter = RectFilter()
        let firstSeen: Double
        var lastSeen: Double
        var faceSeen: Double?
        /// When more than a head was last seen.
        var bodySeen: Double
        /// Smoothed sideways speed.
        var speed = 0.0

        /// Takes in a new sighting and fills in what it missed from what was seen a moment ago.
        mutating func absorb(_ seen: Person, at time: Double, patience: Double) {
            var next = seen
            if let old = person.face, seen.face == nil, let faceSeen, time - faceSeen <= patience {
                // The body is there and the face is not: move the face along with the body.
                next.face = FrameRect(
                    x: old.x + seen.box.centre.x - person.box.centre.x,
                    y: old.y + seen.box.y - person.box.y,
                    width: old.width,
                    height: old.height
                )
            } else if seen.face != nil {
                faceSeen = time
            }
            if let old = person.face, let new = seen.face, seen.box.height < person.box.height * 0.6,
                time - bodySeen <= patience
            {
                // Only the head was found: the body is still under it.
                next.box = FrameRect(
                    x: person.box.x + new.centre.x - old.centre.x,
                    y: person.box.y + new.centre.y - old.centre.y,
                    width: person.box.width,
                    height: person.box.height
                )
            } else {
                bodySeen = time
            }

            let step = time - lastSeen
            if step > 0 {
                let moved = (next.box.centre.x - person.box.centre.x) / step
                speed += (moved - speed) * min(1, step / 0.3)
            }
            next.box = boxFilter.filter(next.box, at: time)
            if let face = next.face {
                next.face = faceFilter.filter(face, at: time)
            } else {
                faceFilter.reset()
            }
            person = next
            lastSeen = time
        }
    }

    private struct Thing: Sendable {
        var box: FrameRect
        var filter = RectFilter()
        var lastSeen: Double
        var confidence: Double
    }

    let tuning: Tuning
    private var tracks: [Track] = []
    private var count = 0
    private var members: Set<Int> = []
    private var thing: Thing?
    private var rivalSince: Double?

    init(tuning: Tuning = Tuning()) {
        self.tuning = tuning
    }

    mutating func update(_ scene: SceneReading) -> Result? {
        followPeople(scene.people, at: scene.time)
        let before = members
        chooseMembers(side: scene.side, at: scene.time)
        let group = tracks.filter { members.contains($0.number) }
        if !group.isEmpty {
            thing = nil
            return Result(
                subject: Subject(people: group.map(\.person)),
                isFresh: group.contains { $0.lastSeen == scene.time },
                hasChanged: members != before
            )
        }
        return followThing(scene.objects, at: scene.time)
    }

    // MARK: - People

    private mutating func followPeople(_ people: [Person], at time: Double) {
        var found = people
        for index in tracks.indices {
            let best = found.indices.max { first, second in
                likeness(tracks[index].person, found[first]) < likeness(tracks[index].person, found[second])
            }
            guard let best, likeness(tracks[index].person, found[best]) > 0 else { continue }
            tracks[index].absorb(found.remove(at: best), at: time, patience: tuning.patience)
        }
        tracks.removeAll { time - $0.lastSeen > tuning.patience }
        for person in found {
            count += 1
            var track = Track(number: count, person: person, firstSeen: time, lastSeen: time, bodySeen: time)
            track.absorb(person, at: time, patience: tuning.patience)
            tracks.append(track)
        }
    }

    /// More than 0 when two sightings can be the same person. Faces decide when both have one.
    private func likeness(_ old: Person, _ new: Person) -> Double {
        if let first = old.face, let second = new.face {
            let distance = hypot(first.centre.x - second.centre.x, first.centre.y - second.centre.y)
            return max(0, 1.2 - distance / max(first.width, second.width))
        }
        let overlap = old.box.overlap(with: new.box)
        if overlap >= 0.2 { return overlap }
        // A body that is missed leaves only a head, which hardly overlaps with the whole person.
        let whole = old.box.area > new.box.area ? old.box : new.box
        let part = old.box.area > new.box.area ? new.box : old.box
        return whole.contains(part.centre) && part.centre.y < whole.y + whole.height * 0.3 ? 0.1 : 0
    }

    private mutating func chooseMembers(side: CameraSide, at time: Double) {
        members.formIntersection(tracks.map(\.number))
        let isFront = side == .front
        let join = isFront ? tuning.frontJoinShare : tuning.joinShare
        let leave = isFront ? tuning.frontLeaveShare : tuning.leaveShare

        guard !members.isEmpty else {
            // Nobody yet: the tallest person and everyone about as tall start together.
            guard let tallest = tracks.map(\.person.stature).max() else { return }
            members = Set(tracks.filter { $0.person.stature >= tallest * join }.map(\.number))
            return
        }
        let tallest = tracks.filter { members.contains($0.number) }.map(\.person.stature).max() ?? 0
        for track in tracks {
            let share = track.person.stature / max(tallest, 0.001)
            if members.contains(track.number) {
                if share < leave { members.remove(track.number) }
            } else if share >= join, time - track.firstSeen >= tuning.joinDelay,
                abs(track.speed) < tuning.strollingSpeed
            {
                members.insert(track.number)
            }
        }
    }

    // MARK: - Things

    private mutating func followThing(_ objects: [Subject], at time: Double) -> Result? {
        let found =
            objects
            .filter { $0.confidence >= tuning.objectConfidence && tuning.objectArea.contains($0.box.area) }
            .max { $0.confidence * $0.box.area.squareRoot() < $1.confidence * $1.box.area.squareRoot() }

        guard let found else {
            rivalSince = nil
            if let thing, time - thing.lastSeen <= tuning.patience { return result(thing, isFresh: false) }
            thing = nil
            return nil
        }
        var isNew = thing == nil
        if let thing, thing.box.overlap(with: found.box) < tuning.sameThing {
            let since = rivalSince ?? time
            rivalSince = since
            if time - since < tuning.switchDelay { return result(thing, isFresh: false) }
            isNew = true
        }
        rivalSince = nil
        var next = Thing(box: found.box, lastSeen: time, confidence: found.confidence)
        if let thing, !isNew { next.filter = thing.filter }
        next.box = next.filter.filter(found.box, at: time)
        thing = next
        return result(next, isFresh: true, hasChanged: isNew)
    }

    private func result(_ thing: Thing, isFresh: Bool, hasChanged: Bool = false) -> Result {
        Result(
            subject: Subject(object: thing.box, confidence: thing.confidence),
            isFresh: isFresh,
            hasChanged: hasChanged
        )
    }
}
