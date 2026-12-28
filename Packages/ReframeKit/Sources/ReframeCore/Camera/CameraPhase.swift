/// What the camera screen is showing. There is always a phase, so the screen is never just black.
public enum CameraPhase: Equatable, Sendable {
    case checking
    case explainingPermission
    case blocked(Block)
    case starting
    case live
    /// The app was left. The last picture stays until the camera is on again.
    case paused
    case interrupted(CameraInterruption)
    case failed(CameraError)

    public enum Block: Equatable, Sendable {
        case denied
        case restricted
    }

    /// The first thing to show for a permission, before the camera has started.
    public init(permission: CameraPermission) {
        switch permission {
        case .notAsked: self = .explainingPermission
        case .granted: self = .starting
        case .denied: self = .blocked(.denied)
        case .restricted: self = .blocked(.restricted)
        }
    }

    /// The phase after the camera reports a change.
    ///
    /// Events can arrive late, for example just after the person switched the permission off,
    /// so only a camera that was running reacts to them.
    public func applying(_ event: CameraEvent) -> CameraPhase {
        switch self {
        case .starting, .live, .paused, .interrupted: break
        case .checking, .explainingPermission, .blocked, .failed: return self
        }
        switch event {
        case .interrupted(let reason): return .interrupted(reason)
        case .resumed: return .live
        case .failed(let error): return .failed(error)
        case .lensIsSmudged: return self
        }
    }
}
