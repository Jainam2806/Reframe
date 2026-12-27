import Testing

@testable import ReframeCore

@Suite("Analysis pace")
struct AnalysisPaceTests {
    @Test("slows down as the phone warms up, and stops before the camera has to")
    func pace() throws {
        let normal = try #require(AnalysisPace.interval(at: .normal))
        let warm = try #require(AnalysisPace.interval(at: .warm))
        let hot = try #require(AnalysisPace.interval(at: .hot))
        #expect(normal < warm && warm < hot)
        #expect((10...15).contains(1 / normal))
        #expect(1 / hot <= 5.01)
        #expect(AnalysisPace.interval(at: .critical) == nil)
        #expect(try #require(AnalysisPace.interval(at: .normal, isSavingPower: true)) > normal)
        #expect(AnalysisPace.interval(at: .hot, isSavingPower: true) == hot)
    }
}
