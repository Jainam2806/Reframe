import Foundation
import Testing

@testable import ReframeCore

@Suite("Photo outbox")
struct PhotoOutboxTests {
    private let folder = FileManager.default.temporaryDirectory.appending(path: "outbox-\(UUID().uuidString)")

    @Test("keeps shots in order until they are removed")
    func keepsOrder() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let outbox = PhotoOutbox(folder: folder)
        #expect(outbox.waiting().isEmpty, "a folder that does not exist yet is just empty")

        let later = try outbox.add(PhotoFile(data: Data([2]), kind: .proxy), at: Date(timeIntervalSince1970: 2_000))
        let first = try outbox.add(PhotoFile(data: Data([1])), at: Date(timeIntervalSince1970: 999))
        let waiting = PhotoOutbox(folder: folder).waiting()
        #expect(waiting.map(\.kind) == [.photo, .proxy])
        #expect(try Data(contentsOf: waiting[0].url) == Data([1]))

        outbox.remove(first)
        #expect(outbox.waiting().map(\.url.lastPathComponent) == [later.url.lastPathComponent])
    }

    @Test("names say what is inside, so Photos can tell")
    func names() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let outbox = PhotoOutbox(folder: folder)
        let heic = Data([0, 0, 0, 24] + Array("ftypheic".utf8))
        #expect(try outbox.add(PhotoFile(data: heic, kind: .proxy)).url.pathExtension == "heic")
        #expect(try outbox.add(PhotoFile(data: Data([0xFF, 0xD8, 0xFF]))).url.pathExtension == "jpg")
        #expect(Set(outbox.waiting().map(\.kind)) == [.photo, .proxy])
    }

    @Test("a photo remembers its look until it is developed")
    func remembersTheLook() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let outbox = PhotoOutbox(folder: folder)
        let finish = PhotoFinish(
            look: FilmLook.all[2],
            border: .film,
            stamp: "24 12 26",
            subject: FrameRect(x: 0.1, y: 0.2, width: 0.3, height: 0.4)
        )
        _ = try outbox.add(PhotoFile(data: Data([1])), finish: finish)
        let waiting = outbox.waiting()
        #expect(waiting.count == 1)
        #expect(waiting.first?.finish == finish)
        outbox.remove(try #require(waiting.first))
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).isEmpty)
    }

    @Test("a photo remembers its place until Photos has it")
    func remembersThePlace() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let outbox = PhotoOutbox(folder: folder)
        var photo = PhotoFile(data: Data([1]))
        photo.place = PhotoPlace(latitude: -33.9, longitude: 18.4, accuracy: 12)
        let item = try outbox.add(photo)
        #expect(outbox.waiting() == [item])
        #expect(outbox.waiting().first?.place == photo.place)
        outbox.remove(item)
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).isEmpty)
    }

    @Test("the finished version travels with its original")
    func finished() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let outbox = PhotoOutbox(folder: folder)
        let plain = try outbox.add(PhotoFile(data: Data([1])))
        let item = try outbox.attach(Data([2]), to: try outbox.add(PhotoFile(data: Data([3]))))
        let waiting = PhotoOutbox(folder: folder).waiting()
        #expect(waiting.count == 2, "a finished version is not a photo of its own")
        #expect(waiting.compactMap(\.finished).count == 1)
        #expect(try Data(contentsOf: try #require(item.finished)) == Data([2]))
        outbox.remove(item)
        #expect(outbox.waiting() == [plain])
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).count == 1)
    }

    @Test("leftovers of a crash go, and photos that wait keep everything")
    func tidy() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let outbox = PhotoOutbox(folder: folder)
        let finish = PhotoFinish(look: FilmLook.all[1])
        let kept = try outbox.attach(Data([2]), to: try outbox.add(PhotoFile(data: Data([1])), finish: finish))
        let gone = try outbox.attach(Data([4]), to: try outbox.add(PhotoFile(data: Data([3])), finish: finish))
        // Photos took the photo over, and then the app crashed.
        try FileManager.default.removeItem(at: gone.url)
        try Data([5]).write(to: folder.appending(path: ".half-written"))
        outbox.tidy()
        #expect(outbox.waiting() == [kept])
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).count == 3)
        #expect(!kept.lacksItsLook)
    }

    @Test("a photo that cannot be written leaves nothing behind")
    func noSpace() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        // A file in the place of the folder makes writing fail.
        try Data().write(to: folder)
        let outbox = PhotoOutbox(folder: folder)
        #expect(throws: (any Error).self) { try outbox.add(PhotoFile(data: Data([1])), finish: PhotoFinish()) }
        #expect(outbox.waiting().isEmpty)
    }

    @Test("ignores files that are not shots")
    func ignoresOthers() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data().write(to: folder.appending(path: "note.txt"))
        #expect(PhotoOutbox(folder: folder).waiting().isEmpty)
    }
}

@Suite("Camera controls")
struct CameraControlTests {
    @Test("flash steps through auto, on and off")
    func flash() {
        #expect(FlashSetting.auto.next == .on)
        #expect(FlashSetting.on.next == .off)
        #expect(FlashSetting.off.next == .auto)
    }

    @Test("a tap reaches the right corner of the sensor")
    func sensor() {
        func place(_ x: Double, _ y: Double, angle: Double, isMirrored: Bool = false) -> FramePoint {
            SensorMap.sensorPoint(for: FramePoint(x: x, y: y), angle: angle, isMirrored: isMirrored)
        }
        // A sensor on its side: the top right of the picture is its origin.
        #expect(place(1, 0, angle: 90) == FramePoint(x: 0, y: 0))
        #expect(place(0, 1, angle: 90) == FramePoint(x: 1, y: 1))
        #expect(place(0, 0, angle: 90, isMirrored: true) == FramePoint(x: 0, y: 0))
        // An upright front sensor, seen as in a mirror.
        #expect(place(0, 0, angle: 0, isMirrored: true) == FramePoint(x: 1, y: 0))
        #expect(place(0.5, 0.5, angle: 270) == .centre)
        #expect(place(0, 0, angle: 180) == FramePoint(x: 1, y: 1))
    }

    @Test("a frame that the system has turned is not turned twice")
    func turnedOnTheWay() {
        // An upright front sensor. Untouched, or turned a quarter back for older apps.
        #expect(SensorMap.angleLeft(of: 0, afterTurning: 0) == 0)
        #expect(SensorMap.angleLeft(of: 0, afterTurning: 270) == 90)
        #expect(SensorMap.angleLeft(of: 90, afterTurning: 0) == 90)
        #expect(SensorMap.angleLeft(of: 90, afterTurning: 90) == 0)
        for hold in DeviceHold.allCases {
            let raw = SensorMap.quarterTurns(angle: 0, hold: hold, isMirrored: true)
            let left = SensorMap.angleLeft(of: 0, afterTurning: 270)
            // Three quarters are done already, so one more makes it the same picture.
            #expect((SensorMap.quarterTurns(angle: left, hold: hold, isMirrored: true) + 3) % 4 == raw)
        }
    }

    @Test("a point keeps its place whichever way it travels", arguments: DeviceHold.allCases, [0.0, 90, 270])
    func turns(hold: DeviceHold, angle: Double) {
        // Turning the raw frame for Vision and turning the screen for a tap have to agree.
        for isMirrored in [false, true] {
            var place = FramePoint(x: 0.2, y: 0.3)
            let turns = SensorMap.quarterTurns(angle: angle, hold: hold, isMirrored: isMirrored)
            for _ in 0..<turns { place = FramePoint(x: 1 - place.y, y: place.x) }
            if isMirrored { place.x = 1 - place.x }
            let back = SensorMap.sensorPoint(for: hold.toScreen(place), angle: angle, isMirrored: isMirrored)
            #expect(abs(back.x - 0.2) < 1e-9 && abs(back.y - 0.3) < 1e-9)
        }
    }
}
