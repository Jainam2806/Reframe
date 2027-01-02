import Foundation

/// The person's photo library, as far as the keeper needs it. It can never look at what is already there.
public protocol LibraryWriter: Sendable {
    /// Whether photos may be added. Nil when nobody has asked yet.
    var isAllowed: Bool? { get }
    func ask() async -> Bool
    /// Adds a photo from the outbox, with its look on top when there is one. The library may take the file away.
    func add(_ item: PhotoOutbox.Item) async throws
    /// Adds a photo that is only in memory.
    func add(_ photo: PhotoFile, isForTheAlbum: Bool) async throws
    /// Asks for what an album needs, and makes it.
    func allowAlbum() async -> Bool
}

/// Brings shots to the photo library, and keeps each one on disk until it is there.
public actor PhotoKeeper: PhotoSaver {
    private let library: any LibraryWriter
    private let outbox: PhotoOutbox
    private let finisher: any PhotoFinishing
    /// Shots on their way to the library right now. Saving one twice would leave a double.
    /// By name, because the system can write the path to one folder in two ways.
    private var moving: Set<String> = []
    /// So long the first photo flies to its corner. The question about Photos would cover that.
    private let flight: Duration

    /// - Parameter folder: Where photos wait. It has to stay the same, or the ones from last time are forgotten.
    public init(
        library: any LibraryWriter,
        finisher: any PhotoFinishing,
        folder: URL,
        flight: Duration = .seconds(1)
    ) {
        self.library = library
        self.flight = flight
        self.finisher = finisher
        outbox = PhotoOutbox(folder: folder)
    }

    public func save(_ photo: PhotoFile, as finish: PhotoFinish?) async throws(PhotoSaveError) {
        let item: PhotoOutbox.Item
        do {
            item = try outbox.add(photo, finish: finish)
        } catch {
            // Most likely there is no space left for a second copy, so the photo goes straight to Photos.
            try await saveAtOnce(photo, isForTheAlbum: finish?.isForTheAlbum == true)
            if finish?.changesNothing == false { throw .withoutLook }
            return
        }
        moving.insert(item.name)
        defer { moving.remove(item.name) }
        let ready = await developed(item)
        guard await isAllowed(asking: true) else { throw .notAllowed }
        try await moveToLibrary(ready)
        if ready.lacksItsLook { throw .withoutLook }
    }

    public func save(
        oneOf photos: AsyncStream<PhotoFile>,
        as finish: PhotoFinish?,
        best: @Sendable () async -> Int
    ) async -> SavedSeries {
        var result = SavedSeries()
        var items: [PhotoOutbox.Item] = []
        defer { for item in items { moving.remove(item.name) } }
        for await photo in photos {
            if !result.isWhole, let item = try? outbox.add(photo, finish: finish) {
                items.append(item)
                moving.insert(item.name)
                continue
            }
            // No room for all of them. Then each one goes the usual way, so none is lost.
            result.isWhole = true
            do { try await save(photo, as: finish) } catch { result.note(error) }
        }
        let index = await best()
        guard !items.isEmpty else { return result }
        if !result.isWhole {
            let chosen = items[items.indices.contains(index) ? index : 0]
            for item in items where item.url != chosen.url {
                outbox.remove(item)
                moving.remove(item.name)
            }
            items = [chosen]
        }
        await move(items, noting: &result)
        return result
    }

    private func move(_ items: [PhotoOutbox.Item], noting result: inout SavedSeries) async {
        for item in items {
            do throws(PhotoSaveError) {
                let ready = await developed(item)
                guard await isAllowed(asking: true) else { throw .notAllowed }
                try await moveToLibrary(ready)
                if ready.lacksItsLook { result.note(.withoutLook) }
            } catch {
                result.note(error)
            }
        }
    }

    private func saveAtOnce(_ photo: PhotoFile, isForTheAlbum: Bool) async throws(PhotoSaveError) {
        guard await isAllowed(asking: true, isSafe: false) else { throw .lost }
        do {
            try await library.add(photo, isForTheAlbum: isForTheAlbum)
        } catch {
            throw .lost
        }
    }

    public func saveWaiting(asking: Bool) async -> WaitingShots {
        outbox.tidy()
        var result = WaitingShots()
        // Nobody is asked for anything when nothing waits.
        let isNeeded = asking && !outbox.waiting().isEmpty
        guard await isAllowed(asking: isNeeded, isSafe: false) else {
            result.left = outbox.waiting().count { !moving.contains($0.name) }
            result.isNotAllowed = true
            return result
        }
        // The list is from now, and while one is on its way another call may have saved the rest.
        for item in outbox.waiting() where !moving.contains(item.name) && outbox.holds(item) {
            moving.insert(item.name)
            defer { moving.remove(item.name) }
            let ready = await developed(item)
            guard (try? await moveToLibrary(ready)) != nil else {
                result.left += 1
                continue
            }
            result.saved += 1
            if ready.lacksItsLook { result.withoutLook += 1 }
        }
        return result
    }

    private func developed(_ item: PhotoOutbox.Item) async -> PhotoOutbox.Item {
        guard item.lacksItsLook, let finish = item.finish, let original = try? Data(contentsOf: item.url) else {
            return item
        }
        // The second try is for a moment without memory, or when the app was left halfway.
        for _ in 0..<2 {
            guard let finished = await finisher.version(of: original, as: finish, longestSide: nil) else { continue }
            return (try? outbox.attach(finished, to: item)) ?? item
        }
        return item
    }

    public func allowAlbum() async -> Bool { await library.allowAlbum() }

    /// - Parameter isSafe: A new photo is in the outbox already, so the question can wait until it has landed.
    private func isAllowed(asking: Bool, isSafe: Bool = true) async -> Bool {
        if let isAllowed = library.isAllowed { return isAllowed }
        guard asking else { return false }
        if isSafe { try? await Task.sleep(for: flight) }
        return await library.ask()
    }

    private func moveToLibrary(_ item: PhotoOutbox.Item) async throws(PhotoSaveError) {
        do {
            try await library.add(item)
        } catch {
            throw .failed
        }
        outbox.remove(item)
    }
}
