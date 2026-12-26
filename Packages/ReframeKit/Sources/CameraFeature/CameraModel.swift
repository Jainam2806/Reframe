import Observation
import ReframeCore

/// Decides what the camera screen shows.
@MainActor
@Observable
public final class CameraModel {
    public private(set) var phase: CameraPhase = .checking
    /// True until somebody could read that the lens needs a wipe.
    public private(set) var needsLensWarning = false

    private let camera: any CameraService
    private var isActive = false
    /// Owned here and not by a view, because cancelling a listener would end the camera's events for good.
    @ObservationIgnored private var listener: Task<Void, Never>?
    @ObservationIgnored private var lastLensWarning: ContinuousClock.Instant?

    public init(camera: any CameraService) {
        self.camera = camera
        listener = Task { [weak self, events = camera.events] in
            for await event in events {
                self?.receive(event)
            }
        }
    }

    isolated deinit {
        listener?.cancel()
    }

    /// Call when the app comes to the front. The permission may have changed in Settings meanwhile.
    public func activate() async {
        isActive = true
        let permission = await camera.permission()
        guard isActive else { return }
        if permission == .granted {
            await start()
        } else {
            phase = CameraPhase(permission: permission)
        }
    }

    /// Call when the app leaves the screen, so the camera and its green light switch off.
    public func deactivate() async {
        isActive = false
        await camera.stop()
    }

    /// Call when the person agrees to be asked. The system prompt appears next.
    public func continueToPermission() async {
        let permission = await camera.requestPermission()
        phase = CameraPhase(permission: permission)
        if permission == .granted {
            await start()
        }
    }

    public func retry() async {
        await start()
    }

    private func receive(_ event: CameraEvent) {
        if event == .lensIsSmudged { warnAboutLens() }
        phase = phase.applying(event)
    }

    /// A scratch looks like a smudge and never goes away, so this is not said each time the camera comes back.
    private func warnAboutLens() {
        needsLensWarning = lastLensWarning.map { $0.duration(to: .now) > .seconds(1800) } ?? true
    }

    /// Call when the warning is on the screen.
    func lensWarningIsShown() {
        needsLensWarning = false
        lastLensWarning = .now
    }

    private func start() async {
        if phase != .live {
            phase = .starting
        }
        do {
            try await camera.start()
        } catch {
            phase = .failed(error)
            return
        }
        // The app may have left the screen while the camera was starting.
        guard isActive else {
            await camera.stop()
            return
        }
        // An interruption that arrived during the start is newer than this result.
        if phase == .starting {
            phase = .live
        }
    }
}
