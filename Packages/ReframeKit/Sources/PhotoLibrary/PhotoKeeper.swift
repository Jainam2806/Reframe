import Foundation
import Photos
import ReframeCore
import Synchronization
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
            // Most likely there is no space left for a second copy, so the photo goes straight to Photos.
            try await saveAtOnce(photo, isForTheAlbum: finish?.isForTheAlbum == true)
            if finish?.changesNothing == false { throw .withoutLook }
            return
        }
        moving.insert(item.url)
        defer { moving.remove(item.url) }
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
        defer { for item in items { moving.remove(item.url) } }
        for await photo in photos {
            if !result.isWhole, let item = try? outbox.add(photo, finish: finish) {
                items.append(item)
                moving.insert(item.url)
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
                moving.remove(item.url)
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
        let album = isForTheAlbum ? await Self.album() : nil
        do {
            try await PHPhotoLibrary.shared().performChanges { @Sendable in
                let request = PHAssetCreationRequest.forAsset()
                request.addResource(with: photo.kind == .proxy ? .photoProxy : .photo, data: photo.data, options: nil)
                request.location = photo.place?.location
                request.put(into: album)
            }
        } catch {
            throw .lost
        }
    }

    public func saveWaiting() async -> WaitingShots {
        outbox.tidy()
        guard await isAllowed(asking: false) else { return WaitingShots() }
        var result = WaitingShots()
        for item in outbox.waiting() where !moving.contains(item.url) {
            moving.insert(item.url)
            defer { moving.remove(item.url) }
            let ready = await developed(item)
            guard (try? await moveToLibrary(ready)) != nil else { continue }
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

    /// - Parameter isSafe: The photo is in the outbox already, so the question can wait a moment.
    private func isAllowed(asking: Bool, isSafe: Bool = true) async -> Bool {
        switch PHPhotoLibrary.authorizationStatus(for: .addOnly) {
        case .authorized, .limited: return true
        case .notDetermined where asking:
            // The first photo is still on its way to the corner, and the question would cover that.
            if isSafe { try? await Task.sleep(for: .seconds(1)) }
            return await PHPhotoLibrary.requestAuthorization(for: .addOnly) == .authorized
        default: return false
        }
    }

    private func moveToLibrary(_ item: PhotoOutbox.Item) async throws(PhotoSaveError) {
        do {
            let album = item.finish?.isForTheAlbum == true ? await Self.album() : nil
            if let finished = item.finished {
                try await addWithLook(item, finished: finished, album: album)
            } else {
                try await PHPhotoLibrary.shared().performChanges { @Sendable in Self.add(item).put(into: album) }
            }
        } catch {
            throw .failed
        }
        outbox.remove(item)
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
