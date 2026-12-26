import ReframeCore
import Testing

@testable import CameraFeature

@MainActor
@Suite("Tips on the screen")
struct TipModelTests {
    @Test("shows a tip and puts it away by itself")
    func shows() async {
        let model = TipModel(giver: SimulatedTipGiver(tip: .hardSun), stay: .seconds(0.1))
        #expect(model.isAvailable)
        let work = model.ask(hold: .portrait)
        #expect(model.state == .thinking)
        while model.state == .thinking { await Task.yield() }
        #expect(model.state == .shown(.hardSun, .back))
        await work?.value
        #expect(model.state == .idle)
    }

    @Test("a second tap puts it away, and an old answer never comes back")
    func putsAway() async {
        let model = TipModel(giver: SimulatedTipGiver(), stay: .seconds(5))
        let work = model.ask(hold: .portrait)
        #expect(model.ask(hold: .portrait) == nil)
        await work?.value
        #expect(model.state == .idle)
    }

    @Test("stays for people who listen, until something changes")
    func stays() async {
        let model = TipModel(giver: SimulatedTipGiver(), stay: .zero)
        model.goesAway = false
        await model.ask(hold: .portrait, side: .front)?.value
        #expect(model.state == .shown(.lightBehind, .front))
        model.dismiss()
        #expect(model.state == .idle)
        await model.prepare(after: .zero)
    }

    @Test("says so when there is no tip, and hides without the model")
    func none() async {
        let model = TipModel(giver: SimulatedTipGiver(tip: nil), stay: .seconds(5))
        model.ask(hold: .portrait)
        while model.state == .thinking { await Task.yield() }
        #expect(model.state == .none)
        #expect(!TipModel(giver: SimulatedTipGiver(isAvailable: false)).isAvailable)
        #expect(!TipModel().isAvailable)
    }
}
