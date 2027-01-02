import Foundation
import Testing

@testable import ReframeCore

@Suite("Film looks")
struct FilmLookTests {
    private static let skins: [Tint] = [0x2A1711, 0x3B2219, 0x4A2C1D, 0x6B4226, 0x8D5B3A, 0xB97A57, 0xD9A282, 0xF0C8AE]
        .map { Tint($0) }
    private static let steps = stride(from: 0.0, through: 1, by: 1.0 / 32)

    private func difference(_ first: Tint, _ second: Tint) -> Double {
        max(abs(first.red - second.red), abs(first.green - second.green), abs(first.blue - second.blue))
    }

    @Test("colours survive the trip through OkLab", arguments: [ScreenSpace.standard, .displayP3])
    func roundTrip(space: ScreenSpace) {
        for red in stride(from: 0.0, through: 1, by: 0.2) {
            for green in stride(from: 0.0, through: 1, by: 0.2) {
                for blue in stride(from: 0.0, through: 1, by: 0.2) {
                    let color = Tint(red: red, green: green, blue: blue)
                    #expect(difference(OkLab(color, in: space).color(in: space), color) < 0.002)
                }
            }
        }
    }

    @Test("Natural changes nothing")
    func natural() {
        for skin in Self.skins { #expect(difference(FilmLook.natural.develop(skin), skin) < 0.002) }
    }

    @Test("greys keep their order, so nothing turns into a negative", arguments: FilmLook.all)
    func order(look: FilmLook) {
        let lights = Self.steps.map { OkLab(look.develop(Tint(red: $0, green: $0, blue: $0)), in: .standard).light }
        for (darker, brighter) in zip(lights, lights.dropFirst()) { #expect(brighter > darker - 1e-6) }
        #expect(lights[0] < 0.22, "black stays dark")
        #expect(lights[32] > 0.94, "white stays white")
    }

    @Test("a night sky does not turn into a colour", arguments: FilmLook.all)
    func nightSky(look: FilmLook) {
        for grey in [0.0, 0.03] {
            let sky = look.develop(Tint(red: grey, green: grey, blue: grey))
            let colours = [sky.red, sky.green, sky.blue]
            #expect((colours.max() ?? 1) - (colours.min() ?? 0) < 0.05, "\(look.name): \(colours)")
        }
    }

    @Test("skin of every shade keeps its hue and its brightness", arguments: FilmLook.all.filter { $0.id != "silver" })
    func skin(look: FilmLook) {
        for skin in Self.skins {
            let before = OkLab(skin, in: .standard)
            let after = OkLab(look.develop(skin), in: .standard)
            let turn = abs((after.hue - before.hue + 540).truncatingRemainder(dividingBy: 360) - 180)
            #expect(turn < 14, "\(look.name): \(turn) degrees")
            #expect(abs(after.light - before.light) < 0.09)
            #expect(after.chroma > before.chroma * 0.6 && after.chroma < before.chroma * 1.6)
        }
    }

    @Test("Silver has almost no colour left")
    func silver() throws {
        let look = try #require(FilmLook.all.last)
        for color in [Tint(0xFF0000), Tint(0x00FF00), Tint(0x3366CC)] {
            #expect(OkLab(look.develop(color), in: .standard).chroma < 0.01)
        }
    }

    @Test("a sky that gets lighter has no bands", arguments: FilmLook.all)
    func smooth(look: FilmLook) {
        for (start, end) in [(Tint(0x1F4E8C), Tint(0xBFD8EE)), (Tint(0x402014), Tint(0xF2C9A8))] {
            let colors = Self.steps.map { share in
                look.develop(
                    Tint(
                        red: start.red + (end.red - start.red) * share,
                        green: start.green + (end.green - start.green) * share,
                        blue: start.blue + (end.blue - start.blue) * share
                    )
                )
            }
            for (first, second) in zip(colors, colors.dropFirst()) { #expect(difference(first, second) < 0.06) }
        }
    }

    @Test("the cube holds the look, red first")
    func cube() throws {
        let look = try #require(FilmLook.all.dropFirst().first)
        let cube = ColorCube(look: look, in: .standard, size: 5)
        #expect(cube.values.count == 5 * 5 * 5 * 4)
        #expect(cube.values.allSatisfy { (0...1).contains($0) })
        let index = (1 * 25 + 2 * 5 + 3) * 4
        let color = look.develop(Tint(red: 0.75, green: 0.5, blue: 0.25))
        #expect(abs(Double(cube.values[index]) - color.red) < 1e-6)
        #expect(abs(Double(cube.values[index + 2]) - color.blue) < 1e-6)
    }

    @Test("every look has its own id and name")
    func names() {
        #expect(Set(FilmLook.all.map(\.id)).count == FilmLook.all.count)
        #expect(Set(FilmLook.all.map(\.name)).count == FilmLook.all.count)
    }
}
