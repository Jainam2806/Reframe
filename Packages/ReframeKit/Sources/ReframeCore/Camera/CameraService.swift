/// Whether the person has let Reframe use the camera.
public enum CameraPermission: Equatable, Sendable {
    case notAsked
    case granted
    case denied
    /// Blocked by Screen Time or a device policy, so asking the person cannot change it.
    case restricted
}

/// Why a camera that was working has paused.
public enum CameraInterruption: Equatable, Sendable {
    case usedByAnotherApp
    case sharingTheScreen
    case tooHot
    case other
}

public enum CameraError: Error, Equatable, Sendable {
    case noCamera
    case cannotConfigure
    case stoppedUnexpectedly
}

/// Changes the camera reports after it has started.
public enum CameraEvent: Equatable, Sendable {
    case interrupted(CameraInterruption)
    case resumed
    case failed(CameraError)
    /// A fingerprint, a drop or dust makes the picture hazy.
    case lensIsSmudged
}

/// The camera, as the rest of the app sees it. Tests and the simulator use a stand-in.
public protocol CameraService: Sendable {
    /// Changes since the camera started. Meant for one listener.
    var events: AsyncStream<CameraEvent> { get }

    func permission() async -> CameraPermission
    func requestPermission() async -> CameraPermission
    func start() async throws(CameraError)
    func stop() async
}
