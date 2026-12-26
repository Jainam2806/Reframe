@preconcurrency import AVFoundation
import ReframeCore
import Synchronization

/// One small picture from the camera, for analysis.
///
/// `@unchecked` is safe because nobody writes to the buffer after the camera has filled it.
public struct VideoFrame: @unchecked Sendable {
    public let pixels: CVPixelBuffer
    /// Seconds on the camera's own clock.
    public let time: Double
    public let side: CameraSide
    /// Clockwise degrees that make the frame upright on the portrait screen.
    public let angle: Double
    /// The zoom it was taken with, 1 for the main lens.
    public let zoom: Double
}

/// Passes camera frames to one listener at a time, and only as many as it can use.
final class FrameRelay: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, Sendable {
    private struct Listener {
        let number: Int
        let continuation: AsyncStream<VideoFrame>.Continuation
    }

    private struct Camera {
        var side = CameraSide.back
        var angle = 90.0
        var mainLensFactor = 1.0
    }

    private struct State {
        var listener: Listener?
        var count = 0
        var lastTime = -Double.infinity
        var interval: Double? = AnalysisPace.interval(at: .normal)
        var camera = Camera()
    }

    private let state = Mutex(State())
    private let telemetry: Telemetry

    init(telemetry: Telemetry) {
        self.telemetry = telemetry
    }

    func frames() -> AsyncStream<VideoFrame> {
        // Only the newest frame waits. Advice about an old one would be wrong.
        let (stream, continuation) = AsyncStream<VideoFrame>.makeStream(bufferingPolicy: .bufferingNewest(1))
        let (number, previous) = state.withLock { state in
            let previous = state.listener
            state.count += 1
            state.listener = Listener(number: state.count, continuation: continuation)
            return (state.count, previous)
        }
        // Outside the lock, because finishing a stream calls its handler below, which takes the lock itself.
        previous?.continuation.finish()
        continuation.onTermination = { [weak self] _ in
            self?.state.withLock { state in
                if state.listener?.number == number { state.listener = nil }
            }
        }
        return stream
    }

    /// Seconds between frames, or nil to send none.
    func setInterval(_ interval: Double?) {
        state.withLock { $0.interval = interval }
    }

    func setCamera(side: CameraSide, angle: Double, mainLensFactor: Double) {
        state.withLock { $0.camera = Camera(side: side, angle: angle, mainLensFactor: mainLensFactor) }
    }

    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        telemetry.frameArrived()
        let time = CMSampleBufferGetPresentationTimeStamp(sampleBuffer).seconds
        guard let pixels = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let target = state.withLock { state -> (AsyncStream<VideoFrame>.Continuation, Camera)? in
            // A little slack, or a 30 fps camera would skip every other wanted frame.
            guard let listener = state.listener, let interval = state.interval,
                time - state.lastTime >= interval * 0.9 || time < state.lastTime
            else { return nil }
            state.lastTime = time
            return (listener.continuation, state.camera)
        }
        guard let (continuation, camera) = target else { return }
        let device = (connection.inputPorts.first?.input as? AVCaptureDeviceInput)?.device
        continuation.yield(
            VideoFrame(
                pixels: pixels,
                time: time,
                side: camera.side,
                angle: camera.angle,
                zoom: (device.map { Double($0.videoZoomFactor) } ?? camera.mainLensFactor) / camera.mainLensFactor
            )
        )
    }
}
