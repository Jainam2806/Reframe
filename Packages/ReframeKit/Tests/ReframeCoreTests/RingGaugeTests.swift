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

    @Test("closes only when lined up")
    func closes() {
        let almost = RingGauge(state: GuidanceState(advice: .init(move: .comeCloser, amount: 0)))
        #expect(lit(almost).count < RingGauge.count)
        #expect(lit(RingGauge(state: GuidanceState(isAligned: true))).count == RingGauge.count)
        #expect(lit(RingGauge(state: .nothing)).isEmpty)
    }
}
