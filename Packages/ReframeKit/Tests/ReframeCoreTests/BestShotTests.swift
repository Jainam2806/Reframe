import Testing

@testable import ReframeCore

@Suite("The best of three")
struct BestShotTests {
    /// Three friends next to each other. Nil for a face that is not found.
    private func photo(_ openness: [Double?], quality: [Double] = [0.5, 0.5, 0.5]) -> [EyeReading] {
        openness.enumerated().compactMap { index, open in
            open.map { open in
                let face = FrameRect(x: 0.2 + 0.25 * Double(index), y: 0.3, width: 0.1, height: 0.1)
                var reading = EyeReading(face: face, openness: open)
                reading.quality = quality[index]
                return reading
            }
        }
    }

    @Test("takes the photo with the most open eyes")
    func eyes() {
        let best = BestShot.pick(from: [photo([0.3, 0.02, 0.3]), photo([0.3, 0.3, 0.29]), photo([0.01, 0.3, 0.3])])
        #expect(best == (1, 0))
        let least = BestShot.pick(from: [
            photo([0.02, 0.02, 0.3]), photo([0.3, 0.02, 0.3]), photo([0.02, 0.3, 0.02]),
        ])
        #expect(least == (1, 1))
    }

    @Test("the first one stays when all are alike, and gives way to a clearly better one")
    func ties() {
        let alike = photo([0.3, 0.3, 0.3])
        #expect(BestShot.pick(from: [alike, photo([0.32, 0.31, 0.3], quality: [0.52, 0.5, 0.51]), alike]).index == 0)
        let sharp = photo([0.3, 0.3, 0.3], quality: [0.9, 0.8, 0.9])
        #expect(BestShot.pick(from: [alike, alike, sharp]).index == 2)
    }

    @Test("somebody whom the model likes less does not decide against a photo")
    func fair() {
        // The second friend always gets a low number. Only the change in their own number counts.
        let first = photo([0.3, 0.3, 0.3], quality: [0.9, 0.2, 0.9])
        let second = photo([0.3, 0.3, 0.3], quality: [0.9, 0.3, 0.9])
        #expect(BestShot.pick(from: [first, second]).index == 1)
    }

    @Test("closed in every photo is told by the live picture, and sunglasses are no blink")
    func live() {
        let all = [photo([0.02, 0.3, 0.3]), photo([0.02, 0.3, 0.3])]
        let look = photo([0.3, 0.3, 0.3])
        #expect(BestShot.pick(from: all, live: [look, look, look]) == (0, 1))
        #expect(BestShot.pick(from: [photo([0.05, 0.3, 0.3]), photo([0.01, 0.3, 0.3])]).closed == 0)
    }

    @Test("a face that is turned away or covered counts against a photo, and a stranger passing by does not")
    func missing() {
        let whole = photo([0.3, 0.3, 0.3])
        #expect(BestShot.pick(from: [photo([0.3, nil, 0.3]), whole, whole]).index == 1)
        #expect(BestShot.pick(from: [photo([0.3, 0.3, nil]), photo([0.3, 0.3, nil]), whole]).index == 0)
    }

    @Test("a stranger who walks in behind them does not beat the moment that was chosen")
    func stranger() {
        let friends = photo([0.3, 0.3, 0.3])
        let passing = EyeReading(face: FrameRect(x: 0.8, y: 0.35, width: 0.06, height: 0.06), openness: 0.3)
        #expect(BestShot.pick(from: [friends, friends + [passing], friends + [passing]]).index == 0)
    }

    @Test("one wild reading is no blink of all the others")
    func wild() {
        let looks = [0.3, 0.3, 0.8, 0.3, 0.3, 0.3].map { photo([$0, 0.3, 0.3]) }
        let usual = photo([0.3, 0.3, 0.3])
        #expect(BestShot.pick(from: [usual, usual, usual], live: looks) == (0, 0))
        #expect(BestShot.pick(from: [usual, photo([0.8, 0.3, 0.3]), usual], live: looks) == (0, 0))
    }

    @Test("a face without a number is not the best one")
    func noNumber() {
        var silent = photo([0.3, 0.3, 0.3])
        for index in silent.indices { silent[index].quality = nil }
        let good = photo([0.3, 0.3, 0.3], quality: [0.9, 0.9, 0.9])
        let better = photo([0.3, 0.3, 0.3], quality: [0.95, 0.95, 0.95])
        #expect(BestShot.pick(from: [good, silent, better]).index == 0)
    }

    @Test("somebody who moves is still the same person")
    func moving() {
        let steps = [(0.2, 0.02), (0.32, 0.3), (0.44, 0.3)].map { place, open in
            [EyeReading(face: FrameRect(x: place, y: 0.3, width: 0.1, height: 0.1), openness: open)]
                + photo([nil, nil, 0.3])
        }
        #expect(BestShot.pick(from: steps).index == 1)
    }

    @Test("without faces or with one photo it is the first")
    func nothing() {
        #expect(BestShot.pick(from: [[], [], []]) == (0, 0))
        #expect(BestShot.pick(from: []) == (0, 0))
        #expect(BestShot.pick(from: [photo([0.3, 0.3, 0.3])]) == (0, 0))
    }
}
