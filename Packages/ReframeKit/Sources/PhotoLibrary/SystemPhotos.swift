import Foundation
import Photos
import ReframeCore
import Synchronization
import UniformTypeIdentifiers

/// The photo library of the phone.
public struct SystemPhotos: LibraryWriter {
    public init() {}

    /// Finding or making an album is only possible with access to the whole library.
    public func allowAlbum() async -> Bool {
        guard await PHPhotoLibrary.requestAuthorization(for: .readWrite) == .authorized else { return false }
        // Made right away, so that two quick photos never make two albums.
        return await Self.album() != nil
    }

    /// Photos can only finish a quick version when Reframe may add it right away.
    public static var isAllowedNow: Bool {
        PHPhotoLibrary.authorizationStatus(for: .addOnly) == .authorized
    }

    public var isAllowed: Bool? {
        switch PHPhotoLibrary.authorizationStatus(for: .addOnly) {
        case .authorized, .limited: true
        case .notDetermined: nil
        default: false
        }
    }

    public func ask() async -> Bool { await PHPhotoLibrary.requestAuthorization(for: .addOnly) == .authorized }

    public func add(_ item: PhotoOutbox.Item) async throws {
        let album = item.finish?.isForTheAlbum == true ? await Self.album() : nil
        guard let finished = item.finished else {
            return try await PHPhotoLibrary.shared().performChanges { @Sendable in Self.add(item).put(into: album) }
        }
        try await addWithLook(item, finished: finished, album: album)
    }

    public func add(_ photo: PhotoFile, isForTheAlbum: Bool) async throws {
        let album = isForTheAlbum ? await Self.album() : nil
        try await PHPhotoLibrary.shared().performChanges { @Sendable in
            let request = PHAssetCreationRequest.forAsset()
            request.addResource(with: photo.kind == .proxy ? .photoProxy : .photo, data: photo.data, options: nil)
            request.location = photo.place?.location
            request.put(into: album)
        }
    }

    private static let albumName = "Reframe"

    /// The album for product photos, made when it is missing. Nil without the access for it: the photo itself
    /// is still saved.
    private static func album() async -> String? {
        guard PHPhotoLibrary.authorizationStatus(for: .readWrite) == .authorized else { return nil }
        let options = PHFetchOptions()
        options.predicate = NSPredicate(format: "title = %@", albumName)
        let found = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .albumRegular, options: options)
        if let album = found.firstObject { return album.localIdentifier }
        let made = Mutex<String?>(nil)
        try? await PHPhotoLibrary.shared().performChanges { @Sendable in
            let request = PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: albumName)
            made.withLock { $0 = request.placeholderForCreatedAssetCollection.localIdentifier }
        }
        return made.withLock { $0 }
    }

    /// Adds one photo that shows its look and still holds the original, so "Revert" in Photos takes the look off.
    private func addWithLook(_ item: PhotoOutbox.Item, finished: URL, album: String?) async throws {
        do {
            try await PHPhotoLibrary.shared().performChanges { @Sendable in
                let request = Self.add(item, copies: true)
                request.put(into: album)
                guard let placeholder = request.placeholderForCreatedAsset else {
                    Self.addAlone(finished, place: item.place).put(into: album)
                    return
                }
                let output = PHContentEditingOutput(placeholderForCreatedAsset: placeholder)
                output.adjustmentData = PHAdjustmentData(
                    formatIdentifier: "io.github.jainam2806.reframe",
                    formatVersion: "1",
                    data: Data("look".utf8)
                )
                let place = try? output.renderedContentURL(for: finished.pathExtension == "heic" ? .heic : .jpeg)
                guard let place, (try? FileManager.default.copyItem(at: finished, to: place)) != nil else {
                    Self.addAlone(finished, place: item.place).put(into: album)
                    return
                }
                request.contentEditingOutput = output
            }
        } catch {
            // The finished photo matters most, so if Photos refuses the pair, it gets two photos.
            try await PHPhotoLibrary.shared().performChanges { @Sendable in
                Self.add(item, copies: true)
                Self.addAlone(finished, place: item.place).put(into: album)
            }
        }
    }

    @discardableResult
    private static func addAlone(_ finished: URL, place: PhotoPlace?) -> PHAssetCreationRequest {
        let request = PHAssetCreationRequest.forAsset()
        request.addResource(with: .photo, fileURL: finished, options: nil)
        request.location = place?.location
        return request
    }

    @discardableResult
    private static func add(_ item: PhotoOutbox.Item, copies: Bool = false) -> PHAssetCreationRequest {
        let options = PHAssetResourceCreationOptions()
        // Photos takes the file over instead of copying it, so nothing is written twice.
        options.shouldMoveFile = !copies
        let time = item.url.lastPathComponent.prefix { $0.isNumber }
        options.originalFilename = "Reframe-\(time).\(item.url.pathExtension)"
        let request = PHAssetCreationRequest.forAsset()
        request.addResource(with: item.kind == .proxy ? .photoProxy : .photo, fileURL: item.url, options: options)
        request.location = item.place?.location
        return request
    }
}

extension PHAssetCreationRequest {
    /// Adds the new photo to an album, in the same change.
    fileprivate func put(into album: String?) {
        guard let album, let photo = placeholderForCreatedAsset,
            let collection = PHAssetCollection.fetchAssetCollections(
                withLocalIdentifiers: [album],
                options: nil
            ).firstObject
        else { return }
        PHAssetCollectionChangeRequest(for: collection)?.addAssets([photo] as NSArray)
    }
}
