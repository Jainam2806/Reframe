import Observation
import ReframeCore

/// Decides what the camera screen shows.
@MainActor
@Observable
public final class CameraModel {
    public private(set) var phase: CameraPhase = .checking

    private let camera: any CameraService
    private var isActive = false

    public init(camera: any CameraService) {
        self.camera = camera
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

    /// Follows the camera until the calling task is cancelled.
    public func followCamera() async {
        for await event in camera.events {
            phase = phase.applying(event)
        }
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
