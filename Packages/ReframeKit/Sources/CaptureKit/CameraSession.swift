@preconcurrency import AVFoundation
import ReframeCore

/// The iPhone's real cameras.
///
/// Starting and stopping a capture session blocks its thread, so this actor runs on its own queue
/// instead of the shared pool that the rest of the app uses.
public actor CameraSession: PhotoCamera {
    public nonisolated let events: AsyncStream<CameraEvent>
    /// Hand this to `CameraPreview` to show what the camera sees.
    public nonisolated let preview: PreviewSource

    let queue = DispatchSerialQueue(label: "reframe.camera")
    private let sendEvent: AsyncStream<CameraEvent>.Continuation
    public nonisolated let dial: AsyncStream<DialChange>
    let dialRelay: DialRelay
    var lookPicker: AVCaptureIndexPicker?
    var lookNames: [String] = []
    var selectedLook = 0
    var isDialOn = true
    private var isConfigured = false
    var input: AVCaptureDeviceInput?
    let photoOutput = AVCapturePhotoOutput()
    let frameOutput = AVCaptureVideoDataOutput()
    let focusOutput = AVCaptureMetadataOutput()
    let focusListener = FocusListener()
    let frameQueue = DispatchQueue(label: "reframe.frames", qos: .userInitiated)
    nonisolated let relay: FrameRelay
    let telemetry: Telemetry
    /// True while photos get a look, which needs the whole photo at once.
    var finishesPhotos = false
    let canFinishPhotosLater: @Sendable () -> Bool
    var rotation: AVCaptureDevice.RotationCoordinator?
    /// Clockwise degrees that make the sensor's picture upright on the portrait screen.
    var uprightAngle = 90.0
    var receivers: [Int64: PhotoReceiver] = [:]
    var waitingForShots: [CheckedContinuation<Void, Never>] = []
    var focusReset: Task<Void, Never>?
    var isFocusLocked = false
    private var observers: [NotificationTokens] = []
    private var lensStatus: NSKeyValueObservation?

    /// Whether the app wants a picture now. The system can report errors after a stop.
    private var wantsRunning = false
    private var interruption: CameraInterruption?
    private var hasRestarted = false

    public nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    var session: AVCaptureSession { preview.session }

    /// - Parameter canFinishPhotosLater: Whether the photo library may take a quick version now and finish it later.
    public init(
        telemetry: Telemetry = Telemetry(),
        canFinishPhotosLater: @escaping @Sendable () -> Bool = { false }
    ) {
        self.telemetry = telemetry
        self.canFinishPhotosLater = canFinishPhotosLater
        preview = PreviewSource(telemetry: telemetry)
        relay = FrameRelay(telemetry: telemetry)
        (events, sendEvent) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(8))
        let (dial, turned) = AsyncStream<DialChange>.makeStream(bufferingPolicy: .bufferingNewest(16))
        self.dial = dial
        dialRelay = DialRelay(turned: turned)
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
            if let device = input?.device { settle(on: device) }
            observeSession()
            isConfigured = true
        }
        wantsRunning = true
        hasRestarted = false
        if !session.isRunning {
            // The person may have allowed Photos since last time.
            updateDeferredDelivery()
            watchLens()
            session.startRunning()
            telemetry.log("camera started")
        }
        if session.isInterrupted {
            sendEvent.yield(.interrupted(interruption ?? .other))
        } else if !session.isRunning {
            wantsRunning = false
            throw .cannotConfigure
        }
    }

    public func stop() async {
        wantsRunning = false
        interruption = nil
        await shotsAreDone()
        // The app may have come back while the last photo finished.
        guard !wantsRunning else { return }
        // An interrupted session is not running, and would come back by itself.
        if session.isRunning || session.isInterrupted {
            session.stopRunning()
        }
    }

    // MARK: - Changes while running

    /// Registers before the session starts, so nothing it reports is missed.
    private func observeSession() {
        let sessionNews = NotificationTokens(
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
        let movement = NotificationTokens(
            object: nil,
            [
                AVCaptureDevice.subjectAreaDidChangeNotification: { [weak self] _ in
                    Task { await self?.pictureHasMoved() }
                }
            ]
        )
        observers = [sessionNews, movement]
    }

    /// Looks once after each start whether the back lens is clean. More often would cost battery.
    /// Switching cameras can turn this off, so it is asked for before every start.
    private func watchLens() {
        guard let device = input?.device, device.position == .back else { return }
        guard device.activeFormat.isCameraLensSmudgeDetectionSupported else {
            telemetry.log("lens check not supported")
            return
        }
        withLock(on: device) { $0.setCameraLensSmudgeDetectionEnabled(true, detectionInterval: .invalid) }
        lensStatus = device.observe(\.cameraLensSmudgeDetectionStatus) { [sendEvent, telemetry] device, _ in
            guard device.cameraLensSmudgeDetectionStatus == .smudged else { return }
            telemetry.log("lens is smudged")
            sendEvent.yield(.lensIsSmudged)
        }
    }

    private func pause(for reason: CameraInterruption) {
        interruption = reason
        telemetry.log("camera interrupted: \(reason)")
        if wantsRunning { sendEvent.yield(.interrupted(reason)) }
    }

    private func resume() async {
        interruption = nil
        // The system starts the camera again by itself, unless its media service restarted during the interruption.
        for wait in [0.3, 1, 1] where wantsRunning && !session.isRunning {
            try? await Task.sleep(for: .seconds(wait))
            guard wantsRunning, interruption == nil, !session.isInterrupted else { return }
            if !session.isRunning { session.startRunning() }
        }
        guard wantsRunning else { return }
        if session.isRunning { sendEvent.yield(.resumed) } else { giveUp() }
    }

    private func giveUp() {
        wantsRunning = false
        sendEvent.yield(.failed(.stoppedUnexpectedly))
    }

    /// The system's media service can restart underneath the app, and one fresh start fixes that.
    /// Anything else, or a second failure in a row, is for the person to decide.
    private func recover(byRestarting canRestart: Bool) {
        telemetry.log("camera error, restart \(canRestart ? "possible" : "not possible")")
        // Shots that were under way will not finish any more.
        for receiver in receivers.values { receiver.giveUp() }
        guard wantsRunning, !session.isInterrupted else { return }
        interruption = nil
        if canRestart, !hasRestarted {
            hasRestarted = true
            // A pause for the screen too, so that it sends the zoom and the focus again.
            sendEvent.yield(.interrupted(.other))
            session.startRunning()
            if session.isRunning {
                sendEvent.yield(.resumed)
                return
            }
        }
        giveUp()
    }
}

/// Keeps notification handlers registered for as long as it lives.
///
/// `@unchecked` is safe because the tokens never change, and `NotificationCenter` may be used from any thread.
private final class NotificationTokens: @unchecked Sendable {
    private let tokens: [any NSObjectProtocol]

    init(object: AnyObject?, _ handlers: [Notification.Name: @Sendable (Notification) -> Void]) {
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
