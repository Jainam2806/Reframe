import Foundation

/// How long things are remembered, and who belongs in the picture.
public struct TrackerTuning: Sendable {
    /// Seconds a person, a face or a thing stays when it is not found.
    public var patience = 0.6
    /// Seconds a person of the group is waited for while somebody else is in front of them.
    public var longPatience = 2.5
    /// How far someone can seem to jump between two frames, and how alike in height they then have to be.
    public var leap = 0.25
    public var sameHeight = 0.75...1.33
    public var coveringShare = 0.8
    /// Seconds someone new has to stay before they join the group, or take over from a thing.
    public var joinDelay = 1.5
    /// Faster sideways than this, in picture widths a second, is walking by.
    public var strollingSpeed = 0.12
    /// How tall someone has to be next to the tallest to belong, and to stop belonging.
    /// On the front camera one person is at arm's length, so friends behind look much smaller.
    public var joinShare = 0.5
    public var leaveShare = 0.38
    public var frontJoinShare = 0.3
    public var frontLeaveShare = 0.22
    /// How far a face can move between two frames, in face widths.
    public var faceReach = 1.2
    /// Seconds a different thing has to stand out before the advice changes to it.
    public var switchDelay = 0.4
    public var sameThing = 0.25
    /// A thing that covers a person this well is that person.
    public var samePerson = 0.4
    public var objectConfidence = 0.5
    /// Something that fills the picture is a background. Something tiny is a detail.
    public var objectArea = 0.008...0.8

    public init() {}
}

/// Remembers who the photo is about from one frame to the next.
///
/// Detection misses people for a moment, for example when someone blinks or turns away, and strangers walk through.
/// Each person therefore has a memory of their own, and joining or leaving the group takes time.
struct SubjectTracker: Sendable {
    /// The subject now, and whether it was really seen in this frame rather than remembered.
    struct Result {
        var subject: Subject
        var isFresh: Bool
        /// True when people joined or left, or a different thing took over.
        var hasChanged: Bool
    }

    private struct Step: Sendable {
        let time: Double
        let place: Double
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
        /// Where they were lately, measured before the box is smoothed. Smoothing lags, and lag looks like speed.
        private var trail: [Step] = []

        /// Sideways speed over the last moments. One frame trembles too much to tell strolling from standing.
        var pace: Double {
            guard let first = trail.first, let last = trail.last, last.time > first.time else { return 0 }
            return abs(last.place - first.place) / (last.time - first.time)
        }

        /// Takes in a new sighting and fills in what it missed from what was seen a moment ago.
        mutating func absorb(_ seen: Person, at time: Double, tuning: TrackerTuning) {
            let patience = tuning.patience
            let memory = tuning.joinDelay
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

            trail.append(Step(time: time, place: next.box.centre.x))
            trail.removeAll { time - $0.time > memory }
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

    /// Somebody remembered and somebody seen who may be the same.
    private struct Pair {
        let track: Int
        let person: Int
        let likeness: Double
    }

    private struct Thing: Sendable {
        var box: FrameRect
        var filter = RectFilter()
        var lastSeen: Double
        var confidence: Double
    }

    let tuning: TrackerTuning
    private var tracks: [Track] = []
    private var count = 0
    private var members: Set<Int> = []
    private var thing: Thing?
    private var rivalSince: Double?

    init(tuning: TrackerTuning = TrackerTuning()) {
        self.tuning = tuning
    }

    mutating func update(_ scene: SceneReading) -> Result? {
        followPeople(scene.people, at: scene.time)
        let before = members
        chooseMembers(side: scene.side, at: scene.time)
        let group = tracks.filter { members.contains($0.number) && scene.time - $0.lastSeen <= tuning.patience }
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
        // The best pairs go first, or someone walking in front would be mistaken for the friend behind them.
        var pairs: [Pair] = []
        for track in tracks.indices {
            for person in people.indices {
                let likeness = likeness(tracks[track].person, people[person])
                if likeness > 0 { pairs.append(Pair(track: track, person: person, likeness: likeness)) }
            }
        }
        var freeTracks = Set(tracks.indices)
        var freePeople = Set(people.indices)
        for pair in pairs.sorted(by: { $0.likeness > $1.likeness })
        where freeTracks.contains(pair.track) && freePeople.contains(pair.person) {
            freeTracks.remove(pair.track)
            freePeople.remove(pair.person)
            tracks[pair.track].absorb(people[pair.person], at: time, tuning: tuning)
        }
        // A quick turn of the phone can move someone further than any overlap. Whoever is left over on both sides
        // and equally tall is then the same person.
        for index in freeTracks.sorted() where time - tracks[index].lastSeen <= tuning.patience {
            let old = tracks[index].person
            let match = freePeople.sorted().first { person in
                let share = people[person].stature / max(old.stature, 0.001)
                let distance = abs(people[person].box.centre.x - old.box.centre.x)
                return tuning.sameHeight.contains(share) && distance <= tuning.leap
            }
            guard let match else { continue }
            freePeople.remove(match)
            tracks[index].absorb(people[match], at: time, tuning: tuning)
        }
        tracks = tracks.filter { time - $0.lastSeen <= patience(for: $0, among: people) }
        for index in freePeople.sorted() {
            count += 1
            let person = people[index]
            var track = Track(number: count, person: person, firstSeen: time, lastSeen: time, bodySeen: time)
            track.absorb(person, at: time, tuning: tuning)
            tracks.append(track)
        }
    }

    /// Someone of the group who vanishes where somebody else is now is probably behind them.
    private func patience(for track: Track, among people: [Person]) -> Double {
        guard members.contains(track.number) else { return tuning.patience }
        let place = track.person.box
        // Someone much smaller stands further back and covers nobody.
        let isCovered = people.contains { other in
            other.box.x < place.maxX && other.box.maxX > place.x
                && other.stature >= track.person.stature * tuning.coveringShare
        }
        return isCovered ? tuning.longPatience : tuning.patience
    }

    /// More than 0 when two sightings can be the same person.
    func likeness(_ old: Person, _ new: Person) -> Double {
        if let first = old.face, let second = new.face {
            let distance = hypot(first.centre.x - second.centre.x, first.centre.y - second.centre.y)
            let near = tuning.faceReach - distance / max(first.width, second.width)
            // Faces say more than bodies, so any face match beats every body match.
            if near > 0 { return 1 + near }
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
            // A thing that has the guidance keeps it while people only walk past.
            let candidates = thing == nil ? tracks : tracks.filter { isStaying($0, at: time) }
            guard let tallest = candidates.map(\.person.stature).max() else { return }
            members = Set(candidates.filter { $0.person.stature >= tallest * join }.map(\.number))
            return
        }
        let tallest = tracks.filter { members.contains($0.number) }.map(\.person.stature).max() ?? 0
        for track in tracks {
            let share = track.person.stature / max(tallest, 0.001)
            if members.contains(track.number) {
                if share < leave { members.remove(track.number) }
            } else if share >= join, isStaying(track, at: time) {
                members.insert(track.number)
            }
        }
    }

    private func isStaying(_ track: Track, at time: Double) -> Bool {
        time - track.firstSeen >= tuning.joinDelay && track.pace < tuning.strollingSpeed
    }

    // MARK: - Things

    private mutating func followThing(_ objects: [Subject], at time: Double) -> Result? {
        let found =
            objects
            .filter { $0.confidence >= tuning.objectConfidence && tuning.objectArea.contains($0.box.area) }
            // People stand out too, and they are followed as people.
            .filter { object in tracks.allSatisfy { $0.person.box.overlap(with: object.box) < tuning.samePerson } }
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
