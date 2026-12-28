import CaptureKit
import CoreImage
import Metal
import QuartzCore
import ReframeCore
import Synchronization

/// Puts a look on camera frames, one after another.
///
/// `@unchecked` is safe because the look is behind a lock, and Metal's queue and Core Image's context may be used
/// from any thread.
final class FramePainter: @unchecked Sendable {
    private static let colors = CGColorSpace(name: CGColorSpace.displayP3)
    private let device: any MTLDevice
    private let queue: any MTLCommandQueue
    private let context: CIContext
    private let renderer = Mutex(LookRenderer(look: .natural))
    private let wanted = Mutex(FilmLook.natural)
    private let count = Atomic<Int>(0)
    private let isPaused = Atomic<Bool>(false)

    init?() {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else { return nil }
        self.device = device
        self.queue = queue
        context = CIContext(mtlCommandQueue: queue, options: [.cacheIntermediates: false])
    }

    @MainActor
    func prepare(_ layer: CAMetalLayer) {
        layer.device = device
        layer.pixelFormat = .bgra8Unorm
        layer.colorspace = Self.colors
        // Core Image writes into the drawable with a compute step.
        layer.framebufferOnly = false
        layer.maximumDrawableCount = 3
        layer.contentsGravity = .resizeAspectFill
    }

    /// Working out the colours takes longer than a frame, so the old look stays on until the new one is ready.
    func use(_ look: FilmLook) {
        let isNew = wanted.withLock { wanted in
            defer { wanted = look }
            return wanted != look
        }
        guard isNew else { return }
        Task.detached(priority: .userInitiated) { [self] in
            let next = LookRenderer(look: look)
            // Someone who taps through the looks only gets the last one.
            guard wanted.withLock({ $0 }) == look else { return }
            renderer.withLock { $0 = next }
        }
    }

    /// The last picture stays on the screen meanwhile.
    func pause(_ isPaused: Bool) { self.isPaused.store(isPaused, ordering: .relaxed) }

    func paint(_ frame: VideoFrame, on canvas: Canvas) {
        guard !isPaused.load(ordering: .relaxed) else { return }
        autoreleasepool {
            guard let drawable = canvas.layer.nextDrawable(), let buffer = queue.makeCommandBuffer() else { return }
            let size = CGSize(width: drawable.texture.width, height: drawable.texture.height)
            let renderer = renderer.withLock { $0 }
            // The grain dances like in a film, slower than the frames so it does not flicker.
            let moment = count.wrappingAdd(1, ordering: .relaxed).newValue / 3
            let picture = CIImage(cvPixelBuffer: frame.pixels).oriented(frame.orientation(for: .portrait))
            let image = renderer.render(Self.filling(size, with: picture), seed: moment)
            let destination = CIRenderDestination(mtlTexture: drawable.texture, commandBuffer: buffer)
            destination.colorSpace = Self.colors
            let work = try? context.startTask(
                toRender: image,
                from: CGRect(origin: .zero, size: size),
                to: destination,
                at: .zero
            )
            // A frame that failed would show as noise. The one before it stays.
            guard work != nil else { return }
            buffer.present(drawable)
            buffer.commit()
        }
    }

    /// Scales a picture so that it covers the whole view, and cuts off what sticks out.
    static func filling(_ size: CGSize, with picture: CIImage) -> CIImage {
        let extent = picture.extent
        guard extent.width > 0, extent.height > 0 else { return picture }
        let scale = max(size.width / extent.width, size.height / extent.height)
        let moved =
            picture
            .transformed(by: CGAffineTransform(translationX: -extent.midX, y: -extent.midY))
            .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            .transformed(by: CGAffineTransform(translationX: size.width / 2, y: size.height / 2))
        return moved.cropped(to: CGRect(origin: .zero, size: size))
    }
}
