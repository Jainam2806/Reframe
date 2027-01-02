import Testing

@testable import ReframeCore

@Suite("Advice that nobody follows")
struct PatienceTests {
    /// Somebody who stands far away, seen from a railing.
    private struct Railing {
        var engine = GuidanceEngine()
        var time = 0.0
        var state = GuidanceState.nothing

        var side = CameraSide.back

        mutating func watch(_ seconds: Double, _ figure: Figure = Figure(x: 0.82, top: 0.62, height: 0.2)) {
            for _ in 0..<Int(seconds * 10) {
                time += 0.1
                var reading = SceneReading(time: time, faces: [figure.face], bodies: [figure.body])
                reading.side = side
                state = engine.update(reading)
            }
        }
    }

    @Test("says after a while that it is fine to shoot, and is quiet once somebody did")
    func quiet() throws {
        var play = Railing()
        play.watch(3)
        let move = try #require(play.state.advice?.move)
        #expect(!play.state.isStuck)
        play.watch(5)
        #expect(play.state.isStuck && play.state.advice?.move == move)

        play.engine.photoTaken()
        play.watch(20)
        #expect(play.state.advice == nil && !play.state.isStuck && !play.state.isAligned)
        #expect(play.state.frame == nil, "a frame that nobody asks for is in the way")
        // Another photo of the same people, much later.
        play.watch(45)
        #expect(play.state.advice != nil)
    }

    @Test("a safety shot right after the advice came up decides nothing, and nothing lights up by itself")
    func safetyShot() {
        var play = Railing()
        play.watch(1.5)
        play.engine.photoTaken()
        play.watch(2)
        #expect(play.state.advice != nil && !play.state.isDecided)
        // A little beside the right place, told to move and not willing to.
        let nearly = Figure(x: 0.42, top: 0.2, height: 0.7)
        var beside = Railing()
        beside.watch(3, Figure(x: 0.2, top: 0.2, height: 0.7))
        beside.watch(4, nearly)
        guard beside.state.advice != nil else { return }
        beside.engine.photoTaken()
        beside.watch(5, nearly)
        #expect(!beside.state.isAligned)
    }

    @Test("a look at the photo does not change what was decided")
    func covered() {
        var play = Railing()
        play.watch(4)
        play.engine.photoTaken()
        play.watch(1)
        play.engine.pause()
        play.time += 6
        play.watch(3)
        #expect(play.state.advice == nil && play.state.isDecided)
        // The other camera is another photo.
        play.side = .front
        play.engine.pause()
        play.watch(3)
        #expect(play.state.advice != nil)
    }

    @Test("somebody else is a new photo")
    func somebodyElse() {
        var play = Railing()
        play.watch(3)
        play.engine.photoTaken()
        play.watch(2)
        #expect(play.state.advice == nil && play.state.isDecided)
        for _ in 0..<70 {
            play.time += 0.1
            play.state = play.engine.update(SceneReading(time: play.time))
        }
        play.watch(3)
        #expect(play.state.advice != nil)
    }

    @Test("a photo that followed the advice silences nothing, and products are never let off")
    func exceptions() {
        var patience = Patience()
        patience.photoTaken()
        #expect(!patience.isDecided)
        var engine = GuidanceEngine(product: ProductStyle())
        let box = FrameRect(centre: FramePoint(x: 0.2, y: 0.5), width: 0.2, height: 0.2)
        var state = GuidanceState.nothing
        for step in 0..<60 {
            if step == 30 { engine.photoTaken() }
            state = engine.update(SceneReading(time: Double(step) / 10, objects: [Subject(object: box)]))
        }
        #expect(state.advice != nil)
    }

    @Test("getting closer is not being stuck, however slowly")
    func slowly() {
        var patience = Patience()
        for step in 0..<200 {
            let advice = GuidanceState.Advice(
                move: step % 20 < 10 ? .comeCloser : .zoomIn,
                amount: 1 - Double(step) / 220
            )
            let isStuck = patience.isStuck(on: advice, at: Double(step) / 10)
            #expect(!isStuck)
        }
        let isStuck = patience.isStuck(on: .init(move: .comeCloser, amount: 0.09), at: 28)
        #expect(isStuck)
    }
}
