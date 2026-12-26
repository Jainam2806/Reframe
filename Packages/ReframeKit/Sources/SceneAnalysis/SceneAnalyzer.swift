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
        return await read(with: handler, side: side, time: time, pace: &pace)
    }

    public func read(_ image: CGImage, orientation: CGImagePropertyOrientation = .up, time: Double = 0) async
        -> SceneReading
    {
        var pace = ObjectPace()
        let handler = ImageRequestHandler(image, orientation: orientation)
        return await read(with: handler, side: .back, time: time, pace: &pace)
    }

    private func read(
        with handler: ImageRequestHandler,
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
        }
        if pace.shouldLook(in: scene),
            let saliency = try? await handler.perform(GenerateObjectnessBasedSaliencyImageRequest())
        {
            scene.objects = saliency.salientObjects.map { object in
                Subject(object: FrameRect(object.boundingBox), confidence: Double(object.confidence))
            }
        }
        return scene
    }
}

extension FrameRect {
    /// Vision counts from the bottom left, Reframe from the top left.
    init(_ rect: NormalizedRect) {
        let box = rect.cgRect
        self.init(x: box.minX, y: 1 - box.maxY, width: box.width, height: box.height)
    }
}

extension CGImagePropertyOrientation {
    /// How a raw frame has to be turned for the way the phone is held. The front camera shows a mirror picture.
    init(hold: DeviceHold, side: CameraSide, angle: Double) {
        let isMirrored = side == .front
        self =
            switch SensorMap.quarterTurns(angle: angle, hold: hold, isMirrored: isMirrored) {
            case 1: isMirrored ? .leftMirrored : .right
            case 2: isMirrored ? .downMirrored : .down
            case 3: isMirrored ? .rightMirrored : .left
            default: isMirrored ? .upMirrored : .up
            }
    }
}
