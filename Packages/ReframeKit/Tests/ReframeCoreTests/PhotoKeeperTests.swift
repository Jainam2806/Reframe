import Foundation
import Synchronization
import Testing

@testable import ReframeCore

private struct LibraryState {
    var isAllowed: Bool? = true
    var answer = true
    var fails = false
    var asked = 0
    /// How often it was given a file, even one that is gone.
    var files = 0
    /// The first byte of each photo, and whether it came with its look.
    var added: [String] = []
}

private struct Refused: Error {}

/// Remembers what it got, and can say no.
private final class Library: LibraryWriter {
    let state = Mutex(LibraryState())
    private let pause: Duration

    init(pause: Duration = .zero) { self.pause = pause }

    var isAllowed: Bool? { state.withLock(\.isAllowed) }
    var added: [String] { state.withLock(\.added) }

    func ask() async -> Bool {
        state.withLock { state in
            state.asked += 1
            state.isAllowed = state.answer
            return state.answer
        }
    }

    func add(_ item: PhotoOutbox.Item) async throws {
        state.withLock { $0.files += 1 }
        let data = try Data(contentsOf: item.url)
        try await take(data, mark: item.finished == nil ? "" : " with look")
        // Photos takes the file away.
        try? FileManager.default.removeItem(at: item.url)
    }

    func add(_ photo: PhotoFile, isForTheAlbum: Bool) async throws { try await take(photo.data, mark: " at once") }

    func allowAlbum() async -> Bool { false }

    private func take(_ data: Data, mark: String) async throws {
        try await Task.sleep(for: pause)
        try state.withLock { state in
            guard !state.fails else { throw Refused() }
            state.added.append("\(data[0])\(mark)")
        }
    }
}

private final class Finisher: PhotoFinishing {
    let tries = Mutex(0)
    let works: Bool

    init(works: Bool = true) { self.works = works }

    func version(of original: Data, as finish: PhotoFinish, longestSide: Double?) async -> Data? {
        tries.withLock { $0 += 1 }
        return works ? original : nil
    }
}

@Suite("No photo is lost")
struct PhotoKeeperTests {
    private let folder = FileManager.default.temporaryDirectory.appending(
        path: "keeper-\(UUID().uuidString)",
        directoryHint: .isDirectory
    )
    private let look = PhotoFinish(border: .white)

    private func keeper(_ library: Library, _ finisher: Finisher = Finisher()) -> PhotoKeeper {
        PhotoKeeper(library: library, finisher: finisher, folder: folder, flight: .zero)
    }

    private func photo(_ number: UInt8) -> PhotoFile { PhotoFile(data: Data([number, 1, 2])) }

    private var waiting: Int { PhotoOutbox(folder: folder).waiting().count }

    @Test("a no from the person keeps the photo, and a later yes brings it to Photos with its look")
    func refused() async throws {
        let library = Library()
        library.state.withLock { ($0.isAllowed, $0.answer) = (nil, false) }
        await #expect(throws: PhotoSaveError.notAllowed) { try await keeper(library).save(photo(1), as: look) }
        #expect(waiting == 1 && library.added.isEmpty)
        // The next launch does not ask by itself.
        let waited = await keeper(library).saveWaiting(asking: false)
        #expect(waited.saved == 0 && waited.left == 1 && waited.isNotAllowed, "or nobody would know about it")
        #expect(library.state.withLock(\.asked) == 1)

        library.state.withLock { $0.isAllowed = true }
        #expect(await keeper(library).saveWaiting(asking: false).saved == 1)
        #expect(library.added == ["1 with look"] && waiting == 0)
    }

    @Test("a photo left by a closed app waits for the question, which comes with a tap and only when it is needed")
    func unanswered() async throws {
        let library = Library()
        library.state.withLock { ($0.isAllowed, $0.answer) = (nil, true) }
        #expect(await keeper(library).saveWaiting(asking: true).left == 0)
        #expect(library.state.withLock(\.asked) == 0, "nothing waits")
        _ = try PhotoOutbox(folder: folder).add(photo(1))
        #expect(await keeper(library).saveWaiting(asking: false).left == 1)
        #expect(library.state.withLock(\.asked) == 0)
        let waited = await keeper(library).saveWaiting(asking: true)
        #expect(waited.saved == 1 && waited.left == 0 && library.added == ["1"])
    }

    @Test("when Photos fails, the photo waits for the next time")
    func failing() async throws {
        let library = Library()
        library.state.withLock { $0.fails = true }
        await #expect(throws: PhotoSaveError.failed) { try await keeper(library).save(photo(1), as: nil) }
        let waited = await keeper(library).saveWaiting(asking: false)
        #expect(waited.saved == 0 && waited.left == 1 && !waited.isNotAllowed)
        #expect(waiting == 1)
        library.state.withLock { $0.fails = false }
        #expect(await keeper(library).saveWaiting(asking: false).saved == 1)
        #expect(library.added == ["1"] && waiting == 0)
    }

    @Test("without room on the phone it goes to Photos at once, and says when that is impossible too")
    func fullPhone() async throws {
        // A file where the folder should be.
        try Data().write(to: folder)
        let library = Library()
        try await keeper(library).save(photo(1), as: nil)
        await #expect(throws: PhotoSaveError.withoutLook) { try await keeper(library).save(photo(2), as: look) }
        #expect(library.added == ["1 at once", "2 at once"])
        library.state.withLock { $0.fails = true }
        await #expect(throws: PhotoSaveError.lost) { try await keeper(library).save(photo(3), as: nil) }

        library.state.withLock { $0.fails = false }
        let result = await keeper(library).save(oneOf: photos([4, 5, 6]), as: nil) { 1 }
        #expect(result.isWhole && result.error == nil)
        #expect(library.added.suffix(3) == ["4 at once", "5 at once", "6 at once"], "nobody can choose, so all go")
    }

    @Test("when the phone fills up after the first of three, all three are saved")
    func almostFullPhone() async throws {
        // A place that cannot be written down stands for the full phone.
        var tooMuch = photo(2)
        tooMuch.place = PhotoPlace(latitude: .nan, longitude: 0, accuracy: 1)
        let library = Library()
        let shots = [photo(1), tooMuch, photo(3)]
        let stream = AsyncStream { stream in
            for shot in shots { stream.yield(shot) }
            stream.finish()
        }
        let result = await keeper(library).save(oneOf: stream, as: nil) { 2 }
        #expect(result.isWhole)
        #expect(library.added.map { $0.prefix(1) }.sorted() == ["1", "2", "3"] && waiting == 0)
    }

    @Test("a look that cannot be made costs a second try and not the photo")
    func withoutLook() async throws {
        let library = Library()
        let finisher = Finisher(works: false)
        await #expect(throws: PhotoSaveError.withoutLook) {
            try await keeper(library, finisher).save(photo(1), as: look)
        }
        #expect(library.added == ["1"] && waiting == 0)
        #expect(finisher.tries.withLock { $0 } == 2)
    }

    @Test("nothing is saved twice, however many at once tidy up what is left")
    func once() async throws {
        let outbox = PhotoOutbox(folder: folder)
        for number in 1...6 { _ = try outbox.add(photo(UInt8(number))) }
        let library = Library(pause: .milliseconds(5))
        let keeper = keeper(library)
        async let new: Void = keeper.save(photo(9), as: look)
        async let first = keeper.saveWaiting(asking: false)
        async let second = keeper.saveWaiting(asking: false)
        async let third = keeper.saveWaiting(asking: false)
        let saved = await [first, second, third].map(\.saved).reduce(0, +)
        try await new
        #expect(saved == 6 && waiting == 0)
        #expect(library.added.sorted() == ["1", "2", "3", "4", "5", "6", "9 with look"])
        #expect(library.state.withLock(\.files) == 7, "and nobody hands over a file that is gone")
    }

    private func photos(_ numbers: [UInt8]) -> AsyncStream<PhotoFile> {
        AsyncStream { stream in
            for number in numbers { stream.yield(photo(number)) }
            stream.finish()
        }
    }

    @Test("of three quick photos the best is saved, and before the choice all three are safe")
    func series() async throws {
        let library = Library()
        let keeper = keeper(library)
        let folder = folder
        let result = await keeper.save(oneOf: photos([1, 2, 3]), as: look) {
            #expect(PhotoOutbox(folder: folder).waiting().count == 3)
            // The camera starts again meanwhile, and that must not save all of them.
            _ = await keeper.saveWaiting(asking: false)
            return 1
        }
        #expect(!result.isWhole && result.error == nil)
        #expect(library.added == ["2 with look"] && waiting == 0)
    }
}
