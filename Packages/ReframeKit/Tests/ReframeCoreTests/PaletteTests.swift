import Testing

@testable import ReframeCore

@Suite("Palette")
struct PaletteTests {
    @Test("contrast runs from 1 to 21")
    func scale() {
        #expect(abs(Tint(0x000000).contrast(with: Tint(0xFFFFFF)) - 21) < 0.01)
        #expect(Tint(0x808080).contrast(with: Tint(0x808080)) == 1)
    }

    @Test("everything on the camera body is readable")
    func readable() {
        let palette = Palette.ring
        #expect(palette.ink.contrast(with: palette.body) >= 7)
        #expect(palette.quietInk.contrast(with: palette.body) >= 7)
        #expect(palette.signal.contrast(with: palette.body) >= 4.5)
        #expect(palette.onSignal.contrast(with: palette.signal) >= 4.5)
        #expect(palette.onSignal.contrast(with: palette.ink) >= 7)
    }
}
