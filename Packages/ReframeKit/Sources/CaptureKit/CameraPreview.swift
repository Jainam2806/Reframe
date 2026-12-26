@preconcurrency import AVFoundation
import ReframeCore
import SwiftUI

/// A handle to the camera's picture that can cross from the camera's queue to the screen.
///
/// `@unchecked` is safe because the session only leaves this module through `CameraPreview`,
/// and Apple documents attaching a preview layer from the main thread while the session runs elsewhere.
public struct PreviewSource: @unchecked Sendable {
    let session = AVCaptureSession()
    let telemetry: Telemetry
}

/// The live camera picture.
public struct CameraPreview: UIViewRepresentable {
    private let source: PreviewSource

    public init(source: PreviewSource) {
        self.source = source
    }

    public func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer?.session = source.session
        view.previewLayer?.videoGravity = .resizeAspectFill
        view.watchForFirstPicture(telemetry: source.telemetry)
        return view
    }

    public func updateUIView(_ view: PreviewView, context: Context) {}

    public final class PreviewView: UIView {
        override public class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }

        var previewLayer: AVCaptureVideoPreviewLayer? { layer as? AVCaptureVideoPreviewLayer }

        private var firstPicture: NSKeyValueObservation?

        func watchForFirstPicture(telemetry: Telemetry) {
            firstPicture = previewLayer?.observe(\.isPreviewing, options: .new) { @Sendable _, change in
                if change.newValue == true { telemetry.pictureAppeared() }
            }
        }
    }
}
