import Testing

@testable import ReframeCore

@Suite("Ring gauge")
struct RingGaugeTests {
    private func lit(_ gauge: RingGauge) -> [Int] { (0..<RingGauge.count).filter(gauge.isLit) }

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
