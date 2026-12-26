import Foundation

/// Knows from one frame to the next who is who.
struct PeopleFollower: Sendable {
    private struct Step: Sendable {
        let time: Double
        let place: Double
    }

    struct Track: Sendable {
        let number: Int
        var person: Person
        /// Nobody else was in the picture when they were last seen.
        var wasAlone = false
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

        mutating func rescale(by ratio: Double) {
            person.box = person.box.zoomed(by: ratio)
            person.face = person.face?.zoomed(by: ratio)
            boxFilter.reset()
            faceFilter.reset()
            trail = []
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

    let tuning: TrackerTuning
    private(set) var tracks: [Track] = []
    private var count = 0

    init(tuning: TrackerTuning) {
        self.tuning = tuning
    }

    /// - Parameters:
    ///   - group: Who the photo is about. They are waited for when somebody covers them.
    ///   - chosen: The one the person tapped. They are waited for in any case.
    mutating func update(_ people: [Person], at time: Double, group: Set<Int>, chosen: Int?) {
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
        for index in freeTracks.sorted() where isWaitedFor(tracks[index], at: time, chosen: chosen) {
            let isChosen = tracks[index].number == chosen
            let old = tracks[index].person
            func distance(_ person: Int) -> Double { abs(people[person].box.centre.x - old.box.centre.x) }
            let match = freePeople.sorted().filter { person in
                let share = people[person].stature / max(old.stature, 0.001)
                if distance(person) <= tuning.leap { return tuning.sameHeight.contains(share) }
                // Further away only someone who was alone is looked for. Next to others, a wrong guess is worse
                // than none.
                return isChosen && tracks[index].wasAlone && tuning.verySameHeight.contains(share)
            }
            .min { distance($0) < distance($1) }
            guard let match else { continue }
            freePeople.remove(match)
            tracks[index].absorb(people[match], at: time, tuning: tuning)
        }
        // Tiny figures in the distance keep nobody company.
        let company = people.filter { !$0.isTiny }.count
        for index in tracks.indices where tracks[index].lastSeen == time {
            tracks[index].wasAlone = company <= 1
        }
        tracks = tracks.filter { time - $0.lastSeen <= patience(for: $0, among: people, group: group, chosen: chosen) }
        for index in freePeople.sorted() {
            count += 1
            let person = people[index]
            var track = Track(number: count, person: person, firstSeen: time, lastSeen: time, bodySeen: time)
            track.absorb(person, at: time, tuning: tuning)
            tracks.append(track)
        }
    }

    /// Moves everyone to where a new zoom puts them.
    mutating func rescale(by ratio: Double) {
        for index in tracks.indices { tracks[index].rescale(by: ratio) }
    }

    /// Someone chosen is looked for all over the picture, and for longer.
    private func isWaitedFor(_ track: Track, at time: Double, chosen: Int?) -> Bool {
        time - track.lastSeen <= (track.number == chosen ? tuning.longPatience : tuning.patience)
    }

    /// Someone of the group who vanishes where somebody else is now is probably behind them.
    private func patience(for track: Track, among people: [Person], group: Set<Int>, chosen: Int?) -> Double {
        if track.number == chosen { return tuning.longPatience }
        guard group.contains(track.number) else { return tuning.patience }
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
}
