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
    }

    private let folder: URL

    public init(folder: URL) {
        self.folder = folder
    }

    public func add(_ photo: PhotoFile, at date: Date = .now) throws -> Item {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // The time comes first, so sorting by name keeps the order of the shots.
        let time = String(format: "%015.3f", date.timeIntervalSince1970)
        let name = "\(time)-\(UUID().uuidString)-\(photo.kind.rawValue).\(photo.fileExtension)"
        let url = folder.appending(path: name)
        try photo.data.write(to: url, options: .atomic)
        return Item(url: url, kind: photo.kind)
    }

    /// What is still waiting, oldest first.
    public func waiting() -> [Item] {
        let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        return (files ?? [])
            .compactMap { url in
                let kind = url.deletingPathExtension().lastPathComponent.split(separator: "-").last
                return kind.flatMap { PhotoFile.Kind(rawValue: String($0)) }.map { Item(url: url, kind: $0) }
            }
            .sorted { $0.url.lastPathComponent < $1.url.lastPathComponent }
    }

    public func remove(_ item: Item) {
        try? FileManager.default.removeItem(at: item.url)
    }
}

public enum PhotoSaveError: Error, Equatable, Sendable {
    /// The person has not allowed adding to Photos. The shot is kept and saved once they do.
    case notAllowed
    case failed
}

public protocol PhotoSaver: Sendable {
    func save(_ photo: PhotoFile) async throws(PhotoSaveError)
    /// Tries again with shots that could not be saved before. Returns how many made it.
    @discardableResult
    func saveWaiting() async -> Int
}
