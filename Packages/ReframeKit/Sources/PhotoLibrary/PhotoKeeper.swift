import Foundation
import Photos
import ReframeCore

/// Adds shots to the person's photo library. It can never look at what is already there.
public actor PhotoKeeper: PhotoSaver {
    private let outbox: PhotoOutbox
    /// Shots on their way to the library right now. Saving one twice would leave a double.
    private var moving: Set<URL> = []

    public init(
        folder: URL = .applicationSupportDirectory.appending(path: "Outbox", directoryHint: .isDirectory)
    ) {
        outbox = PhotoOutbox(folder: folder)
    }

    public func save(_ photo: PhotoFile) async throws(PhotoSaveError) {
        let item: PhotoOutbox.Item
        do {
            item = try outbox.add(photo)
        } catch {
            throw .failed
        }
        moving.insert(item.url)
        defer { moving.remove(item.url) }
        guard await isAllowed(asking: true) else { throw .notAllowed }
        try await moveToLibrary(item)
    }

    public func saveWaiting() async -> Int {
        guard await isAllowed(asking: false) else { return 0 }
        var saved = 0
        for item in outbox.waiting() where !moving.contains(item.url) {
            moving.insert(item.url)
            defer { moving.remove(item.url) }
            if (try? await moveToLibrary(item)) != nil { saved += 1 }
        }
        return saved
    }

    /// Photos can only finish a quick version when Reframe may add it right away.
    public static var isAllowedNow: Bool {
        PHPhotoLibrary.authorizationStatus(for: .addOnly) == .authorized
    }

    private func isAllowed(asking: Bool) async -> Bool {
        switch PHPhotoLibrary.authorizationStatus(for: .addOnly) {
        case .authorized, .limited: return true
        case .notDetermined where asking:
            return await PHPhotoLibrary.requestAuthorization(for: .addOnly) == .authorized
        default: return false
        }
    }

    private func moveToLibrary(_ item: PhotoOutbox.Item) async throws(PhotoSaveError) {
        do {
            try await PHPhotoLibrary.shared().performChanges { @Sendable in
                let options = PHAssetResourceCreationOptions()
                // Photos takes the file over instead of copying it, so nothing is written twice.
                options.shouldMoveFile = true
                let time = item.url.lastPathComponent.prefix { $0.isNumber }
                options.originalFilename = "Reframe-\(time).\(item.url.pathExtension)"
                PHAssetCreationRequest.forAsset()
                    .addResource(with: item.kind == .proxy ? .photoProxy : .photo, fileURL: item.url, options: options)
            }
        } catch {
            throw .failed
        }
        outbox.remove(item)
    }
}
