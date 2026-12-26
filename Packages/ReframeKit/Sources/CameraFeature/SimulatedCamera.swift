import Foundation
import ReframeCore
import SwiftUI
import UIKit

/// Stands in for the camera where there is none: the simulator, previews and tests.
public actor SimulatedCamera: PhotoCamera {
    public nonisolated let events: AsyncStream<CameraEvent>
    public nonisolated let send: AsyncStream<CameraEvent>.Continuation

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

    public func focus(at point: FramePoint?, locked: Bool) { focus = point }

    public func takePhoto(flash: FlashSetting) throws(CaptureError) -> CapturedPhoto {
        guard isRunning else { throw .notReady }
        if failsToShoot { throw .failed }
        photosTaken += 1
        return CapturedPhoto(file: PhotoFile(data: Self.drawnPhoto(number: photosTaken)))
    }

    /// A small real picture, and a different one for each shot.
    private static func drawnPhoto(number: Int) -> Data {
        let size = CGSize(width: 300, height: 400)
        return UIGraphicsImageRenderer(size: size).jpegData(withCompressionQuality: 0.8) { context in
            UIColor(hue: CGFloat(number % 10) / 10, saturation: 0.5, brightness: 0.7, alpha: 1).setFill()
            context.fill(CGRect(origin: .zero, size: size))
            UIColor.white.setFill()
            context.cgContext.fillEllipse(in: CGRect(x: 90, y: 90, width: 120, height: 120))
        }
    }

    public func failShots() { failsToShoot = true }

    public func change(permission: CameraPermission) { current = permission }
}

/// A drawn landscape with a person in it, so screens look like a real shot without a photo in the repo.
public struct SimulatedScene: View {
    public init() {}

    public var body: some View {
        Canvas { context, size in
            func point(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x * size.width, y: y * size.height) }
            func ridge(_ points: [(Double, Double)]) -> Path {
                Path { path in
                    path.move(to: point(0, 1))
                    for (x, y) in points { path.addLine(to: point(x, y)) }
                    path.addLine(to: point(1, 1))
                    path.closeSubpath()
                }
            }

            let sky = Gradient(colors: [
                Color(red: 0.24, green: 0.42, blue: 0.62), Color(red: 0.96, green: 0.78, blue: 0.60),
            ])
            context.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .linearGradient(sky, startPoint: point(0, 0), endPoint: point(0, 0.62))
            )
            context.fill(
                ridge([(0, 0.52), (0.18, 0.36), (0.34, 0.50), (0.60, 0.28), (0.82, 0.47), (1, 0.40)]),
                with: .color(Color(red: 0.42, green: 0.46, blue: 0.58))
            )
            context.fill(
                ridge([(0, 0.66), (0.40, 0.60), (0.75, 0.65), (1, 0.60)]),
                with: .color(Color(red: 0.28, green: 0.34, blue: 0.30))
            )

            let coat = Color(red: 0.78, green: 0.27, blue: 0.20)
            let head = CGRect(
                x: 0.62 * size.width,
                y: 0.46 * size.height,
                width: 0.08 * size.width,
                height: 0.08 * size.width
            )
            let body = CGRect(
                x: 0.595 * size.width,
                y: 0.525 * size.height,
                width: 0.13 * size.width,
                height: 0.26 * size.height
            )
            context.fill(Path(roundedRect: body, cornerRadius: 0.05 * size.width), with: .color(coat))
            context.fill(Path(ellipseIn: head), with: .color(Color(red: 0.55, green: 0.38, blue: 0.28)))
        }
        .accessibilityHidden(true)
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

    /// The person in `SimulatedScene`, a little away from the best place.
    public init() {
        self.init(
            faces: [FrameRect(x: 0.63, y: 0.47, width: 0.06, height: 0.045)],
            bodies: [FrameRect(x: 0.595, y: 0.46, width: 0.13, height: 0.325)]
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

    public static let empty = SimulatedSceneSource(faces: [], bodies: [])

    public func setHold(_ hold: DeviceHold) {}

    public func readings() -> AsyncStream<SceneReading> {
        AsyncStream { continuation in
            let work = Task {
                var time = 0.0
                while !Task.isCancelled {
                    continuation.yield(SceneReading(time: time, faces: faces, bodies: bodies))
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
    private let error: PhotoSaveError?

    public init(error: PhotoSaveError? = nil) {
        self.error = error
    }

    public func save(_ photo: PhotoFile) throws(PhotoSaveError) {
        if let error { throw error }
        saved.append(photo)
    }

    public func saveWaiting() -> Int { 0 }
}
