import Foundation
import Photos
import ReframeCore
import UniformTypeIdentifiers

/// Adds shots to the person's photo library. It can never look at what is already there.
public actor PhotoKeeper: PhotoSaver {
    private let outbox: PhotoOutbox
    private let finisher: any PhotoFinishing
    /// Shots on their way to the library right now. Saving one twice would leave a double.
    private var moving: Set<URL> = []

    public init(
        finisher: any PhotoFinishing,
        folder: URL = .applicationSupportDirectory.appending(path: "Outbox", directoryHint: .isDirectory)
    ) {
        self.finisher = finisher
        outbox = PhotoOutbox(folder: folder)
    }

    public func save(_ photo: PhotoFile, as finish: PhotoFinish?) async throws(PhotoSaveError) {
        let item: PhotoOutbox.Item
        do {
            item = try outbox.add(photo, finish: finish)
        } catch {
            throw .failed
        }
        moving.insert(item.url)
        defer { moving.remove(item.url) }
        let ready = await developed(item)
        guard await isAllowed(asking: true) else { throw .notAllowed }
        try await moveToLibrary(ready)
    }

    public func saveWaiting() async -> Int {
        guard await isAllowed(asking: false) else { return 0 }
        var saved = 0
        for item in outbox.waiting() where !moving.contains(item.url) {
            moving.insert(item.url)
            defer { moving.remove(item.url) }
            if (try? await moveToLibrary(await developed(item))) != nil { saved += 1 }
        }
        return saved
    }

    private func developed(_ item: PhotoOutbox.Item) async -> PhotoOutbox.Item {
        guard item.finished == nil, let finish = item.finish, let original = try? Data(contentsOf: item.url),
            let finished = await finisher.version(of: original, as: finish, longestSide: nil)
        else { return item }
        return (try? outbox.attach(finished, to: item)) ?? item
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
            if let finished = item.finished {
                try await addWithLook(item, finished: finished)
            } else {
                try await PHPhotoLibrary.shared().performChanges { @Sendable in Self.add(item) }
            }
        } catch {
            throw .failed
        }
        outbox.remove(item)
    }

    /// Adds one photo that shows its look and still holds the original, so "Revert" in Photos takes the look off.
    private func addWithLook(_ item: PhotoOutbox.Item, finished: URL) async throws {
        do {
            try await PHPhotoLibrary.shared().performChanges { @Sendable in
                let request = Self.add(item, copies: true)
                guard let placeholder = request.placeholderForCreatedAsset else {
                    Self.addAlone(finished)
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
                    Self.addAlone(finished)
                    return
                }
                request.contentEditingOutput = output
            }
        } catch {
            // The finished photo matters most, so if Photos refuses the pair, it gets two photos.
            try await PHPhotoLibrary.shared().performChanges { @Sendable in
                Self.add(item, copies: true)
                Self.addAlone(finished)
            }
        }
    }

    private static func addAlone(_ finished: URL) {
        PHAssetCreationRequest.forAsset().addResource(with: .photo, fileURL: finished, options: nil)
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
        return request
    }
}
