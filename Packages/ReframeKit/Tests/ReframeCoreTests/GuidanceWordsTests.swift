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
        #expect(Set(Move.allCases.map { GuidanceWords.spoken(for: $0) }).count == Move.allCases.count)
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
        #expect(GuidanceWords.spoken(for: aligned, isCrooked: false)?.hasPrefix("Lined up") == true)
        #expect(GuidanceWords.spoken(for: .nothing, isCrooked: false) == nil)
    }
}
