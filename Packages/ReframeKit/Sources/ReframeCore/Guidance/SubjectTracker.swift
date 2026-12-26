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

    private struct Thing: Sendable {
        var box: FrameRect
        var filter = RectFilter()
        var lastSeen: Double
        var confidence: Double
        var isSizeKnown = true
        /// When a detector last gave its exact box, and where following by looks saw it since.
        var lastExact = -Double.infinity
        var looseCentre: FramePoint?
    }

    /// What the person tapped. It keeps the guidance until it is gone for a while or they let go of it.
    private enum Choice {
        case person(Int)
        case thing(lastSeen: Double)
    }

    let tuning: TrackerTuning
    private var wish: (place: FramePoint, isAnything: Bool)?
    private var zoom: Double?
    private var choice: Choice?
    /// What the camera should follow by its looks, because no detector knows it.
    private(set) var order: TrackingOrder?
    private var follower: PeopleFollower
    private var members: Set<Int> = []
    private var thing: Thing?
    private var rivalSince: Double?
    /// When more than two tiny people were last in the picture.
    private var crowdSeen = -Double.infinity

    init(tuning: TrackerTuning = TrackerTuning()) {
        self.tuning = tuning
        follower = PeopleFollower(tuning: tuning)
    }

    mutating func update(_ scene: SceneReading) -> Result? {
        // The zoom moves everyone at once. That is no reason to lose them.
        if let zoom, zoom != scene.zoom, zoom > 0 {
            follower.rescale(by: scene.zoom / zoom)
            if var thing {
                thing.box = thing.box.zoomed(by: scene.zoom / zoom)
                thing.filter.reset()
                self.thing = thing
            }
        }
        zoom = scene.zoom
        let tiny = scene.tinyPeople
        if tiny.count > 2 { crowdSeen = scene.time }
        follower.update(scene.people + tiny, at: scene.time, group: members, chosen: chosenPerson)
        if let wish { settle(wish.place, isAnything: wish.isAnything, in: scene) }
        if let choice { return follow(choice, in: scene) }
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

    // MARK: - A choice

    var isFollowingAChoice: Bool { choice != nil }

    /// Puts what is at this place in charge. Decided with the next frame, when it is known who is there.
    /// - Parameter isAnything: Also takes something that no detector knows. Otherwise such a tap changes nothing.
    mutating func choose(at place: FramePoint, isAnything: Bool = true) { wish = (place, isAnything) }

    mutating func letGo() {
        if case .thing = choice { order = .stop }
        wish = nil
        choice = nil
        members = []
        thing = nil
    }

    mutating func takeOrder() -> TrackingOrder? {
        defer { order = nil }
        return order
    }

    private mutating func settle(_ place: FramePoint, isAnything: Bool, in scene: SceneReading) {
        // Things are not looked for in every frame, so the one that was there a moment ago counts too.
        let lately = thing.flatMap { $0.isSizeKnown ? $0.box : nil }
        wish = nil
        // Where people overlap, the smallest one at that place is the one that was hard to hit by accident.
        let person =
            tracks
            // Someone tiny is followed by their looks, which works better at that size.
            .filter {
                scene.time - $0.lastSeen <= tuning.patience && $0.person.box.contains(place) && !$0.person.isTiny
            }
            .min { $0.person.box.area < $1.person.box.area }
        if let person {
            letGo()
            choice = .person(person.number)
            return
        }
        let object = (scene.objects.map(\.box) + [lately].compactMap { $0 })
            .filter { $0.contains(place) && tuning.objectArea.contains($0.area) }
            .min { $0.area < $1.area }
        // A finger is larger than a tiny friend, so near enough is good enough.
        let tiny = tracks.first { track in
            let box = track.person.box
            return track.person.isTiny
                && FrameRect(centre: box.centre, width: box.width * 3, height: box.height * 2).contains(place)
        }
        guard isAnything || object != nil || tiny != nil else { return }
        letGo()
        // A friend in front of a mountain stands inside it. The finger meant the friend.
        let known = tiny?.person.box.contains(place) == true ? nil : object
        let box =
            known ?? tiny?.person.box
            ?? FrameRect(centre: place, width: tuning.tapSize, height: tuning.tapSize).clipped
        order = .start(box)
        choice = .thing(lastSeen: scene.time)
        thing = Thing(box: box, lastSeen: scene.time, confidence: 1, isSizeKnown: known != nil)
        if known != nil { thing?.lastExact = scene.time }
    }

    private mutating func follow(_ choice: Choice, in scene: SceneReading) -> Result? {
        switch choice {
        case .person(let number):
            guard let track = tracks.first(where: { $0.number == number }) else {
                letGo()
                return nil
            }
            let hasChanged = members != [number]
            members = [number]
            thing = nil
            guard scene.time - track.lastSeen <= tuning.patience else { return nil }
            return Result(
                subject: Subject(people: [track.person]),
                isFresh: track.lastSeen == scene.time,
                hasChanged: hasChanged
            )
        case .thing(let lastSeen):
            guard var thing else { return nil }
            if let seen = scene.tracked {
                // Following by looks gives a loose box. A detector that sees the same thing knows its real size.
                let exact = scene.objects.map(\.box).max { $0.overlap(with: seen) < $1.overlap(with: seen) }
                let isSame = exact.map { $0.overlap(with: seen) >= tuning.sameThing } ?? false
                if isSame { thing.isSizeKnown = true }
                // Between two exact boxes the last one stays, or the size would jump back and forth.
                if let exact, isSame {
                    thing.box = thing.filter.filter(exact, at: scene.time)
                    thing.lastExact = scene.time
                    thing.looseCentre = seen.centre
                } else if scene.time - thing.lastExact > tuning.patience {
                    thing.box = thing.filter.filter(seen, at: scene.time)
                } else {
                    let before = thing.looseCentre ?? seen.centre
                    thing.box.x += seen.centre.x - before.x
                    thing.box.y += seen.centre.y - before.y
                    thing.looseCentre = seen.centre
                }
                thing.lastSeen = scene.time
                self.thing = thing
                self.choice = .thing(lastSeen: scene.time)
                return result(thing, isFresh: true)
            }
            if scene.time - lastSeen > tuning.longPatience { letGo() }
            return scene.time - lastSeen <= tuning.patience ? result(thing, isFresh: false) : nil
        }
    }

    private var chosenPerson: Int? {
        if case .person(let number) = choice { number } else { nil }
    }

    private var tracks: [PeopleFollower.Track] { follower.tracks }

    // MARK: - People

    private mutating func chooseMembers(side: CameraSide, at time: Double) {
        members.formIntersection(tracks.map(\.number))
        let isFront = side == .front
        let join = isFront ? tuning.frontJoinShare : tuning.joinShare
        let leave = isFront ? tuning.frontLeaveShare : tuning.leaveShare

        guard !members.isEmpty else {
            // Nobody yet: the tallest person and everyone about as tall start together.
            // A thing that has the guidance keeps it while people only walk past.
            var candidates = tracks.filter { !$0.person.isTiny && (thing == nil || isStaying($0, at: time)) }
            if candidates.isEmpty, thing == nil, time - crowdSeen > tuning.crowdMemory {
                // Someone tiny may be a stranger in the distance, so they have to stay for a moment too.
                candidates = tracks.filter { $0.person.isTiny && isStaying($0, at: time) }
            }
            guard let tallest = candidates.map(\.person.stature).max() else { return }
            members = Set(candidates.filter { $0.person.stature >= tallest * join }.map(\.number))
            return
        }
        let tallest = tracks.filter { members.contains($0.number) }.map(\.person.stature).max() ?? 0
        for track in tracks {
            let share = track.person.stature / max(tallest, 0.001)
            if members.contains(track.number) {
                if share < leave { members.remove(track.number) }
            } else if share >= join, !track.person.isTiny, isStaying(track, at: time) {
                members.insert(track.number)
            }
        }
    }

    private func isStaying(_ track: PeopleFollower.Track, at time: Double) -> Bool {
        time - track.firstSeen >= tuning.joinDelay && track.pace < tuning.strollingSpeed
    }

    // MARK: - Things

    private mutating func followThing(_ objects: [Subject], at time: Double) -> Result? {
        let found =
            objects
            .filter { $0.confidence >= tuning.objectConfidence && tuning.objectArea.contains($0.box.area) }
            .filter { object in
                let isCurrent = thing.map { $0.box.overlap(with: object.box) >= tuning.sameThing } ?? false
                return object.box.width <= (isCurrent ? tuning.objectWidth.upperBound : tuning.objectWidth.lowerBound)
            }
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
        var subject = Subject(object: thing.box, confidence: thing.confidence)
        subject.isSizeKnown = thing.isSizeKnown
        return Result(
            subject: subject,
            isFresh: isFresh,
            hasChanged: hasChanged
        )
    }
}
