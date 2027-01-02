import Foundation

/// A photo as the bytes of a file.
public struct PhotoFile: Equatable, Sendable {
    public enum Kind: String, Sendable {
        case photo
        /// A quick version that the Photos app finishes later at full quality.
        case proxy
    }

    public var data: Data
    public var kind: Kind
    /// Only Photos gets to know it. It is not written into the picture, so sharing from Reframe never gives it away.
    public var place: PhotoPlace?

    public init(data: Data, kind: Kind = .photo) {
        self.data = data
        self.kind = kind
    }

    /// The name ending that tells Photos what is inside. HEIC files carry the mark "ftyp" near the start.
    public var fileExtension: String {
        data.dropFirst(4).prefix(4).elementsEqual(Array("ftyp".utf8)) ? "heic" : "jpg"
    }
}

/// Keeps every shot on disk until the photo library has it.
///
/// A crash, a full library or a missing permission then never costs a photo: it is still here on the next launch.
public struct PhotoOutbox: Sendable {
    public struct Item: Equatable, Sendable {
        public let url: URL
        public let kind: PhotoFile.Kind
        /// The same photo with its look, once that is made.
        public var finished: URL?
        /// What still has to be done to it. If the app is closed meanwhile, the next launch does it.
        public var finish: PhotoFinish?
        public var place: PhotoPlace?

        var name: String { url.lastPathComponent }
        public var lacksItsLook: Bool { finished == nil && finish?.changesNothing == false }
    }

    /// What has to survive next to the photo.
    private struct Note: Codable {
        var finish: PhotoFinish?
        var place: PhotoPlace?
    }

    private let folder: URL

    public init(folder: URL) {
        self.folder = folder
    }

    public func add(_ photo: PhotoFile, finish: PhotoFinish? = nil, at date: Date = .now) throws -> Item {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // The time comes first, so sorting by name keeps the order of the shots.
        let time = String(format: "%015.3f", date.timeIntervalSince1970)
        let name = "\(time)-\(UUID().uuidString)-\(photo.kind.rawValue).\(photo.fileExtension)"
        let url = folder.appending(path: name)
        // First the note, so there is never a photo that has lost its look.
        do {
            if finish != nil || photo.place != nil {
                let note = Note(finish: finish, place: photo.place)
                try JSONEncoder().encode(note).write(to: Self.noteURL(for: url), options: .atomic)
            }
            try photo.data.write(to: url, options: .atomic)
        } catch {
            try? FileManager.default.removeItem(at: Self.noteURL(for: url))
            throw error
        }
        return Item(url: url, kind: photo.kind, finish: finish, place: photo.place)
    }

    /// Puts the finished version next to the original. Without it, the original alone is saved.
    public func attach(_ finished: Data, to item: Item) throws -> Item {
        var item = item
        let url = Self.finishedURL(for: item.url, fileExtension: PhotoFile(data: finished).fileExtension)
        try finished.write(to: url, options: .atomic)
        item.finished = url
        return item
    }

    private static func noteURL(for original: URL) -> URL {
        original.deletingPathExtension().appendingPathExtension("json")
    }

    private static func finishedURL(for original: URL, fileExtension: String) -> URL {
        let name = original.deletingPathExtension().lastPathComponent
        return original.deletingLastPathComponent().appending(path: "\(name)\(finishedMark).\(fileExtension)")
    }

    private static let finishedMark = "-finished"

    /// What is still waiting, oldest first.
    public func waiting() -> [Item] {
        let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        return (files ?? [])
            .filter { $0.pathExtension != "json" }
            .compactMap { url in
                let kind = url.deletingPathExtension().lastPathComponent.split(separator: "-").last
                return kind.flatMap { PhotoFile.Kind(rawValue: String($0)) }.map { kind in
                    let finished = ["heic", "jpg"].map { Self.finishedURL(for: url, fileExtension: $0) }
                        .first { FileManager.default.fileExists(atPath: $0.path) }
                    let note = (try? Data(contentsOf: Self.noteURL(for: url)))
                        .flatMap { try? JSONDecoder().decode(Note.self, from: $0) }
                    return Item(url: url, kind: kind, finished: finished, finish: note?.finish, place: note?.place)
                }
            }
            .sorted { $0.url.lastPathComponent < $1.url.lastPathComponent }
    }

    /// Removes everything that belongs to no photo, such as notes and finished versions whose photo is gone. A crash
    /// at the wrong moment leaves them behind, and they take up space for nothing.
    public func tidy() {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        func name(of url: URL) -> String { url.deletingPathExtension().lastPathComponent }
        let photos = Set(waiting().map { name(of: $0.url) })
        for file in files {
            let name = name(of: file)
            let photo = name.hasSuffix(Self.finishedMark) ? String(name.dropLast(Self.finishedMark.count)) : name
            if !photos.contains(photo) { try? FileManager.default.removeItem(at: file) }
        }
    }

    func holds(_ item: Item) -> Bool { FileManager.default.fileExists(atPath: item.url.path) }

    public func remove(_ item: Item) {
        try? FileManager.default.removeItem(at: item.url)
        try? FileManager.default.removeItem(at: Self.noteURL(for: item.url))
        if let finished = item.finished { try? FileManager.default.removeItem(at: finished) }
    }
}

public enum PhotoSaveError: Error, Equatable, Sendable {
    /// The person has not allowed adding to Photos. The shot is kept and saved once they do.
    case notAllowed
    /// The photo is saved, but its look could not be made.
    case withoutLook
    /// Neither the phone nor Photos could take it, so nothing is kept.
    case lost
    case failed
}

/// How the shots fared that could not be saved before.
public struct WaitingShots: Equatable, Sendable {
    public var saved = 0
    /// These are saved too, but their look could not be made.
    public var withoutLook = 0
    /// These are still only on this phone.
    public var left = 0
    /// Photos may not be added, so they stay until somebody allows it.
    public var isNotAllowed = false

    public init() {}
}

public protocol PhotoSaver: Sendable {
    /// - Parameter finish: The look and border to add, or nil to save the photo as it is.
    ///   The original is safe on disk before that starts.
    func save(_ photo: PhotoFile, as finish: PhotoFinish?) async throws(PhotoSaveError)
    /// Keeps each of these on disk as soon as it comes, and in the end saves the best one alone. After a crash in
    /// between, or without room for all of them, every one is saved.
    /// - Parameter best: The number of the photo to save. Asked when all of them are there.
    func save(oneOf photos: AsyncStream<PhotoFile>, as finish: PhotoFinish?, best: @Sendable () async -> Int)
        async -> SavedSeries
    /// Tries again with shots that could not be saved before.
    /// - Parameter asking: Whether to ask for Photos, if nobody has answered that yet.
    @discardableResult
    func saveWaiting(asking: Bool) async -> WaitingShots
    /// Asks for the access that an album of its own needs. Returns whether the person agreed.
    func allowAlbum() async -> Bool
}

extension PhotoSaver {
    /// Without keeping them on disk meanwhile, for savers that only pretend.
    public func save(
        oneOf photos: AsyncStream<PhotoFile>,
        as finish: PhotoFinish?,
        best: @Sendable () async -> Int
    ) async -> SavedSeries {
        var all: [PhotoFile] = []
        for await photo in photos { all.append(photo) }
        let index = await best()
        var result = SavedSeries()
        guard all.indices.contains(index) else { return result }
        do { try await save(all[index], as: finish) } catch { result.note(error) }
        return result
    }
}

/// What became of a few photos of which one was to be saved.
public struct SavedSeries: Equatable, Sendable {
    /// There was no room to keep them until the choice, so all of them are saved.
    public var isWhole = false
    /// The worst of what went wrong.
    public private(set) var error: PhotoSaveError?

    public init(isWhole: Bool = false) { self.isWhole = isWhole }

    public mutating func note(_ next: PhotoSaveError) {
        let order: [PhotoSaveError] = [.withoutLook, .notAllowed, .failed, .lost]
        let worst = [error, next].compactMap(\.self).max {
            order.firstIndex(of: $0) ?? 0 < order.firstIndex(of: $1) ?? 0
        }
        error = worst
    }
}
