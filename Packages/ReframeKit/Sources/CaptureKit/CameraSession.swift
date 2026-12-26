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
    private var observers: [Task<Void, Never>] = []

    public nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    private var session: AVCaptureSession { preview.session }

    public init() {
        (events, sendEvent) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(8))
    }

    deinit {
        for observer in observers { observer.cancel() }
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
        if !session.isRunning {
            session.startRunning()
        }
        if session.isInterrupted {
            sendEvent.yield(.interrupted(.other))
        } else if !session.isRunning {
            throw .cannotConfigure
        }
    }

    public func stop() {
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

    private func observeSession() {
        let center = NotificationCenter.default
        let session = session
        let sendEvent = sendEvent
        observers = [
            Task {
                for await note in center.notifications(
                    named: AVCaptureSession.wasInterruptedNotification,
                    object: session
                ) {
                    if let reason = CameraInterruption(note) {
                        sendEvent.yield(.interrupted(reason))
                    }
                }
            },
            Task {
                for await _ in center.notifications(
                    named: AVCaptureSession.interruptionEndedNotification,
                    object: session
                ) {
                    sendEvent.yield(.resumed)
                }
            },
            Task { [weak self] in
                for await _ in center.notifications(named: AVCaptureSession.runtimeErrorNotification, object: session) {
                    await self?.recover()
                }
            },
        ]
    }

    /// The system's media service can restart underneath the app. One fresh start usually fixes it.
    private func recover() {
        session.startRunning()
        sendEvent.yield(session.isRunning ? .resumed : .failed(.stoppedUnexpectedly))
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
