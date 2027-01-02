import Foundation
import ReframeCore
import Synchronization

#if canImport(UIKit)
    import UIKit
#endif

/// Stands in for the camera where there is none: the simulator, previews and tests.
public actor SimulatedCamera: PhotoCamera {
    public nonisolated let events: AsyncStream<CameraEvent>
    public nonisolated let send: AsyncStream<CameraEvent>.Continuation
    public nonisolated let dial: AsyncStream<DialChange>
    public nonisolated let turn: AsyncStream<DialChange>.Continuation

    private var current: CameraPermission
    private let answer: CameraPermission
    private let startError: CameraError?
    public private(set) var isRunning = false

    /// - Parameters:
    ///   - answer: What the person picks when asked for permission.
    ///   - startError: Makes every start fail.
    public init(
        permission: CameraPermission = .granted,
        answer: CameraPermission = .granted,
        startError: CameraError? = nil
    ) {
        (events, send) = AsyncStream.makeStream()
        (dial, turn) = AsyncStream.makeStream()
        current = permission
        self.answer = answer
        self.startError = startError
    }

    public func permission() -> CameraPermission { current }

    public func requestPermission() -> CameraPermission {
        if current == .notAsked { current = answer }
        return current
    }

    public func start() throws(CameraError) {
        if let startError { throw startError }
        isRunning = true
    }

    public func stop() { isRunning = false }

    public private(set) var side = CameraSide.back
    public private(set) var factor = 2.0
    public private(set) var focus: FramePoint?
    public private(set) var photosTaken = 0
    private var failsToShoot = false

    public func abilities() -> CameraAbilities {
        guard side == .back else { return CameraAbilities(side: .front, stops: Self.stops(for: []), maximumFactor: 5) }
        return CameraAbilities(
            stops: Self.stops(for: [2, 8]),
            hasFlash: true,
            mainLensFactor: 2,
            maximumFactor: 30
        )
    }

    private static func stops(for switchOver: [Double]) -> [LensStop] {
        LensZoom.stops(
            startsAtUltraWide: !switchOver.isEmpty,
            switchOverFactors: switchOver,
            sharpCropFactors: switchOver.isEmpty ? [] : [4],
            maximum: 30
        )
    }

    public func switchSide() -> CameraAbilities {
        side = side == .back ? .front : .back
        return abilities()
    }

    public func zoom(toFactor factor: Double, smoothly: Bool) { self.factor = factor }

    public func focus(at point: FramePoint?, locked: Bool) {
        focus = point
        brightness = 0
    }

    public private(set) var brightness = 0.0

    public func brighten(by stops: Double) { brightness = stops }

    /// Whether the last photo was to be saved as in a mirror.
    public private(set) var isMirrored = false

    public func takePhoto(flash: FlashSetting, whole: Bool, mirrored: Bool) throws(CaptureError) -> CapturedPhoto {
        finishesPhotos = whole
        isMirrored = mirrored
        guard isRunning else { throw .notReady }
        if failsToShoot { throw .failed }
        photosTaken += 1
        return CapturedPhoto(file: PhotoFile(data: SimulatedPhoto.data(number: photosTaken)))
    }

    public private(set) var signals = 0

    public func signal() { signals += 1 }

    public private(set) var offeredLook: Int?

    public func offerLooks(_ names: [String], selected: Int) { offeredLook = selected }

    public private(set) var isDialOn = true

    public func enableDial(_ isOn: Bool) { isDialOn = isOn }

    public func waitWithFocus() {}

    public private(set) var finishesPhotos = false
    /// How often it was told, because on a real camera each change costs time.
    public private(set) var preparations = 0

    public func prepareToFinishPhotos(_ isOn: Bool) {
        finishesPhotos = isOn
        preparations += 1
    }

    public func failShots() { failsToShoot = true }

    public func change(permission: CameraPermission) { current = permission }
}

/// A small real picture, and a different one for each shot.
enum SimulatedPhoto {
    static func data(number: Int) -> Data {
        #if canImport(UIKit)
            let size = CGSize(width: 300, height: 400)
            return UIGraphicsImageRenderer(size: size).jpegData(withCompressionQuality: 0.8) { context in
                UIColor(hue: CGFloat(number % 10) / 10, saturation: 0.5, brightness: 0.7, alpha: 1).setFill()
                context.fill(CGRect(origin: .zero, size: size))
                UIColor.white.setFill()
                context.cgContext.fillEllipse(in: CGRect(x: 90, y: 90, width: 120, height: 120))
            }
        #else
            // Tests away from Apple's systems only need to tell the shots apart.
            return Data("photo \(number)".utf8)
        #endif
    }
}

/// Holds the pretend phone still at one angle.
public struct SimulatedGravity: GravitySource {
    private let gravity: Gravity

    public init(_ gravity: Gravity = Gravity(x: 0, y: -1, z: 0)) {
        self.gravity = gravity
    }

    public func readings() -> AsyncStream<Gravity> {
        AsyncStream { continuation in
            let work = Task {
                while !Task.isCancelled {
                    continuation.yield(gravity)
                    try? await Task.sleep(for: .seconds(1.0 / 30))
                }
            }
            continuation.onTermination = { _ in work.cancel() }
        }
    }
}

/// Always sees the same thing.
public struct SimulatedSceneSource: SceneSource {
    private let faces: [FrameRect]
    private let bodies: [FrameRect]
    /// What comes after three seconds, when somebody did what the advice said.
    private var later: (faces: [FrameRect], bodies: [FrameRect])?
    private let followed = Followed()

    /// How far the person in the simulator stands from where `SimulatedScene` draws them by itself. In the middle there
    /// would be nothing to say.
    public static let aside = 0.32

    /// The person in `SimulatedScene`, a little away from the best place.
    public init() {
        self.init(
            faces: [FrameRect(x: 0.455 + Self.aside, y: 0.47, width: 0.06, height: 0.045)],
            bodies: [FrameRect(x: 0.42 + Self.aside, y: 0.46, width: 0.13, height: 0.325)]
        )
    }

    public init(faces: [FrameRect], bodies: [FrameRect]) {
        self.faces = faces
        self.bodies = bodies
    }

    /// A person who already stands in the right place.
    public static let linedUp = SimulatedSceneSource(
        faces: [FrameRect(x: 0.627, y: 0.306, width: 0.08, height: 0.08)],
        bodies: [FrameRect(x: 0.56, y: 0.27, width: 0.22, height: 0.6)]
    )

    /// First a little off, and then in the right place.
    public static let arriving: SimulatedSceneSource = {
        var scene = SimulatedSceneSource()
        scene.later = (linedUp.faces, linedUp.bodies)
        return scene
    }()

    public func picture() -> Data? { SimulatedPhoto.data(number: 0) }

    /// A person who does not fit.
    public static let close = SimulatedSceneSource(
        faces: [],
        bodies: [FrameRect(x: 0.3, y: 0.02, width: 0.35, height: 0.94)]
    )

    /// A product in the middle of its square, with the right room around it.
    public static let product = SimulatedSceneSource(
        faces: [],
        bodies: [FrameRect(x: 0.276, y: 0.272, width: 0.448, height: 0.456)]
    )

    public static let empty = SimulatedSceneSource(faces: [], bodies: [])

    public func setHold(_ hold: DeviceHold) {}

    /// A product stands where the person would be, on a table with too much on it.
    public func lookForProducts(_ shape: PhotoShape?) { followed.isProduct.withLock { $0 = shape != nil } }

    /// Things in the drawn scene never move, so the place that was tapped is the place to follow.
    public func follow(_ order: TrackingOrder) {
        followed.box.withLock { $0 = if case .start(let box) = order { box } else { nil } }
    }

    private final class Followed: Sendable {
        let box = Mutex<FrameRect?>(nil)
        let isProduct = Mutex(false)
    }

    public func readings() -> AsyncStream<SceneReading> {
        AsyncStream { continuation in
            let work = Task {
                var time = 0.0
                while !Task.isCancelled {
                    let isProduct = followed.isProduct.withLock { $0 }
                    let (faces, bodies) = later.flatMap { time > 3 ? $0 : nil } ?? (faces, bodies)
                    continuation.yield(
                        SceneReading(
                            time: time,
                            faces: faces,
                            bodies: bodies,
                            objects: isProduct ? bodies.map { Subject(object: $0) } : [],
                            tracked: followed.box.withLock { $0 },
                            clutter: isProduct ? 0.3 : nil
                        )
                    )
                    time += 0.1
                    try? await Task.sleep(for: .seconds(0.1))
                }
            }
            continuation.onTermination = { _ in work.cancel() }
        }
    }
}

/// Remembers what it was asked to save.
public actor SimulatedPhotoSaver: PhotoSaver {
    public private(set) var saved: [PhotoFile] = []
    public private(set) var finishes: [PhotoFinish] = []
    private let error: PhotoSaveError?
    private let waiting: WaitingShots

    /// - Parameter waiting: What is left from the last time the app was open.
    public init(error: PhotoSaveError? = nil, waiting: WaitingShots = WaitingShots()) {
        self.error = error
        self.waiting = waiting
    }

    public func save(_ photo: PhotoFile, as finish: PhotoFinish?) async throws(PhotoSaveError) {
        if let error { throw error }
        saved.append(photo)
        if let finish { finishes.append(finish) }
    }

    public func saveWaiting(asking: Bool) -> WaitingShots { waiting }

    public func allowAlbum() -> Bool { error == nil }
}

/// Always at the same place, or not allowed to know.
public struct SimulatedPlaceSource: PlaceSource {
    private let news: [PlaceNews]

    public init(_ news: [PlaceNews]) { self.news = news }

    public func places() -> AsyncStream<PlaceNews> {
        AsyncStream { continuation in
            // It goes on until nobody listens any more, like the real one.
            for item in news { continuation.yield(item) }
        }
    }
}

/// Always has the same tip.
public struct SimulatedTipGiver: TipGiver {
    public let isAvailable: Bool
    private let tip: PhotoTip?

    public init(tip: PhotoTip? = .lightBehind, isAvailable: Bool = true) {
        self.tip = tip
        self.isAvailable = isAvailable
    }

    public func prepare() {}

    public func tip(for hold: DeviceHold) async -> PhotoTip? { tip }
}

/// Sees one person, with open eyes in the live picture.
public struct SimulatedEyeReader: EyeReader {
    private let blinks: Bool
    private let isStuck: Bool

    /// - Parameters:
    ///   - blinks: Whether their eyes are closed in every photo.
    ///   - isStuck: No live picture comes, as after leaving the app.
    public init(blinks: Bool = false, isStuck: Bool = false) {
        self.blinks = blinks
        self.isStuck = isStuck
    }

    private func reading(_ openness: Double) -> EyeReading {
        EyeReading(face: FrameRect(x: 0.4, y: 0.3, width: 0.1, height: 0.1), openness: openness)
    }

    public func eyesInView() async -> [[EyeReading]] {
        if isStuck { try? await Task.sleep(for: .seconds(60)) }
        return Array(repeating: [reading(0.3)], count: 4)
    }

    public func eyes(in photo: PhotoFile) async -> [EyeReading] { [reading(blinks ? 0.05 : 0.28)] }
}
