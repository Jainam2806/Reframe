@preconcurrency import AVFoundation
import ImageIO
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
    /// Stops brighter or darker than the camera would choose, because somebody asked for it.
    public let brightness: Double
    /// False when a thing that is a hand's width away stays blurred.
    public let focusesClose: Bool

    /// How the raw frame has to be turned for the way the phone is held. The front camera shows a mirror picture.
    public func orientation(for hold: DeviceHold) -> CGImagePropertyOrientation {
        let isMirrored = side == .front
        return switch SensorMap.quarterTurns(angle: angle, hold: hold, isMirrored: isMirrored) {
        case 1: isMirrored ? .leftMirrored : .right
        case 2: isMirrored ? .downMirrored : .down
        case 3: isMirrored ? .rightMirrored : .left
        default: isMirrored ? .upMirrored : .up
        }
    }
}

/// Who wants frames: the guidance now and then, the screen every one of them, a tip just one, the look at everyone's
/// eyes a few right after a photo, and the memory of where somebody started one.
public enum FramePurpose: Hashable, Sendable, CaseIterable {
    case analysis, display, tip, eyes, start
}

/// Passes camera frames to one listener for each purpose, and only as many as it can use.
final class FrameRelay: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, Sendable {
    private struct Listener {
        let number: Int
        let continuation: AsyncStream<VideoFrame>.Continuation
    }

    private struct Camera {
        var side = CameraSide.back
        var angle = 90.0
        var mainLensFactor = 1.0
        var focusesClose = true
    }

    private struct State {
        var listeners: [FramePurpose: Listener] = [:]
        var count = 0
        var lastAnalysis = -Double.infinity
        var interval: Double? = AnalysisPace.interval(at: .normal)
        var camera = Camera()
    }

    private let state = Mutex(State())
    private let telemetry: Telemetry

    init(telemetry: Telemetry) {
        self.telemetry = telemetry
    }

    func frames(for purpose: FramePurpose) -> AsyncStream<VideoFrame> {
        // Only the newest frame waits. Advice about an old one would be wrong.
        let (stream, continuation) = AsyncStream<VideoFrame>.makeStream(bufferingPolicy: .bufferingNewest(1))
        let (number, previous) = state.withLock { state in
            let previous = state.listeners[purpose]
            state.count += 1
            state.listeners[purpose] = Listener(number: state.count, continuation: continuation)
            return (state.count, previous)
        }
        // Outside the lock, because finishing a stream calls its handler below, which takes the lock itself.
        previous?.continuation.finish()
        continuation.onTermination = { [weak self] _ in
            self?.state.withLock { state in
                if state.listeners[purpose]?.number == number { state.listeners[purpose] = nil }
            }
        }
        return stream
    }

    /// Seconds between two frames for the guidance, or nil to send it none.
    func setInterval(_ interval: Double?) {
        state.withLock { $0.interval = interval }
    }

    func setCamera(side: CameraSide, angle: Double, mainLensFactor: Double, focusesClose: Bool) {
        state.withLock {
            $0.camera = Camera(
                side: side,
                angle: angle,
                mainLensFactor: mainLensFactor,
                focusesClose: focusesClose
            )
        }
    }

    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        telemetry.frameArrived()
        let time = CMSampleBufferGetPresentationTimeStamp(sampleBuffer).seconds
        guard let pixels = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let (listeners, camera) = state.withLock { state in
            var ready: [Listener] = []
            for purpose in [FramePurpose.display, .tip, .eyes, .start] {
                if let listener = state.listeners[purpose] { ready.append(listener) }
            }
            // A little slack, or a 30 fps camera would skip every other wanted frame.
            if let guide = state.listeners[.analysis], let interval = state.interval,
                time - state.lastAnalysis >= interval * 0.9 || time < state.lastAnalysis
            {
                state.lastAnalysis = time
                ready.append(guide)
            }
            return (ready, state.camera)
        }
        guard !listeners.isEmpty else { return }
        let device = (connection.inputPorts.first?.input as? AVCaptureDeviceInput)?.device
        // While the camera changes, a last frame of the old one can still arrive. It would be turned the wrong way.
        if let device, (device.position == .front) != (camera.side == .front) { return }
        let factor = device.map { Double($0.videoZoomFactor) } ?? camera.mainLensFactor
        let frame = VideoFrame(
            pixels: pixels,
            time: time,
            side: camera.side,
            // What the connection has turned by itself is done. Apple asks for this on every phone.
            angle: SensorMap.angleLeft(of: camera.angle, afterTurning: Double(connection.videoRotationAngle)),
            zoom: factor / camera.mainLensFactor,
            brightness: device.map { Double($0.exposureTargetBias) } ?? 0,
            focusesClose: camera.focusesClose
        )
        for listener in listeners { listener.continuation.yield(frame) }
    }
}
