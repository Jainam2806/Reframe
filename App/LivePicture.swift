import CameraFeature
import CaptureKit
import ReframeCore
import RenderKit
import SwiftUI

/// The camera's picture. Without a look it comes straight from the camera, which costs the least.
struct LivePicture: View {
    let camera: CameraSession

    @Environment(\.filmLook) private var look
    @Environment(\.isPictureCovered) private var isCovered

    var body: some View {
        CameraPreview(source: camera.preview)
            .overlay {
                if look != .natural {
                    LookPreview(look: look, isPaused: isCovered) { [camera] in camera.frames(for: .display) }
                }
            }
    }
}

/// Puts the look on something drawn, for the simulator.
struct StillLookPreview<Content: View>: View {
    @ViewBuilder let content: Content

    @Environment(\.filmLook) private var look
    @State private var picture: UIImage?

    var body: some View {
        content
            .overlay {
                if look != .natural, let picture { Image(uiImage: picture).resizable() }
            }
            .task(id: look.id) {
                guard look != .natural else { return }
                let renderer = ImageRenderer(content: content.frame(width: 600, height: 800))
                guard let drawn = renderer.uiImage?.jpegData(compressionQuality: 0.95) else { return }
                let data = await PhotoFinisher().version(of: drawn, as: PhotoFinish(look: look), longestSide: nil)
                picture = data.flatMap { UIImage(data: $0) }
            }
    }
}
