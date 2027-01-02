import Testing

@testable import ReframeCore

@Suite("Guidance words")
struct GuidanceWordsTests {
    @Test("every move has its own words, near and far")
    func unique() {
        // The phone is upright or sideways, so those have no small version.
        let captions =
            ["Turn sideways", "Turn upright"]
            + Move.allCases.filter { $0 != .turnSideways && $0 != .turnUpright }.flatMap { move in
                [true, false].map { GuidanceWords.caption(for: .init(move: move, amount: 0.5, isSmall: $0)) }
            }
        #expect(Set(captions).count == captions.count)
        #expect(GuidanceWords.caption(for: .init(move: .turnSideways, amount: 1)) == "Turn sideways")
        #expect(captions.allSatisfy { $0.count <= 14 }, "has to fit on one line")
    }

    @Test("selfies are about moving the phone, not turning it")
    func selfie() {
        let moving = GuidanceState(advice: .init(move: .turnLeft, amount: 1), side: .front)
        #expect(GuidanceWords.caption(for: moving, isCrooked: false) == "Phone left")
        #expect(GuidanceWords.spoken(for: .tiltUp, side: .front) == "Move the phone up")
    }

    @Test("VoiceOver gets a full sentence for every move")
    func spoken() {
        for side in [CameraSide.back, .front] {
            let all = Move.allCases.flatMap { move in
                [false, true].map { GuidanceWords.spoken(for: move, side: side, isSmall: $0) }
            }
            // Turning the phone has no small version.
            #expect(Set(all).count == all.count - 2)
        }
        #expect(GuidanceWords.spoken(for: .turnLeft, isSmall: true) == "Turn the phone a bit to the left")
    }

    @Test("whoever is sent backwards is told to look first, and nobody else is")
    func lookBehind() {
        func warning(_ state: GuidanceState, isCrooked: Bool = false) -> String? {
            GuidanceWords.warning(for: state, isCrooked: isCrooked)
        }
        for isSmall in [true, false] {
            let back = GuidanceState.Advice(move: .stepBack, amount: 0.5, isSmall: isSmall)
            #expect(warning(GuidanceState(advice: back)) == "Look behind you first")
            #expect(warning(GuidanceState(advice: back), isCrooked: true) != nil, "the words still say to step back")
            #expect(warning(GuidanceState(advice: back, side: .front)) == nil)
        }
        var stuck = GuidanceState(advice: .init(move: .stepBack, amount: 1))
        stuck.isStuck = true
        #expect(warning(stuck) == "Look behind you first, or just shoot")
        for move in Move.allCases where move != .stepBack {
            #expect(warning(GuidanceState(advice: .init(move: move, amount: 1))) == nil)
        }
        var close = GuidanceState()
        close.hint = .tooClose
        #expect(warning(close) != nil)
        #expect(warning(close, isCrooked: true) == nil, "the words say to straighten")
        close.isAligned = true
        #expect(warning(close) == nil && GuidanceWords.beside(close)?.contains("look behind you") == true)
        close.isAligned = false
        close.advice = .init(move: .turnLeft, amount: 1)
        #expect(warning(close) == nil)
    }

    @Test("framing first, then the horizon, then the good news")
    func order() {
        let moving = GuidanceState(advice: .init(move: .tiltUp, amount: 1))
        #expect(GuidanceWords.caption(for: moving, isCrooked: true) == "Aim up")

        let aligned = GuidanceState(isAligned: true)
        #expect(GuidanceWords.caption(for: aligned, isCrooked: true) == GuidanceWords.straighten)
        #expect(GuidanceWords.caption(for: aligned, isCrooked: false) == GuidanceWords.aligned)
        #expect(GuidanceWords.caption(for: .nothing, isCrooked: false) == nil)

        #expect(GuidanceWords.spoken(for: moving, isCrooked: true) == "Tilt the phone up")
        #expect(GuidanceWords.spoken(for: aligned, isCrooked: true) == "Straighten the phone")
        #expect(
            GuidanceWords.spoken(for: aligned, isCrooked: true, wheel: .left)
                == "Turn the phone a little to the left, like a wheel"
        )
        #expect(GuidanceWords.spoken(for: aligned, isCrooked: false) == "Lined up. Take the photo.")
        #expect(GuidanceWords.spoken(for: .nothing, isCrooked: false) == nil)
    }

    @Test("a hint that comes and goes does not start the good news again")
    func hintBeside() {
        var aligned = GuidanceState(isAligned: true)
        let before = GuidanceWords.spoken(for: aligned, isCrooked: false)
        #expect(GuidanceWords.spokenBeside(aligned) == nil)
        aligned.hint = .passerBy
        #expect(GuidanceWords.spoken(for: aligned, isCrooked: false) == before)
        #expect(GuidanceWords.spokenBeside(aligned)?.contains("Somebody else") == true)
        aligned.isAligned = false
        #expect(GuidanceWords.spokenBeside(aligned) == nil)
    }

    @Test("the last words that VoiceOver said are true")
    func lastWords() {
        var lines = SpokenLines()
        let start = ContinuousClock.now
        let said = [("Lined up", 0), ("Lined up", 1), ("Turn left", 1.4), ("Lined up", 2.8), ("Lined up", 7)]
            .map { line, time in lines.isNew(line, at: start + .seconds(time)) }
        #expect(said == [true, false, true, true, true])
    }

    @Test("people are counted in words")
    func people() {
        #expect([0, 1, 5].map(GuidanceWords.people) == ["Nobody in view", "1 person", "5 people"])
    }
}
