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
        if let finish { try JSONEncoder().encode(finish).write(to: Self.noteURL(for: url), options: .atomic) }
        try photo.data.write(to: url, options: .atomic)
        return Item(url: url, kind: photo.kind, finish: finish)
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
        return original.deletingLastPathComponent().appending(path: "\(name)-finished.\(fileExtension)")
    }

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
                    let note = try? Data(contentsOf: Self.noteURL(for: url))
                    let finish = note.flatMap { try? JSONDecoder().decode(PhotoFinish.self, from: $0) }
                    return Item(url: url, kind: kind, finished: finished, finish: finish)
                }
            }
            .sorted { $0.url.lastPathComponent < $1.url.lastPathComponent }
    }

    public func remove(_ item: Item) {
        try? FileManager.default.removeItem(at: item.url)
        try? FileManager.default.removeItem(at: Self.noteURL(for: item.url))
        if let finished = item.finished { try? FileManager.default.removeItem(at: finished) }
    }
}

public enum PhotoSaveError: Error, Equatable, Sendable {
    /// The person has not allowed adding to Photos. The shot is kept and saved once they do.
    case notAllowed
    case failed
}

public protocol PhotoSaver: Sendable {
    /// - Parameter finish: The look and border to add, or nil to save the photo as it is.
    ///   The original is safe on disk before that starts.
    func save(_ photo: PhotoFile, as finish: PhotoFinish?) async throws(PhotoSaveError)
    /// Tries again with shots that could not be saved before. Returns how many made it.
    @discardableResult
    func saveWaiting() async -> Int
    /// Asks for the access that an album of its own needs. Returns whether the person agreed.
    func allowAlbum() async -> Bool
}
