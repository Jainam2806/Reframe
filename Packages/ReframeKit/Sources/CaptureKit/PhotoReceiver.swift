@preconcurrency import AVFoundation
import ImageIO
import ReframeCore
import UIKit

/// Listens to one shot and hands over the result once: the finished photo, or nil when it failed.
///
/// `@unchecked` is safe because the camera calls it from one queue, one step after another.
final class PhotoReceiver: NSObject, AVCapturePhotoCaptureDelegate, @unchecked Sendable {
    private let telemetry: Telemetry
    private let onFinish: @Sendable (CapturedPhoto?) -> Void
    private var result: CapturedPhoto?
    private var began: ContinuousClock.Instant?

    init(telemetry: Telemetry, onFinish: @escaping @Sendable (CapturedPhoto?) -> Void) {
        self.telemetry = telemetry
        self.onFinish = onFinish
    }

    /// Ends the wait when the camera will not call again. A result that still comes is ignored.
    func giveUp() { onFinish(nil) }

    func photoOutput(
        _ output: AVCapturePhotoOutput,
        willCapturePhotoFor resolvedSettings: AVCaptureResolvedPhotoSettings
    ) {
        telemetry.photoTaken()
        began = .now
        let whole = resolvedSettings.photoDimensions
        let later = resolvedSettings.deferredPhotoProxyDimensions
        telemetry.log("photo \(whole.width) x \(whole.height), quick version \(later.width) x \(later.height)")
    }

    /// The light has been collected. Until then the phone has to be held still, which takes longer in the dark.
    func photoOutput(
        _ output: AVCapturePhotoOutput,
        didCapturePhotoFor resolvedSettings: AVCaptureResolvedPhotoSettings
    ) {
        guard let began else { return }
        telemetry.log("exposed for \(Int(began.duration(to: .now) / .milliseconds(1))) ms")
    }

    func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishProcessingPhoto photo: AVCapturePhoto,
        error: (any Error)?
    ) {
        guard error == nil else { return }
        keep(photo, as: .photo)
    }

    func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishCapturingDeferredPhotoProxy deferredPhotoProxy: AVCaptureDeferredPhotoProxy?,
        error: (any Error)?
    ) {
        guard error == nil, let deferredPhotoProxy else { return }
        keep(deferredPhotoProxy, as: .proxy)
    }

    func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings,
        error: (any Error)?
    ) {
        // This is always the last call, also after a failure.
        onFinish(result)
    }

    private func keep(_ photo: AVCapturePhoto, as kind: PhotoFile.Kind) {
        guard let data = photo.fileDataRepresentation() else { return }
        result = CapturedPhoto(file: PhotoFile(data: data, kind: kind), thumbnail: Self.thumbnail(of: photo))
    }

    private static func thumbnail(of photo: AVCapturePhoto) -> PhotoFile? {
        guard let image = photo.previewCGImageRepresentation() else { return nil }
        let raw = photo.metadata[kCGImagePropertyOrientation as String] as? UInt32
        let orientation = raw.flatMap(CGImagePropertyOrientation.init) ?? .right
        let upright = UIImage(cgImage: image, scale: 1, orientation: UIImage.Orientation(orientation))
        return upright.jpegData(compressionQuality: 0.8).map { PhotoFile(data: $0) }
    }
}

extension UIImage.Orientation {
    init(_ orientation: CGImagePropertyOrientation) {
        self =
            switch orientation {
            case .up: .up
            case .upMirrored: .upMirrored
            case .down: .down
            case .downMirrored: .downMirrored
            case .left: .left
            case .leftMirrored: .leftMirrored
            case .right: .right
            case .rightMirrored: .rightMirrored
            }
    }
}
