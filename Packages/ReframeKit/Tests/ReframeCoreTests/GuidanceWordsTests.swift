import Testing

@testable import ReframeCore

@Suite("Guidance words")
struct GuidanceWordsTests {
    @Test("every move has its own words, near and far")
    func unique() {
        let captions = Move.allCases.flatMap { move in
            [true, false].map { GuidanceWords.caption(for: .init(move: move, amount: 0.5, isSmall: $0)) }
        }
        #expect(Set(captions).count == captions.count)
        #expect(captions.allSatisfy { $0.count <= 14 }, "has to fit on one line")
    }

    @Test("selfies are about moving the phone, not turning it")
    func selfie() {
        let moving = GuidanceState(advice: .init(move: .turnLeft, amount: 1), side: .front)
        #expect(GuidanceWords.caption(for: moving, level: nil) == "Phone left")
        #expect(GuidanceWords.spoken(for: .tiltUp, side: .front) == "Move the phone up")
    }

    @Test("VoiceOver gets a full sentence for every move")
    func spoken() {
        #expect(Set(Move.allCases.map { GuidanceWords.spoken(for: $0) }).count == Move.allCases.count)
    }

    @Test("framing first, then the horizon, then the good news")
    func order() {
        let tilted = LevelReading.horizon(tilt: 4)
        let moving = GuidanceState(advice: .init(move: .tiltUp, amount: 1))
        #expect(GuidanceWords.caption(for: moving, level: tilted) == "Up")

        let aligned = GuidanceState(isAligned: true)
        #expect(GuidanceWords.caption(for: aligned, level: tilted) == GuidanceWords.straighten)
        #expect(GuidanceWords.caption(for: aligned, level: .horizon(tilt: 0.4)) == GuidanceWords.aligned)
        #expect(GuidanceWords.caption(for: aligned, level: .horizon(tilt: 30)) == GuidanceWords.aligned)
        #expect(GuidanceWords.caption(for: .nothing, level: .flat(offset: FramePoint(x: 0, y: 0))) == nil)
    }
}
