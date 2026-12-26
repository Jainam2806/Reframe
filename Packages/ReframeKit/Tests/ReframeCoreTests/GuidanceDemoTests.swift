import Testing

@testable import ReframeCore

@Suite("The demo on the first screen")
struct GuidanceDemoTests {
    private let demo = GuidanceDemo()

    @Test("shows one direction, the wait and the light, in a few seconds")
    func story() {
        let words = demo.beats.map { GuidanceWords.caption(for: $0.state, isCrooked: false) ?? "nothing" }
            .reduce(into: [String]()) { story, next in if story.last != next { story.append(next) } }
        #expect(words.first?.hasPrefix("Aim") == true, "\(words)")
        #expect(words.contains("Hold still"))
        #expect(words.last == "Now")
        #expect(words.count <= 4, "\(words)")
        #expect((30...70).contains(demo.beats.count), "\(demo.beats.count)")
    }

    @Test("moves smoothly and stays inside the drawn scene")
    func movement() {
        for (before, after) in zip(demo.beats, demo.beats.dropFirst()) {
            #expect(abs(after.corner.x - before.corner.x) <= 0.021)
        }
        let inside = 0...(GuidanceDemo.zoom - 1)
        #expect(demo.beats.allSatisfy { inside.contains($0.corner.x) && inside.contains($0.corner.y) })
        #expect(demo.before?.state.advice != nil)
        #expect(demo.after?.state.isAligned == true)
    }
}
