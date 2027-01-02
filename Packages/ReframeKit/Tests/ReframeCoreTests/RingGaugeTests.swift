import Testing

@testable import ReframeCore

@Suite("Ring gauge")
struct RingGaugeTests {
    private func lit(_ gauge: RingGauge) -> [Int] { (0..<RingGauge.count).filter(gauge.isLit) }

    @Test("as a timer it starts full, goes out evenly on both sides, and the top is last")
    func clock() {
        #expect(lit(RingGauge(timeLeft: 1)).count == RingGauge.count)
        let counts = stride(from: 10, through: 1, by: -1).map { lit(RingGauge(timeLeft: Double($0) / 10)).count }
        #expect(zip(counts, counts.dropFirst()).allSatisfy { $0 > $1 }, "\(counts)")
        let last = lit(RingGauge(timeLeft: 0.1))
        #expect(last.contains(0) && last.allSatisfy { $0 <= 4 || $0 >= RingGauge.count - 4 }, "\(last)")
        #expect(last.filter { $0 != 0 }.allSatisfy { last.contains(RingGauge.count - $0) })
    }

    @Test("a crooked phone or a friend who left is no reason to hold still")
    func noReasonToHold() {
        func play(isStraight: Bool, leavesAfter: Int = .max) -> [GuidanceState] {
            var engine = GuidanceEngine()
            let friend = Figure(x: 1.0 / 3, top: 0.303, height: 0.6)
            return (0..<36).map { index in
                engine.update(
                    SceneReading(
                        time: Double(index) / 12,
                        faces: index < leavesAfter ? [friend.face] : [],
                        bodies: index < leavesAfter ? [friend.body] : []
                    ),
                    isStraight: isStraight
                )
            }
        }
        let crooked = play(isStraight: false)
        #expect(crooked.allSatisfy { RingGauge(state: $0).fill == 0 })
        #expect(GuidanceWords.caption(for: crooked[20], isCrooked: true) == "Straighten")
        let left = play(isStraight: true, leavesAfter: 12)
        #expect(left[11].isAligned)
        #expect(left[12...].allSatisfy { !$0.isHolding })
    }

    @Test("between the last advice and the light it says to hold still, and the ring never goes dark")
    func holdStill() {
        var engine = GuidanceEngine()
        var fills: [Double] = []
        var words: [String?] = []
        for index in 0..<24 {
            // Arrives after half a second and stays.
            let friend = Figure(x: max(1.0 / 3, 0.5 - Double(index) * 0.03), top: 0.303, height: 0.6)
            let state = engine.update(
                SceneReading(time: Double(index) / 12, faces: [friend.face], bodies: [friend.body])
            )
            fills.append(RingGauge(state: state).fill)
            words.append(GuidanceWords.caption(for: state, isCrooked: false))
        }
        #expect(fills.allSatisfy { $0 > 0.1 }, "\(fills)")
        #expect(words.contains("Hold still"), "\(words)")
        #expect(words.last == "Now")
        #expect(!words.contains(nil))
    }

    @Test("lights up around the side to move toward")
    func side() {
        let gauge = RingGauge(state: GuidanceState(advice: .init(move: .turnRight, amount: 1)))
        let marks = lit(gauge)
        #expect(marks.contains(15), "three o'clock")
        #expect(!marks.contains(45), "nine o'clock")
        #expect(marks.map { $0 - 15 }.reduce(0, +) == 0, "even on both sides")
    }

    @Test("wraps around the top")
    func top() {
        let marks = lit(RingGauge(heading: 0, fill: 0.1))
        #expect(marks == [0, 1, 2, 3, 57, 58, 59])
    }

    @Test("size lights up from four sides, so it never looks like a direction")
    func size() {
        let marks = lit(RingGauge(state: GuidanceState(advice: .init(move: .comeCloser, amount: 1))))
        #expect(Set([0, 15, 30, 45]).isSubset(of: marks))
        #expect(!marks.contains(7) && !marks.contains(37))
        let upward = lit(RingGauge(state: GuidanceState(advice: .init(move: .tiltUp, amount: 1))))
        #expect(marks != upward)
    }

    @Test("the light grows without jumps")
    func smooth() {
        for heading in [nil, 90.0] {
            for fill in stride(from: 0.02, to: 0.98, by: 0.01) {
                for mark in 0..<RingGauge.count {
                    let before = RingGauge(heading: heading, fill: fill).strength(of: mark)
                    let after = RingGauge(heading: heading, fill: fill + 0.01).strength(of: mark)
                    #expect(after >= before && after - before < 0.3)
                }
            }
        }
    }

    @Test("closes only when lined up")
    func closes() {
        let almost = RingGauge(state: GuidanceState(advice: .init(move: .comeCloser, amount: 0)))
        #expect(lit(almost).count < RingGauge.count)
        #expect(lit(RingGauge(state: GuidanceState(isAligned: true))).count == RingGauge.count)
        #expect(lit(RingGauge(state: .nothing)).isEmpty)
    }
}
