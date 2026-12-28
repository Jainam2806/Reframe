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

    @Test("looks for things less where nothing stood out, often where something did, and never in a selfie")
    func things() {
        func looks(_ things: [Subject], side: CameraSide = .back) -> Int {
            var pace = ObjectPace()
            return (0..<60).filter { frame in
                let isDue = pace.shouldLook(in: SceneReading(time: Double(frame) / 12, side: side))
                if isDue { pace.note(things: things) }
                return isDue
            }.count
        }
        let boat = Subject(object: FrameRect(x: 0.4, y: 0.4, width: 0.2, height: 0.2))
        #expect(looks([boat]) == 60)
        #expect((12...18).contains(looks([])))
        #expect(looks([boat], side: .front) == 0)
    }

    @Test("rests when nothing moves, and wakes up with the first step")
    func rest() {
        var watch = RestWatch()
        var random = SeededRandom(seed: 3)
        func looks(from start: Double, seconds: Double, isStill: Bool = true, x: (Double) -> Double) -> Int {
            (0..<Int(seconds * 12)).filter { index in
                let time = start + Double(index) / 12
                guard watch.isDue(at: time, isPhoneStill: isStill) else { return false }
                let friend = Figure(x: x(time), top: 0.3, height: 0.6)
                watch.note(
                    SceneReading(
                        time: time,
                        faces: [Play.shaken(friend.face, by: 0.002, &random)],
                        bodies: [Play.shaken(friend.body, by: 0.002, &random)]
                    )
                )
                return true
            }.count
        }
        #expect(looks(from: 0, seconds: 10) { _ in 0.4 } >= 118)
        #expect((10...17).contains(looks(from: 10.2, seconds: 4) { _ in 0.4 }), "about three times a second")
        #expect(looks(from: 14.2, seconds: 1, isStill: false) { _ in 0.4 } >= 11, "in a hand it never rests")
        // They start to walk: at most one slow look, and then every frame.
        #expect(looks(from: 15.3, seconds: 5) { 0.4 + ($0 - 15.3) * 0.08 } >= 54)
        // Slowly enough that no two frames differ much, a move is still a move.
        #expect(looks(from: 21, seconds: 20) { 0.3 + ($0 - 21) * 0.01 } > 200)

        _ = looks(from: 42, seconds: 12) { _ in 0.5 }
        let next = [54.05, 54.1].map { watch.isDue(at: $0, isPhoneStill: true) }
        #expect(next.contains(false))
        watch.wake()
        let isAwake = watch.isDue(at: 54.15, isPhoneStill: true)
        #expect(isAwake)
    }
}
