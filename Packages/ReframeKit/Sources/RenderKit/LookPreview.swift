import CaptureKit
import CoreImage
import Metal
import QuartzCore
import ReframeCore
import SwiftUI
import UIKit

/// The live camera picture with a film look on it.
public struct LookPreview: UIViewRepresentable {
    private let look: FilmLook
    private let isPaused: Bool
    private let frames: @Sendable () -> AsyncStream<VideoFrame>

    /// - Parameters:
    ///   - isPaused: The last picture stays, and nothing is drawn.
    ///   - frames: Starts a stream of camera frames. It ends when the view goes away.
    public init(look: FilmLook, isPaused: Bool = false, frames: @escaping @Sendable () -> AsyncStream<VideoFrame>) {
        self.look = look
        self.isPaused = isPaused
        self.frames = frames
    }

    public func makeUIView(context: Context) -> LookView { LookView(frames: frames) }

    public func updateUIView(_ view: LookView, context: Context) { view.show(look, isPaused: isPaused) }

    public static func dismantleUIView(_ view: LookView, coordinator: ()) { view.stop() }
}

/// Draws each camera frame straight into a Metal layer.
public final class LookView: UIView {
    override public class var layerClass: AnyClass { CAMetalLayer.self }

    private let painter: FramePainter?
    private var work: Task<Void, Never>?

    init(frames: @escaping @Sendable () -> AsyncStream<VideoFrame>) {
        painter = FramePainter()
        super.init(frame: .zero)
        isAccessibilityElement = false
        isUserInteractionEnabled = false
        guard let painter, let layer = layer as? CAMetalLayer else { return }
        painter.prepare(layer)
        let canvas = Canvas(layer: layer)
        work = Task.detached(priority: .userInitiated) {
            for await frame in frames() { painter.paint(frame, on: canvas) }
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    func show(_ look: FilmLook, isPaused: Bool) {
        painter?.use(look)
        painter?.pause(isPaused)
    }

    func stop() { work?.cancel() }

    override public func layoutSubviews() {
        super.layoutSubviews()
        guard let layer = layer as? CAMetalLayer else { return }
        let scale = window?.screen.scale ?? 3
        let size = CGSize(width: bounds.width * scale, height: bounds.height * scale)
        if layer.drawableSize != size, size.width > 0, size.height > 0 { layer.drawableSize = size }
    }
}

/// `@unchecked` is safe because Apple allows asking a Metal layer for drawables from any thread.
struct Canvas: @unchecked Sendable {
    let layer: CAMetalLayer
}
