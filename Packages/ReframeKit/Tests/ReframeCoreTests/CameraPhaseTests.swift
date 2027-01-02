import Testing

@testable import ReframeCore

@Suite("Camera phase")
struct CameraPhaseTests {
    @Test(
        "each permission has its own first screen",
        arguments: [
            (CameraPermission.notAsked, CameraPhase.explainingPermission),
            (.granted, .starting),
            (.denied, .blocked(.denied)),
            (.restricted, .blocked(.restricted)),
        ]
    )
    func startsFromPermission(permission: CameraPermission, expected: CameraPhase) {
        #expect(CameraPhase(permission: permission) == expected)
    }

    @Test("a running camera pauses, resumes and fails")
    func followsEvents() {
        let paused = CameraPhase.live.applying(.interrupted(.usedByAnotherApp))
        #expect(paused == .interrupted(.usedByAnotherApp))
        #expect(paused.applying(.resumed) == .live)
        #expect(CameraPhase.starting.applying(.failed(.stoppedUnexpectedly)) == .failed(.stoppedUnexpectedly))
    }

    @Test(
        "late events do not bring back a camera that is not running",
        arguments: [CameraPhase.checking, .explainingPermission, .blocked(.denied), .failed(.noCamera)]
    )
    func ignoresLateEvents(phase: CameraPhase) {
        #expect(phase.applying(.resumed) == phase)
        #expect(phase.applying(.interrupted(.tooHot)) == phase)
    }
}

@Suite("Lens zoom")
struct LensZoomTests {
    @Test("1x is the first switch point when the widest lens is ultra-wide")
    func ultraWide() {
        #expect(LensZoom.mainLensFactor(startsAtUltraWide: true, switchOverFactors: [2, 8]) == 2)
    }

    @Test("1x is the start of the range otherwise")
    func mainLensFirst() {
        #expect(LensZoom.mainLensFactor(startsAtUltraWide: false, switchOverFactors: [3]) == 1)
        #expect(LensZoom.mainLensFactor(startsAtUltraWide: true, switchOverFactors: []) == 1)
    }

    @Test("a three-lens iPhone gets a stop for each lens and the sharp crop")
    func proStops() {
        let stops = LensZoom.stops(
            startsAtUltraWide: true,
            switchOverFactors: [2, 8],
            sharpCropFactors: [4],
            maximum: 80
        )
        #expect(stops.map(\.label) == [".5", "1", "2", "4"])
        #expect(stops.map(\.deviceFactor) == [1, 2, 4, 8])
    }

    /// What the system reports for the phones of friends: where the lenses change, and where the sensor crops sharply.
    struct Phone: Sendable {
        let name: String
        var hasUltraWide = true
        var changes: [Double] = [2]
        var crops: [Double] = []
        let labels: [String]
    }

    @Test(
        "other iPhones get the buttons of their own lenses",
        arguments: [
            Phone(name: "one lens", hasUltraWide: false, changes: [], labels: ["1"]),
            Phone(
                name: "one lens with a sharp crop",
                hasUltraWide: false,
                changes: [],
                crops: [2],
                labels: ["1", "2"]
            ),
            Phone(name: "two lenses", labels: [".5", "1"]),
            Phone(name: "two lenses with a sharp crop", crops: [4], labels: [".5", "1", "2"]),
            Phone(name: "three lenses", changes: [2, 6], labels: [".5", "1", "3"]),
            Phone(
                name: "three lenses, the longest at 5",
                changes: [2, 10],
                crops: [4],
                labels: [".5", "1", "2", "5"]
            ),
        ]
    )
    func friendsPhones(phone: Phone) {
        let stops = LensZoom.stops(
            startsAtUltraWide: phone.hasUltraWide,
            switchOverFactors: phone.changes,
            sharpCropFactors: phone.crops,
            maximum: 30
        )
        #expect(stops.map(\.label) == phone.labels)
    }

    @Test("a single lens has one stop, and unreachable or doubled ones are left out")
    func fewStops() {
        #expect(LensZoom.stops(startsAtUltraWide: false, switchOverFactors: [], maximum: 5).map(\.label) == ["1"])
        let odd = LensZoom.stops(startsAtUltraWide: true, switchOverFactors: [2, 2.1, 30], maximum: 16)
        #expect(odd.map(\.label) == [".5", "1"])
    }
}
