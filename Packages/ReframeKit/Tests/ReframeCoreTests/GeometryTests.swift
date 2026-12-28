import Testing

@testable import ReframeCore

@Suite("Geometry")
struct GeometryTests {
    @Test("overlap runs from nothing to identical")
    func overlap() {
        let box = FrameRect(x: 0, y: 0, width: 0.4, height: 0.4)
        #expect(box.overlap(with: box) == 1)
        #expect(box.overlap(with: FrameRect(x: 0.5, y: 0.5, width: 0.4, height: 0.4)) == 0)
        #expect(abs(box.overlap(with: FrameRect(x: 0.2, y: 0, width: 0.4, height: 0.4)) - 1.0 / 3) < 1e-9)
    }

    @Test("turning a point to the screen and back changes nothing", arguments: DeviceHold.allCases)
    func holdRoundTrip(hold: DeviceHold) {
        let point = FramePoint(x: 0.2, y: 0.7)
        let back = hold.fromScreen(hold.toScreen(point))
        #expect(abs(back.x - point.x) < 1e-9 && abs(back.y - point.y) < 1e-9)
    }

    @Test("with the top of the phone to the left, the person's top left is the screen's top right")
    func landscapeCorner() {
        #expect(DeviceHold.landscapeLeft.toScreen(FramePoint(x: 0, y: 0)) == FramePoint(x: 1, y: 0))
        #expect(DeviceHold.landscapeRight.toScreen(FramePoint(x: 0, y: 0)) == FramePoint(x: 0, y: 1))
    }

    @Test(
        "a finger that moves goes the same way for the person, however the phone is held",
        arguments: DeviceHold.allCases
    )
    func movement(hold: DeviceHold) {
        let start = hold.fromScreen(FramePoint(x: 0.5, y: 0.5))
        let end = hold.fromScreen(FramePoint(x: 0.6, y: 0.8))
        let moved = hold.movement(across: 0.1, down: 0.3)
        #expect(abs(moved.across - (end.x - start.x)) < 1e-9)
        #expect(abs(moved.down - (end.y - start.y)) < 1e-9)
    }

    @Test("a swipe to the left goes on to the next photo, however the phone is held")
    func pages() {
        #expect(DeviceHold.portrait.pages(across: -80, down: 10) == 1)
        #expect(DeviceHold.landscapeLeft.pages(across: 5, down: -80) == 1)
        #expect(DeviceHold.landscapeRight.pages(across: 5, down: 80) == 1)
        #expect(DeviceHold.landscapeRight.pages(across: 5, down: -80) == -1)
        #expect(DeviceHold.landscapeLeft.pages(across: 80, down: 10) == 0, "that is up or down for them")
        #expect(DeviceHold.landscapeLeft.pages(across: 0, down: 30) == 0)
    }
}
