@preconcurrency import AVFoundation
import ReframeCore

/// The iPhone's real back camera.
///
/// Starting and stopping a capture session blocks its thread, so this actor runs on its own queue
/// instead of the shared pool that the rest of the app uses.
public actor CameraSession: CameraService {
    public nonisolated let events: AsyncStream<CameraEvent>
    /// Hand this to `CameraPreview` to show what the camera sees.
    public nonisolated let preview = PreviewSource()

    private let queue = DispatchSerialQueue(label: "reframe.camera")
    private let sendEvent: AsyncStream<CameraEvent>.Continuation
    private var isConfigured = false
    private var observers: NotificationTokens?

    /// Whether the app wants a picture now. The system can report errors after a stop.
    private var wantsRunning = false
    private var interruption: CameraInterruption?
    private var hasRestarted = false

    public nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    private var session: AVCaptureSession { preview.session }

    public init() {
        (events, sendEvent) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(8))
    }

    deinit {
        sendEvent.finish()
    }

    public func permission() -> CameraPermission {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .notDetermined: .notAsked
        case .authorized: .granted
        case .restricted: .restricted
        case .denied: .denied
        @unknown default: .denied
        }
    }

    public func requestPermission() async -> CameraPermission {
        _ = await AVCaptureDevice.requestAccess(for: .video)
        return permission()
    }

    public func start() throws(CameraError) {
        if !isConfigured {
            try configure()
            observeSession()
            isConfigured = true
        }
        wantsRunning = true
        hasRestarted = false
        if !session.isRunning {
            session.startRunning()
        }
        if session.isInterrupted {
            sendEvent.yield(.interrupted(interruption ?? .other))
        } else if !session.isRunning {
            throw .cannotConfigure
        }
    }

    public func stop() {
        wantsRunning = false
        interruption = nil
        if session.isRunning {
            session.stopRunning()
        }
    }

    // MARK: - Setup

    private func configure() throws(CameraError) {
        guard let device = Self.bestBackCamera() else { throw .noCamera }

        session.beginConfiguration()
        defer { session.commitConfiguration() }

        session.sessionPreset = .photo
        guard let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) else {
            throw .cannotConfigure
        }
        session.addInput(input)
        startAtMainLens(device)
    }

    /// Prefers a multi-lens camera, so later zooming moves between lenses smoothly.
    private static func bestBackCamera() -> AVCaptureDevice? {
        AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInTripleCamera, .builtInDualWideCamera, .builtInDualCamera, .builtInWideAngleCamera],
            mediaType: .video,
            position: .back
        ).devices.first
    }

    private func startAtMainLens(_ device: AVCaptureDevice) {
        let factor = LensZoom.mainLensFactor(
            startsAtUltraWide: device.constituentDevices.first?.deviceType == .builtInUltraWideCamera,
            switchOverFactors: device.virtualDeviceSwitchOverVideoZoomFactors.map(\.doubleValue)
        )
        // A failed lock only means the view starts wider than usual, so the camera still opens.
        guard (try? device.lockForConfiguration()) != nil else { return }
        device.videoZoomFactor = min(CGFloat(factor), device.maxAvailableVideoZoomFactor)
        device.unlockForConfiguration()
    }

    // MARK: - Changes while running

    /// Registers before the session starts, so nothing it reports is missed.
    private func observeSession() {
        observers = NotificationTokens(
            object: session,
            [
                AVCaptureSession.wasInterruptedNotification: { [weak self] note in
                    guard let reason = CameraInterruption(note) else { return }
                    Task { await self?.pause(for: reason) }
                },
                AVCaptureSession.interruptionEndedNotification: { [weak self] _ in
                    Task { await self?.resume() }
                },
                AVCaptureSession.runtimeErrorNotification: { [weak self] note in
                    let error = note.userInfo?[AVCaptureSessionErrorKey] as? AVError
                    let canRestart = error?.code == .mediaServicesWereReset
                    Task { await self?.recover(byRestarting: canRestart) }
                },
            ]
        )
    }

    private func pause(for reason: CameraInterruption) {
        interruption = reason
        if wantsRunning { sendEvent.yield(.interrupted(reason)) }
    }

    private func resume() {
        interruption = nil
        if wantsRunning { sendEvent.yield(.resumed) }
    }

    /// The system's media service can restart underneath the app, and one fresh start fixes that.
    /// Anything else, or a second failure in a row, is for the person to decide.
    private func recover(byRestarting canRestart: Bool) {
        guard wantsRunning, interruption == nil else { return }
        if canRestart, !hasRestarted {
            hasRestarted = true
            session.startRunning()
            if session.isRunning {
                sendEvent.yield(.resumed)
                return
            }
        }
        wantsRunning = false
        sendEvent.yield(.failed(.stoppedUnexpectedly))
    }
}

/// Keeps notification handlers registered for as long as it lives.
///
/// `@unchecked` is safe because the tokens never change, and `NotificationCenter` may be used from any thread.
private final class NotificationTokens: @unchecked Sendable {
    private let tokens: [any NSObjectProtocol]

    init(object: AnyObject, _ handlers: [Notification.Name: @Sendable (Notification) -> Void]) {
        tokens = handlers.map { name, handler in
            NotificationCenter.default.addObserver(forName: name, object: object, queue: nil, using: handler)
        }
    }

    deinit {
        for token in tokens { NotificationCenter.default.removeObserver(token) }
    }
}

extension CameraInterruption {
    /// Nil when the app only went to the background, which the screen already handles.
    fileprivate init?(_ note: Notification) {
        let value = note.userInfo?[AVCaptureSessionInterruptionReasonKey] as? Int
        switch value.flatMap(AVCaptureSession.InterruptionReason.init) {
        case .videoDeviceNotAvailableInBackground: return nil
        case .videoDeviceInUseByAnotherClient: self = .usedByAnotherApp
        case .videoDeviceNotAvailableWithMultipleForegroundApps: self = .sharingTheScreen
        case .videoDeviceNotAvailableDueToSystemPressure: self = .tooHot
        default: self = .other
        }
    }
}
