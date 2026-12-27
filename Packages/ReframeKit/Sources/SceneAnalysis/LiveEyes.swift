import CaptureKit
import CoreGraphics
import Foundation
import ImageIO
import ReframeCore
import Vision

/// Looks at eyes right after a photo, and in the photo itself.
extension LiveSceneSource: EyeReader {
    private static let looks = 6
    /// Seconds between two looks. A blink takes about a third of a second, so not all of them can be in one.
    private static let pause = 0.12

    public func eyesInView() async -> [[EyeReading]] {
        var found: [[EyeReading]] = []
        var last = -Double.infinity
        for await frame in camera.frames(for: .eyes) {
            guard frame.time - last >= Self.pause else { continue }
            last = frame.time
            let orientation = frame.orientation(for: currentHold)
            let size = SmallPicture.uprightSize(of: frame.pixels, orientation: orientation)
            let faces = try? await DetectFaceLandmarksRequest().perform(on: frame.pixels, orientation: orientation)
            let eyes = readings(from: faces ?? [], in: size)
            found.append(eyes)
            // Nobody to watch, so there is no reason to go on.
            if found.count == 2, found.allSatisfy({ $0.isEmpty }) { return [] }
            if found.count >= Self.looks || Task.isCancelled { break }
        }
        return found
    }

    public func eyes(in photo: PhotoFile) async -> [EyeReading] {
        // About as large as the live picture, so both are read equally well. The photo comes out upright.
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 1920,
        ]
        guard let source = CGImageSourceCreateWithData(photo.data as CFData, nil),
            let picture = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
            let faces = try? await DetectFaceLandmarksRequest().perform(on: picture, orientation: .up)
        else { return [] }
        let eyes = readings(from: faces, in: CGSize(width: picture.width, height: picture.height))
        guard eyes.count > 1 else { return eyes }
        var request = DetectFaceCaptureQualityRequest()
        request.inputFaceObservations = faces
        let judged = (try? await request.perform(on: picture, orientation: .up)) ?? []
        return eyes.map { reading in
            var reading = reading
            let own = judged.first { FrameRect($0.boundingBox).overlap(with: reading.face) > 0.5 }
            reading.quality = own?.captureQuality.map { Double($0.score) }
            return reading
        }
    }

    /// - Parameter size: The upright picture in dots.
    private func readings(from faces: [FaceObservation], in size: CGSize) -> [EyeReading] {
        faces.compactMap { face in
            guard let landmarks = face.landmarks else { return nil }
            let eyes = [landmarks.leftEye, landmarks.rightEye].map { eye in
                eye.pointsInImageCoordinates(size, origin: .upperLeft).map { FramePoint(x: $0.x, y: $0.y) }
            }
            return EyeReading(face: FrameRect(face.boundingBox), eyes: eyes)
        }
    }
}
