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
    var order: TrackingOrder?
    private var follower: PeopleFollower
    private var members: Set<Int> = []
    private var thing: Thing?
    private var rivalSince: Double?
    /// When more than two tiny people were last in the picture.
    private var crowdSeen = -Double.infinity
    /// Where people were lately. A person that is missed for a moment stands out like a thing.
    private var places: [(box: FrameRect, time: Double)] = []

    init(tuning: TrackerTuning = TrackerTuning()) {
        self.tuning = tuning
        follower = PeopleFollower(tuning: tuning)
    }

    /// The picture was covered for a while.
    mutating func recall(from before: SubjectTracker) { follower.recall(from: before.follower) }

    mutating func update(_ scene: SceneReading) -> Result? {
        // The zoom moves everyone at once. That is no reason to lose them.
        if let zoom, zoom != scene.zoom, zoom > 0 {
            follower.rescale(by: scene.zoom / zoom)
            places = places.map { ($0.box.zoomed(by: scene.zoom / zoom), $0.time) }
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
        if scene.side == .back { follower.noticePassersBy(pictureRatio: scene.pictureRatio, group: members) }
        places.removeAll { scene.time - $0.time > tuning.personMemory }
        if let wish { settle(wish.place, isAnything: wish.isAnything, in: scene) }
        if let choice { return follow(choice, in: scene) }
        let before = members
        chooseMembers(in: scene)
        rememberPlaces(at: scene.time)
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
    /// - Parameter isAnything: Also takes something that no detector knows, and one person out of a group. Otherwise
    ///   such a tap changes nothing.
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
            // Everybody taps a friend for the light. That must not let the others fall out of the picture.
            if !isAnything, choice == nil, members.contains(person.number) { return }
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
            rememberPlaces(at: scene.time)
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

}

// MARK: - People

extension SubjectTracker {
    private mutating func chooseMembers(in scene: SceneReading) {
        let (side, time) = (scene.side, scene.time)
        members.formIntersection(tracks.map(\.number))
        guard !members.isEmpty else {
            // Nobody yet: the tallest person and everyone who belongs to them start together.
            // A thing that has the guidance keeps it while people only walk past.
            var candidates = tracks.filter {
                !$0.person.isTiny && !$0.isPasserBy && (thing == nil || isStaying($0, at: time))
            }
            if candidates.isEmpty, thing == nil, time - crowdSeen > tuning.crowdMemory {
                // Someone tiny may be a stranger in the distance, so they have to stay for a moment too.
                candidates = tracks.filter { $0.person.isTiny && isStaying($0, at: time) }
            }
            guard let tallest = candidates.max(by: { $0.person.stature < $1.person.stature })?.person,
                !isPassing(tallest, in: scene)
            else { return }
            members = Set(candidates.filter { belongs($0, with: tallest, side: side) }.map(\.number))
            return
        }
        let group = tracks.filter { members.contains($0.number) }
        guard let tallest = group.max(by: { $0.person.stature < $1.person.stature })?.person else { return }
        for track in tracks {
            let belongs = belongs(track, with: tallest, side: side)
            if members.contains(track.number) {
                if !belongs { members.remove(track.number) }
            } else if belongs, !track.person.isTiny, isStaying(track, at: time) {
                members.insert(track.number)
            }
        }
    }

    /// Whether they are with the tallest one, going by their size and where they stand.
    private func belongs(_ track: PeopleFollower.Track, with tallest: Person, side: CameraSide) -> Bool {
        if track.isPasserBy { return false }
        let isMember = members.contains(track.number)
        let person = track.person
        var share = person.stature / max(tallest.stature, 0.001)
        if side == .front { return share >= (isMember ? tuning.frontLeaveShare : tuning.frontJoinShare) }
        // Without a face nothing says how tall somebody cut off at the bottom is: compare what shows.
        if person.face == nil || tallest.face == nil, person.box.maxY > 0.95, tallest.box.maxY > 0.95 {
            share = max(share, person.box.height / max(tallest.box.height, 0.001))
        }
        let lower = person.box.y - tallest.box.y
        let wanted = isMember ? tuning.beside.lowerBound : tuning.beside.upperBound
        let isBeside =
            share >= (isMember ? tuning.besideLeaveShare : tuning.besideJoinShare)
            && lower >= wanted * (tallest.stature - person.stature)
        let isCutOff = person.box.x < 0.01 || person.box.maxX > 0.99
        if !isMember, isCutOff, share < tuning.cutOffShare { return isBeside }
        let joinShare = person.face == nil && tallest.face != nil ? tuning.joinShareFromBehind : tuning.joinShare
        if share >= (isMember ? tuning.leaveShare : joinShare) || isBeside { return true }
        // As near as the others, wherever they stand: a child on a wall or on somebody's shoulders.
        guard let own = person.face?.height, let other = tallest.face?.height else { return false }
        return own >= other * 0.7 && share >= tuning.besideJoinShare
    }

    /// Whether somebody large who walks by has been at the edge of the picture for a while.
    func seesPasserBy(beside subject: Subject, at time: Double) -> Bool {
        guard choice == nil, let tallest = subject.people.map(\.box.height).max() else { return false }
        return tracks.contains {
            $0.isPasserBy && $0.lastSeen == time && time - $0.firstSeen >= tuning.joinDelay
                && $0.person.box.height > tallest * 0.5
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
            .filter { object in
                (tracks.map(\.person.box) + places.map(\.box)).allSatisfy {
                    $0.overlap(with: object.box) < tuning.samePerson
                }
            }
            .max { $0.confidence * $0.box.area.squareRoot() < $1.confidence * $1.box.area.squareRoot() }

        guard let found else {
            // In some frames nobody looks for things.
            if !objects.isEmpty { rivalSince = nil }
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

extension SubjectTracker {
    /// Somebody small who is half out of the picture, next to a dog or a statue that is larger than they are.
    fileprivate func isPassing(_ person: Person, in scene: SceneReading) -> Bool {
        guard person.stature < PeopleFinder.surelyTheSubject, person.box.x < 0.01 || person.box.maxX > 0.99 else {
            return false
        }
        return thing != nil
            || scene.objects.contains { $0.confidence >= tuning.objectConfidence && $0.box.area > person.box.area * 2 }
    }

    /// Only of people the photo is about. A statue that passes for a person once in a while stays a thing.
    fileprivate mutating func rememberPlaces(at time: Double) {
        for track in tracks where track.lastSeen == time && members.contains(track.number) {
            places.removeAll { $0.box.overlap(with: track.person.box) >= tuning.samePerson }
            places.append((track.person.box, time))
        }
    }
}
