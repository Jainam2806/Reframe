import CoreGraphics
import CoreVideo
import ImageIO
import ReframeCore
import Vision

/// Finds people and things in one picture with Apple's Vision models, on the phone.
public struct SceneAnalyzer: Sendable {
    public init() {}

    /// Results are in the picture as the person sees it, 0 to 1 from the top left.
    public func read(
        _ pixels: CVPixelBuffer,
        orientation: CGImagePropertyOrientation,
        side: CameraSide,
        time: Double,
        pace: inout ObjectPace
    ) async -> SceneReading {
        let handler = ImageRequestHandler(pixels, orientation: orientation)
        let size = SmallPicture.uprightSize(of: pixels, orientation: orientation)
        var scene = await read(with: handler, size: size, side: side, time: time, pace: &pace)
        // A selfie belongs in the middle anyway.
        if side == .back, pace.shouldLookAtThePlace(at: time) {
            scene.symmetry = SmallPicture.symmetry(of: pixels, orientation: orientation, people: scene.people)
            if scene.people.isEmpty {
                let far = SmallPicture.farAway(in: pixels, orientation: orientation)
                (scene.horizons, scene.skyline, scene.light) = (far?.horizons, far?.skyline, far?.light)
                if pace.shouldAskWhetherOutdoors(at: time) { scene.isOutdoors = await isOutdoors(with: handler) }
            } else {
                let above = SmallPicture.aboveHeads(in: pixels, orientation: orientation, people: scene.people)
                scene.mergers = above.mergers
                scene.viewAbove = above.view
            }
        }
        return scene
    }

    public func read(_ image: CGImage, orientation: CGImagePropertyOrientation = .up, time: Double = 0) async
        -> SceneReading
    {
        var pace = ObjectPace()
        let handler = ImageRequestHandler(image, orientation: orientation)
        let size = SmallPicture.uprightSize(of: image, orientation: orientation)
        return await read(with: handler, size: size, side: .back, time: time, pace: &pace)
    }

    private func read(
        with handler: ImageRequestHandler,
        size: CGSize,
        side: CameraSide,
        time: Double,
        pace: inout ObjectPace
    ) async -> SceneReading {
        var bodyRequest = DetectHumanRectanglesRequest()
        bodyRequest.upperBodyOnly = false

        var scene = SceneReading(time: time, side: side)
        // One failed request only means fewer clues for this frame, and the next frame is a moment away.
        if let (faces, bodies) = try? await handler.perform(DetectFaceRectanglesRequest(), bodyRequest) {
            scene.faces = faces.map { FrameRect($0.boundingBox) }
            scene.bodies = bodies.map { FrameRect($0.boundingBox) }
            // A selfie belongs in the middle, wherever they look.
            if side == .back, !faces.isEmpty, pace.shouldLookAtFaces(at: time) {
                scene.turns = await turns(of: faces, with: handler, size: size)
            }
        }
        if pace.shouldLook(in: scene) {
            scene.objects = await things(with: handler)
            pace.note(things: scene.objects)
        }
        return scene
    }

    /// Which way the largest faces are turned. In a crowd nobody looks the same way.
    /// - Parameter size: The upright picture in dots.
    private func turns(of faces: [FaceObservation], with handler: ImageRequestHandler, size: CGSize) async
        -> [FaceTurn]
    {
        let large = faces.filter { $0.boundingBox.height >= 0.04 }
            .sorted { $0.boundingBox.height > $1.boundingBox.height }
        guard !large.isEmpty else { return [] }
        var request = DetectFaceLandmarksRequest()
        request.inputFaceObservations = Array(large.prefix(4))
        guard let found = try? await handler.perform(request) else { return [] }
        return found.compactMap { face in
            guard let landmarks = face.landmarks else { return nil }
            let points = [landmarks.leftEye, landmarks.rightEye, landmarks.nose].map { region in
                region.pointsInImageCoordinates(size, origin: .upperLeft).map { FramePoint(x: $0.x, y: $0.y) }
            }
            return FaceTurn.amount(eyes: [points[0], points[1]], nose: points[2])
                .map { FaceTurn(face: FrameRect(face.boundingBox), amount: $0) }
        }
    }

    /// Apple's names for what is only found under an open sky.
    static let outdoorNames: Set<String> = ["outdoor", "sky", "blue_sky", "mountain", "hill", "ocean", "beach"]

    /// - Returns: Nil when nobody can tell, as in the simulator.
    private func isOutdoors(with handler: ImageRequestHandler) async -> Bool? {
        guard let names = try? await handler.perform(ClassifyImageRequest()) else { return nil }
        return names.contains { Self.outdoorNames.contains($0.identifier) && $0.confidence >= 0.6 }
    }

    /// Whatever stands out, and pets, which are a subject for certain.
    private func things(with handler: ImageRequestHandler) async -> [Subject] {
        let saliency = GenerateObjectnessBasedSaliencyImageRequest()
        guard let (standing, animals) = try? await handler.perform(saliency, RecognizeAnimalsRequest()) else {
            return []
        }
        return standing.salientObjects.map { object in
            Subject(object: FrameRect(object.boundingBox), confidence: Double(object.confidence))
        } + animals.map { Subject(object: FrameRect($0.boundingBox)) }
    }
}

/// Follows one thing by its looks, frame after frame.
struct LookFollower {
    /// Below this, Vision is guessing.
    private static let leastConfidence: Float = 0.3
    private var request: TrackObjectRequest?

    mutating func obey(_ order: TrackingOrder) {
        switch order {
        case .start(let box):
            let place = NormalizedRect(x: box.x, y: 1 - box.maxY, width: box.width, height: box.height)
            request = TrackObjectRequest(detectedObject: DetectedObjectObservation(boundingBox: place))
        case .stop:
            request = nil
        }
    }

    func place(in pixels: CVPixelBuffer, orientation: CGImagePropertyOrientation) async -> FrameRect? {
        guard let request else { return nil }
        let seen: DetectedObjectObservation? = try? await request.perform(on: pixels, orientation: orientation)
        guard let seen, seen.confidence >= Self.leastConfidence else { return nil }
        return FrameRect(seen.boundingBox)
    }
}

extension FrameRect {
    /// Vision counts from the bottom left, Reframe from the top left.
    init(_ rect: NormalizedRect) {
        let box = rect.cgRect
        self.init(x: box.minX, y: 1 - box.maxY, width: box.width, height: box.height)
    }
}
