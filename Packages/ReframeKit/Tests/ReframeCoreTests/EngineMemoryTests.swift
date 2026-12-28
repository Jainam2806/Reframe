import Testing

@testable import ReframeCore

@Suite("What the guidance remembers while the picture is covered")
struct EngineMemoryTests {
    /// Friends in front of the phone, and a photo that is opened now and then.
    private struct Friends {
        var engine = GuidanceEngine()
        var time = 0.0
        var side = CameraSide.back
        var hold = DeviceHold.portrait
        private var random = SeededRandom(seed: 3)

        /// What it said and whether the light was on, ten times a second.
        mutating func watch(_ seconds: Double, _ figures: [Figure]) -> [GuidanceState] {
            (0..<Int((seconds * 10).rounded())).map { _ in
                time += 0.1
                var reading = SceneReading(
                    time: time,
                    faces: figures.map { Play.shaken($0.face, by: 0.002, &random) },
                    bodies: figures.map { Play.shaken($0.body, by: 0.002, &random) },
                    hold: hold
                )
                reading.side = side
                return engine.update(reading)
            }
        }

        mutating func cover(for seconds: Double) {
            engine.pause()
            time += seconds
        }
    }

    /// Four of them in an upright picture: "Turn sideways" is offered once.
    private let row = [0.12, 0.37, 0.63, 0.88].map { Figure(x: $0, top: 0.4, height: 0.42) }

    private func offers(_ states: [GuidanceState]) -> Bool { states.contains { $0.advice?.move == .turnSideways } }

    @Test("what was offered is not offered again after a look at a photo, even when nobody is there at first")
    func offeredOnce() {
        var play = Friends()
        #expect(offers(play.watch(8, row)))
        play.cover(for: 40)
        _ = play.watch(0.1, [])
        #expect(!offers(play.watch(8, row)))
    }

    @Test("a selfie, the phone held another way, a long break and a fresh start begin again")
    func newPictures() {
        let changes: [(inout Friends) -> Void] = [
            { $0.cover(for: 90) },
            { $0.engine.reset() },
            { play in
                play.cover(for: 1)
                play.hold = .landscapeLeft
                _ = play.watch(1, [])
                play.cover(for: 1)
                play.hold = .portrait
            },
            { play in
                play.cover(for: 1)
                play.side = .front
            },
        ]
        for (index, change) in changes.enumerated() {
            var play = Friends()
            #expect(offers(play.watch(8, row)))
            change(&play)
            #expect(offers(play.watch(8, row)), "change \(index)")
        }
    }

    /// Seconds until it gives up on the friend at the edge, who does not fit.
    private func patience(_ play: inout Friends, isCovered: Bool) -> Double {
        let crowd = [0.02, 0.3, 0.58, 0.86].map { Figure(x: $0, top: 0.3, height: 0.6) }
        play.hold = .landscapeLeft
        var waited = 0.0
        while !play.engine.room.isAccepted, waited < 30 {
            if isCovered, waited > 5, waited < 5.15 { play.cover(for: 40) }
            _ = play.watch(0.1, crowd)
            waited += 0.1
        }
        return waited
    }

    @Test("the wait for a friend who does not fit goes on where it was")
    func waiting() {
        var plain = Friends()
        var covered = Friends()
        let whole = patience(&plain, isCovered: false)
        #expect(whole > 7 && whole < 12)
        #expect(abs(patience(&covered, isCovered: true) - whole) < 0.5)
        // Whoever turns to a selfie has not waited for that one yet.
        covered.cover(for: 1)
        covered.side = .front
        _ = covered.watch(0.2, row)
        #expect(!covered.engine.room.isAccepted)
    }

    @Test("the time under an open photo does not count, and a clock may start again")
    func steadyTime() {
        var clock = EngineTime()
        func seen(_ time: Double) -> Double { clock.steady(SceneReading(time: time)).time }
        #expect([seen(10), seen(11)] == [10, 11])
        clock.pause()
        #expect([seen(50), seen(51)] == [11, 12])
        clock.pause()
        #expect([seen(1), seen(2.5)] == [12, 13.5])
        #expect([seen(0), seen(1)] == [13.5, 14.5])
    }

    @Test("whatever the camera followed is let go when everything starts over")
    func letsGo() {
        var engine = GuidanceEngine()
        let box = FrameRect(centre: FramePoint(x: 0.5, y: 0.5), width: 0.2, height: 0.2)
        engine.choose(at: FramePoint(x: 0.5, y: 0.5))
        for step in 0..<5 {
            _ = engine.update(SceneReading(time: Double(step) / 10, objects: [Subject(object: box)]))
        }
        #expect(engine.takeOrder() != nil)
        engine.reset()
        #expect(engine.takeOrder() == .stop)
    }
}
