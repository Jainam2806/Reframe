import Foundation
import Testing

@testable import ReframeCore

@Suite("Products")
struct ProductTests {
    /// How a product sits in the part of the photo that is kept.
    private func placed(_ box: FrameRect, in cut: FrameRect) -> FrameRect {
        FrameRect(
            x: (box.x - cut.x) / cut.width,
            y: (box.y - cut.y) / cut.height,
            width: box.width / cut.width,
            height: box.height / cut.height
        )
    }

    @Test(
        "every product gets the same room",
        arguments: [
            FrameRect(x: 0.3, y: 0.35, width: 0.4, height: 0.3), FrameRect(x: 0.2, y: 0.3, width: 0.5, height: 0.25),
            FrameRect(x: 0.42, y: 0.25, width: 0.2, height: 0.42),
        ]
    )
    func sameRoom(box: FrameRect) throws {
        for shape in [PhotoShape.square, .portrait] {
            let cut = try #require(ProductStyle(shape: shape).cut(ofRatio: 0.75, around: box))
            #expect(abs(cut.width * 0.75 / cut.height - (shape.ratio ?? 0)) < 1e-9)
            let product = placed(box, in: cut)
            #expect(abs(max(product.width, product.height) - 0.76) < 1e-9)
            #expect(abs(product.centre.x - 0.5) < 1e-9 && abs(product.centre.y - 0.5) < 1e-9)
        }
    }

    @Test("a product at the edge or far away gets the usual cut")
    func noExactCut() {
        let style = ProductStyle()
        #expect(style.cut(ofRatio: 0.75, around: FrameRect(x: 0, y: 0.3, width: 0.5, height: 0.4)) == nil)
        #expect(style.cut(ofRatio: 0.75, around: FrameRect(x: 0.45, y: 0.45, width: 0.1, height: 0.08)) == nil)
        let finish = PhotoFinish(
            shape: .square,
            subject: FrameRect(x: 0, y: 0.3, width: 0.5, height: 0.4),
            product: style
        )
        let layout = finish.layout(width: 3_000, height: 4_000)
        #expect(layout.canvasWidth == layout.canvasHeight)
    }

    @Test("following the advice ends with the product in its place", arguments: ProductStyle.Placement.allCases)
    func advice(placement: ProductStyle.Placement) throws {
        let style = ProductStyle(placement: placement)
        var engine = GuidanceEngine(product: style)
        var box = FrameRect(x: 0.55, y: 0.5, width: 0.22, height: 0.15)
        var time = 0.0
        var state = GuidanceState.nothing
        var steps = 0
        while !state.isAligned, steps < 400 {
            state = engine.update(SceneReading(time: time, objects: [Subject(object: box)]))
            time += 1.0 / 12
            steps += 1
            guard let move = state.advice?.move else { continue }
            switch move {
            case .turnLeft: box.x += 0.01
            case .turnRight: box.x -= 0.01
            case .tiltUp: box.y += 0.01
            case .tiltDown: box.y -= 0.01
            case .comeCloser, .zoomIn: box = box.zoomed(by: 1.02)
            case .stepBack, .zoomOut: box = box.zoomed(by: 1 / 1.02)
            case .turnSideways, .turnUpright: break
            }
        }
        #expect(state.isAligned)
        let kept = PhotoShape.square.crop(ofRatio: 0.75)
        let product = placed(box, in: kept)
        #expect(product.x >= 0.06 && product.maxX <= 0.94)
        #expect(abs(product.centre.x - style.position(for: box)) < 0.07)
        #expect(abs(product.centre.y - 0.5) < 0.07)
    }

    @Test("whenever it says now, the photo comes out the same", arguments: [PhotoShape.square, .portrait])
    func alwaysExact(shape: PhotoShape) {
        let style = ProductStyle(shape: shape)
        var count = 0
        for size in [(0.5, 0.2), (0.2, 0.5), (0.4, 0.4), (0.44, 0.33)] {
            for zoom in stride(from: 0.6, through: 1.4, by: 0.1) {
                for (x, y) in [(0.47, 0.5), (0.5, 0.5), (0.53, 0.47), (0.5, 0.53)] {
                    let box = FrameRect(centre: FramePoint(x: x, y: y), width: size.0 * zoom, height: size.1 * zoom)
                    var engine = GuidanceEngine(product: style)
                    _ = engine.update(SceneReading(time: 0, objects: [Subject(object: box)]))
                    let state = engine.update(SceneReading(time: 0.4, objects: [Subject(object: box)]))
                    guard state.isAligned else { continue }
                    count += 1
                    #expect(style.cut(ofRatio: 0.75, around: box) != nil)
                }
            }
        }
        #expect(count > 5)
    }

    @Test(
        "without macro a small product is zoomed in on, because closer would be blurred",
        arguments: [nil, true, false]
    )
    func noMacro(focusesClose: Bool?) {
        // Large enough that somebody would normally walk the last bit.
        let box = FrameRect(centre: .centre, width: 0.45, height: 0.35)
        func move(atZoom zoom: Double) -> Move? {
            var engine = GuidanceEngine(product: ProductStyle())
            var state = GuidanceState(side: .back)
            for index in 0..<5 {
                var reading = SceneReading(time: Double(index) / 10, objects: [Subject(object: box)], zoom: zoom)
                reading.focusesClose = focusesClose
                state = engine.update(reading)
            }
            return state.advice?.move
        }
        #expect(move(atZoom: 1) == (focusesClose == false ? .zoomIn : .comeCloser))
        // At the end of a good zoom there is only walking left.
        #expect(move(atZoom: 6) == .comeCloser)
        // A friend is never that close.
        var people = GuidanceEngine()
        var reading = SceneReading(time: 0, bodies: [FrameRect(centre: .centre, width: 0.2, height: 0.5)])
        reading.focusesClose = focusesClose
        #expect(people.update(reading).advice?.move != .zoomIn)
    }

    @Test("an earring and a full tray get advice too")
    func extremes() {
        for box in [FrameRect(x: 0.45, y: 0.4, width: 0.05, height: 0.04), .full] {
            var engine = GuidanceEngine(product: ProductStyle())
            #expect(engine.update(SceneReading(time: 0, objects: [Subject(object: box)])).advice != nil)
        }
    }

    @Test("a tapped product keeps its real size between two looks at it")
    func tapped() {
        var engine = GuidanceEngine(product: ProductStyle())
        let box = FrameRect(x: 0.3, y: 0.3, width: 0.5, height: 0.4)
        let loose = FrameRect(x: 0.35, y: 0.33, width: 0.3, height: 0.3)
        _ = engine.update(SceneReading(time: 0, objects: [Subject(object: box)]))
        engine.choose(at: FramePoint(x: 0.5, y: 0.5))
        for index in 1..<20 {
            let sees = index % 2 == 0 ? [Subject(object: box)] : []
            let state = engine.update(SceneReading(time: Double(index) / 10, objects: sees, tracked: loose))
            #expect(state.isChosen)
            #expect(abs((state.subject?.width ?? 0) - box.width) < 0.02)
        }
    }

    @Test("sharing in another shape keeps the room")
    func otherShape() {
        let box = FrameRect(x: 0.3, y: 0.35, width: 0.4, height: 0.3)
        let finish = PhotoFinish(shape: .portrait, subject: box, product: ProductStyle(shape: .square))
        let cut = finish.layout(width: 3_000, height: 4_000).cut
        let width = box.width * 3_000 / cut.width
        let height = box.height * 4_000 / cut.height
        #expect(abs(max(width, height) - 0.76) < 0.01)
    }

    @Test("a hand next to the product is not the subject")
    func ignoresPeople() {
        var engine = GuidanceEngine(product: ProductStyle())
        let person = FrameRect(x: 0.05, y: 0.1, width: 0.5, height: 0.9)
        let product = FrameRect(x: 0.6, y: 0.4, width: 0.3, height: 0.25)
        let state = engine.update(SceneReading(time: 0, bodies: [person], objects: [Subject(object: product)]))
        #expect(abs((state.subject?.centre.x ?? 0) - product.centre.x) < 0.001)
    }

    @Test("says that the background is busy, without flickering")
    func busy() {
        var engine = GuidanceEngine(product: ProductStyle())
        let product = Subject(object: FrameRect(x: 0.3, y: 0.3, width: 0.4, height: 0.3))
        func isBusy(_ clutter: Double?, at time: Double) -> Bool {
            engine.update(SceneReading(time: time, objects: [product], clutter: clutter)).isBackdropBusy
        }
        #expect(!isBusy(0.02, at: 0))
        #expect(isBusy(0.4, at: 0.1))
        #expect(isBusy(nil, at: 0.2), "a frame without a look at the background changes nothing")
        #expect(isBusy(0.24, at: 0.3))
        #expect(!isBusy(0.1, at: 0.4))
        #expect(!isBusy(0.24, at: 0.5))
    }

    // MARK: - Cutouts

    private func cutout(_ boxes: FrameRect..., width: Int = 60, height: Int = 80) throws -> Cutout {
        let covered = (0..<width * height).map { index in
            let place = FramePoint(
                x: (Double(index % width) + 0.5) / Double(width),
                y: (Double(index / width) + 0.5) / Double(height)
            )
            return boxes.contains { $0.contains(place) }
        }
        return try #require(Cutout(width: width, height: height, isCovered: covered))
    }

    @Test("a pair is one product and a crumb is not part of it")
    func pair() throws {
        let left = try cutout(FrameRect(x: 0.2, y: 0.4, width: 0.2, height: 0.25))
        let right = try cutout(FrameRect(x: 0.5, y: 0.4, width: 0.2, height: 0.25))
        let crumb = try cutout(FrameRect(x: 0.9, y: 0.9, width: 0.05, height: 0.05))
        let box = try #require(Cutout.product(among: [crumb, left, right])?.box)
        #expect(abs(box.x - 0.2) < 0.02 && abs(box.maxX - 0.7) < 0.02 && box.maxY < 0.7)
        #expect(Cutout.product(among: []) == nil)
        #expect(Cutout(width: 2, height: 2, isCovered: [true]) == nil)
        #expect(try cutout().box == nil)
    }

    @Test("a wall with a shadow is plain, and a full desk is not")
    func clutter() throws {
        let product = try cutout(FrameRect(x: 0.3, y: 0.35, width: 0.4, height: 0.3))
        func brightness(_ value: (Int, Int) -> Int) -> [UInt8] {
            (0..<60 * 80).map { UInt8(clamping: value($0 % 60, $0 / 60)) }
        }
        let wall = brightness { column, row in 210 - row - column / 2 }
        #expect(Backdrop.clutter(brightness: wall, around: product) < 0.01)
        let desk = brightness { column, row in (column / 5 + row / 4) % 2 == 0 ? 90 : 170 }
        #expect(Backdrop.clutter(brightness: desk, around: product) > 0.3)
        // A mess outside the part that is kept does not matter.
        let messAbove = brightness { column, row in row < 8 ? column % 2 * 200 : 200 }
        let kept = PhotoShape.square.crop(ofRatio: 0.75)
        #expect(Backdrop.clutter(brightness: messAbove, around: product, kept: kept) < 0.01)
        #expect(Backdrop.clutter(brightness: [], around: product) == 0)
    }

    @Test("the choices for the shop are remembered and travel with the photo")
    func remembered() throws {
        let defaults = try #require(UserDefaults(suiteName: "product-\(UUID().uuidString)"))
        let store = PreferencesStore(defaults: defaults)
        var preferences = store.load()
        #expect(!preferences.isShootingProducts && !preferences.usesTheAlbum)
        preferences.isShootingProducts = true
        preferences.usesTheAlbum = true
        preferences.product = ProductStyle(shape: .portrait, margin: 0.2, placement: .third)
        store.save(preferences)
        #expect(!store.load().isShootingProducts, "the next photo is probably of a friend")
        preferences.isShootingProducts = false
        #expect(store.load() == preferences)

        var finish = PhotoFinish(shape: .portrait, product: preferences.product)
        finish.isForTheAlbum = true
        let copy = try JSONDecoder().decode(PhotoFinish.self, from: try JSONEncoder().encode(finish))
        #expect(copy == finish)
        #expect(ProductStyle(margin: 3).margin == ProductStyle.margins.upperBound)
    }
}
