import Foundation
import Testing

@testable import ReframeCore

@Suite("What is kept for after a walk")
struct DiaryTests {
    private func folder() -> URL {
        FileManager.default.temporaryDirectory.appending(
            path: "diary-\(UUID().uuidString)",
            directoryHint: .isDirectory
        )
    }

    /// A friend who moves, with a tap, a photo and a pause on the way.
    private func walk(_ engine: inout RecordedEngine, seed: UInt64, from first: Int = 0) -> [String] {
        var random = SeededRandom(seed: seed)
        return (first..<first + 150).map { step in
            let friend = Figure(x: step % 150 < 90 ? 0.8 : 0.36, top: 0.25, height: 0.7)
            var scene = SceneReading(
                time: Double(step) / 12,
                faces: [Play.shaken(friend.face, by: 0.004, &random)],
                bodies: [Play.shaken(friend.body, by: 0.004, &random)],
                objects: [Subject(object: FrameRect(x: 0.1, y: 0.1, width: 0.3, height: 0.2), confidence: 0.8)],
                hold: .portrait
            )
            scene.isOutdoors = true
            if step % 150 == 60 { engine.choose(at: friend.body.centre, isAnything: true) }
            if step % 150 == 70 { engine.photoTaken() }
            if step % 150 == 80 { engine.pause() }
            let isStraight = step % 40 != 0
            return engine.update(scene, isStraight: isStraight, elevation: 2.123_456)
                .summary(isStraight: isStraight)
        }
    }

    @Test("a diary plays the same words again, also when it starts in the middle", arguments: 1...12)
    func replay(seed: UInt64) throws {
        let diary = GuidanceDiary(file: LineFile(folder: folder(), name: "guidance", header: "Reframe"))
        var engine = RecordedEngine()
        // Before anybody measures, something is decided that the diary cannot know.
        _ = walk(&engine, seed: seed + 100)
        engine.diary = diary
        let said = walk(&engine, seed: seed, from: 150)
        diary.file.finish()

        let text = try String(contentsOf: #require(diary.file.current), encoding: .utf8)
        let lines = GuidanceDiary.replay(GuidanceDiary.events(in: text))
        #expect(lines.count == 150 && Set(said).count > 2)
        #expect(lines.map(\.now) == said && lines.map(\.then) == said)
        // A walk of an hour has to fit.
        #expect(text.utf8.count / 150 < 700)
    }

    @Test("nothing is written down while nobody measures")
    func off() {
        let diary = GuidanceDiary(file: LineFile(folder: folder(), name: "guidance"))
        var engine = RecordedEngine()
        _ = engine.update(SceneReading(time: 0), isStraight: true, elevation: nil)
        diary.file.finish()
        #expect(diary.file.files.isEmpty)
    }

    @Test("the logs from before are still there, also when the app broke, and the oldest go")
    func survives() throws {
        let folder = folder()
        for number in 1...12 {
            let file = LineFile(folder: folder, name: "log", header: "Reframe")
            file.add { Data("opened \(number)".utf8) }
            file.finish()
            usleep(2_000)
        }
        let files = LineFile(folder: folder, name: "log").files
        #expect(files.count == 8)
        #expect(try String(contentsOf: files[0], encoding: .utf8) == "Reframe\nopened 12\n")
        let report = Telemetry(folder: folder).report(header: "Reframe")
        #expect(report.contains("opened 12") && report.contains("opened 5") && !report.contains("opened 4\n"))
    }

    @Test("all files together stay under the limit, one that is full keeps its beginning, and all can be deleted")
    func limit() throws {
        let folder = folder()
        for _ in 0..<3 {
            let file = LineFile(folder: folder, name: "small", mostBytes: 100)
            for number in 0..<50 { file.add { Data("line \(number)".utf8) } }
            file.finish()
            usleep(2_000)
        }
        let file = LineFile(folder: folder, name: "small", mostBytes: 100)
        #expect(file.files.count <= 2)
        let text = try String(contentsOf: file.files[0], encoding: .utf8)
        #expect(text.utf8.count <= 102 && text.hasPrefix("\nline 0"))
        file.deleteAll()
        file.finish()
        #expect(file.files.isEmpty)
    }
}
