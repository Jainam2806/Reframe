import Foundation
import Testing

@testable import ReframeCore

@Suite("Reframing a photo")
struct RecutTests {
    private func friend(x: Double, top: Double, height: Double) -> Subject {
        let figure = Figure(x: x, top: top, height: height)
        return Subject(people: [Person(box: figure.body, face: figure.face)])
    }

    @Test("a photo that is fine stays as it is")
    func fine() {
        #expect(Recut.suggest(for: friend(x: 1.0 / 3, top: 0.25, height: 0.65), tilt: 0.3, ratio: 0.75) == nil)
        #expect(Recut.suggest(for: friend(x: 0.5, top: 0.2, height: 0.7), tilt: nil, ratio: 0.75) == nil)
        // Up to here the light said "Now".
        #expect(Recut.suggest(for: nil, tilt: 2.4, ratio: 0.75) == nil)
        // Small in the middle, as on a path to a temple.
        #expect(Recut.suggest(for: friend(x: 0.5, top: 0.5, height: 0.2), tilt: 0, ratio: 0.75) == nil)
        // Tilted on purpose.
        #expect(Recut.suggest(for: nil, tilt: 25, ratio: 0.75) == nil)
        // At the edge there is nothing left to cut on that side.
        #expect(Recut.suggest(for: friend(x: 0.12, top: 0.3, height: 0.3), tilt: 0, ratio: 0.75) == nil)
    }

    @Test("too much sky above somebody goes, and nobody loses their feet or their room")
    func sky() throws {
        for (x, top, height) in [(0.42, 0.54, 0.43), (0.6, 0.55, 0.43), (0.5, 0.53, 0.44)] {
            let subject = friend(x: x, top: top, height: height)
            let recut = try #require(Recut.suggest(for: subject, tilt: nil, ratio: 0.75), "x \(x)")
            #expect(recut.turn == 0)
            #expect(recut.frame.width >= 0.66 && recut.frame.width == recut.frame.height)
            #expect(
                recut.frame.x >= 0 && recut.frame.y >= 0 && recut.frame.maxX <= 1.0001 && recut.frame.maxY <= 1.0001
            )
            let box = recut.place(of: subject.box, ratio: 0.75)
            #expect(
                box.y >= 0.05 && box.maxY <= max(0.96, subject.box.maxY) && box.x >= 0.04 && box.maxX <= 0.96,
                "\(box)"
            )
            #expect(box.y < subject.box.y)
        }
    }

    @Test("a crooked photo gets straight, and what was in it stays where it belongs", arguments: [-6.0, -2.6, 3.5, 8])
    func straight(tilt: Double) throws {
        let recut = try #require(Recut.suggest(for: nil, tilt: tilt, ratio: 0.75))
        #expect(recut == Recut(turn: tilt))
        // The middle stays, and a point to the right goes down when the picture turns clockwise.
        let middle = recut.place(of: FrameRect(x: 0.45, y: 0.45, width: 0.1, height: 0.1), ratio: 0.75)
        #expect(abs(middle.centre.x - 0.5) < 1e-9 && abs(middle.centre.y - 0.5) < 1e-9)
        let right = recut.place(of: FrameRect(x: 0.75, y: 0.45, width: 0.1, height: 0.1), ratio: 0.75)
        #expect((right.centre.y > 0.5) == (tilt > 0))
        // Every corner of what is left was in the photo: turning back and shrinking stays inside.
        let growth = Recut.growth(turn: tilt, ratio: 0.75)
        let angle = -tilt * .pi / 180
        for (x, y) in [(0.0, 0.0), (1, 0), (0, 1), (1, 1)] {
            let (across, down) = ((x - 0.5) * 0.75 / growth, (y - 0.5) / growth)
            #expect(abs(across * cos(angle) - down * sin(angle)) <= 0.375 + 1e-9)
            #expect(abs(across * sin(angle) + down * cos(angle)) <= 0.5 + 1e-9)
        }
    }

    @Test("nobody loses a head, feet or a friend, in a thousand photos")
    func nobodyIsCut() {
        var random = SeededRandom(seed: 11)
        var found = 0
        for _ in 0..<4_000 {
            let isWhole = Bool.random(using: &random)
            let top = Double.random(in: 0.02...0.45, using: &random)
            let subject = friend(
                x: Double.random(in: 0.15...0.85, using: &random),
                top: top,
                height: isWhole ? Double.random(in: 0.15...0.97 - top, using: &random) : 1 - top
            )
            let other = FrameRect(
                x: Double.random(in: 0...0.9, using: &random),
                y: Double.random(in: 0.2...0.7, using: &random),
                width: 0.1,
                height: 0.25
            )
            let tilt = Double.random(in: -10...10, using: &random)
            guard let recut = Recut.suggest(for: subject, beside: [other], tilt: tilt, ratio: 0.75) else { continue }
            found += 1
            let box = recut.place(of: subject.box, ratio: 0.75)
            #expect(box.y >= min(0.019, subject.box.y), "head")
            if isWhole { #expect(box.maxY <= max(0.981, subject.box.maxY), "feet") }
            // Turned alone, the other one may leave with the corner. A cut never goes through them.
            let turned = Recut(turn: recut.turn).place(of: other, ratio: 0.75)
            if turned.x >= 0, turned.y >= 0, turned.maxX <= 1, turned.maxY <= 1 {
                let kept = recut.place(of: other, ratio: 0.75)
                #expect(kept.x >= -1e-9 && kept.y >= -1e-9 && kept.maxX <= 1 + 1e-9 && kept.maxY <= 1 + 1e-9)
            }
        }
        #expect(found > 500, "\(found)")
    }

    @Test("nobody loses a head for a straight horizon")
    func headFirst() {
        let tall = friend(x: 0.4, top: 0.03, height: 0.94)
        #expect(Recut.suggest(for: tall, tilt: 7, ratio: 0.75) == nil)
        #expect(Recut.suggest(for: friend(x: 1.0 / 3, top: 0.25, height: 0.6), tilt: 4, ratio: 0.75)?.turn == 4)
    }

    @Test("travels with the photo, and an older note without it is still read")
    func codable() throws {
        var finish = PhotoFinish(look: FilmLook.all[1])
        #expect(try JSONDecoder().decode(PhotoFinish.self, from: JSONEncoder().encode(finish)) == finish)
        finish.recut = Recut(turn: 2, frame: FrameRect(x: 0.1, y: 0.2, width: 0.7, height: 0.7))
        #expect(!finish.changesNothing)
        #expect(try JSONDecoder().decode(PhotoFinish.self, from: JSONEncoder().encode(finish)) == finish)
    }
}
