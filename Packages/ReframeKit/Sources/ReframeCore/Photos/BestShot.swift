import Foundation

/// Picks the best of a few photos of the same people, taken right after each other.
///
/// Every face is compared with itself only. Eyes and faces differ so much from person to person that a score across
/// people would prefer some of them.
public enum BestShot {
    /// A face that cannot be found is turned away or covered, which is nearly as bad as closed eyes.
    private static let missing = 0.8
    /// A later photo has to be clearly better. The first one is the moment that somebody chose.
    private static let lead = 0.06

    /// - Parameters:
    ///   - photos: The faces in each photo, in the order they were taken.
    ///   - live: The same people in the live picture, for whoever has their eyes closed in every photo.
    /// - Returns: The number of the photo, and how many people have their eyes closed in it.
    public static func pick(from photos: [[EyeReading]], live: [[EyeReading]] = []) -> (index: Int, closed: Int) {
        let people = people(in: photos)
        guard !people.isEmpty else { return (0, 0) }
        var faults = [Double](repeating: 0, count: photos.count)
        var closed = [Int](repeating: 0, count: photos.count)
        var worth = [Double](repeating: 0, count: photos.count)
        for person in people {
            let usual = usual(of: person, in: photos, live: live)
            let qualities = person.compactMap { $0?.quality }
            let (best, least) = (qualities.max() ?? 0, qualities.min() ?? 0)
            for (index, reading) in person.enumerated() {
                guard let reading else {
                    faults[index] += missing
                    continue
                }
                // Sunglasses and sleeping children are nobody's fault.
                if usual >= BlinkCheck.leastUsual, reading.openness < usual * BlinkCheck.closed {
                    faults[index] += 1
                    closed[index] += 1
                }
                worth[index] += best > 0 ? (reading.quality ?? least) / best / Double(people.count) : 0
            }
        }
        var index = 0
        for next in photos.indices.dropFirst() {
            if faults[next] < faults[index] - 0.01
                || faults[next] < faults[index] + 0.01 && worth[next] > worth[index] + lead
            {
                index = next
            }
        }
        return (index, closed[index])
    }

    /// How far this person's eyes are open most of the time. One reading can be wild, so the widest is not enough.
    private static func usual(of person: [EyeReading?], in photos: [[EyeReading]], live: [[EyeReading]]) -> Double {
        var all = person.compactMap { $0?.openness }
        if let index = person.firstIndex(where: { $0 != nil }), let face = person[index] {
            all += live.compactMap { nearest(to: face, among: photos[index], in: $0)?.openness }
        }
        all.sort()
        return all.isEmpty ? 0 : all[all.count * 3 / 4]
    }

    /// Everybody who is large enough and in at least two of the photos, with their face in each.
    private static func people(in photos: [[EyeReading]]) -> [[EyeReading?]] {
        // Somebody who walks in behind them is smaller than they are.
        let own = (photos.first ?? []).map(\.face.width).filter { $0 >= BlinkCheck.smallestFace }.min() ?? 0
        var people: [[EyeReading?]] = []
        for (index, photo) in photos.enumerated() {
            let least = max(BlinkCheck.smallestFace, index > 0 ? own * 0.75 : 0)
            for face in photo where face.face.width >= least {
                guard !people.contains(where: { $0[index] == face }) else { continue }
                var person = [EyeReading?](repeating: nil, count: photos.count)
                person[index] = face
                var last = (face: face, index: index)
                for other in photos.indices where other > index {
                    guard let next = nearest(to: last.face, among: photos[last.index], in: photos[other]) else {
                        continue
                    }
                    person[other] = next
                    last = (next, other)
                }
                people.append(person)
            }
        }
        return people.filter { $0.compactMap(\.self).count * 2 >= photos.count }
    }

    /// The same person a moment later. Nobody moves much further than their own face.
    /// - Parameter all: Everyone in the picture that the face is from. A face that fits one of them better is theirs.
    private static func nearest(
        to face: EyeReading,
        among all: [EyeReading],
        in others: [EyeReading]
    ) -> EyeReading? {
        func gap(_ one: EyeReading, _ other: EyeReading) -> Double {
            hypot(other.face.centre.x - one.face.centre.x, other.face.centre.y - one.face.centre.y)
        }
        return
            others
            .filter { other in
                gap(face, other) < face.face.width * 1.5
                    && !all.contains { $0 != face && gap($0, other) < gap(face, other) }
            }
            .min { gap(face, $0) < gap(face, $1) }
    }
}
