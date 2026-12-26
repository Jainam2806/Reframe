import CoreMotion
import ReframeCore

/// Reads gravity from the iPhone's motion sensors.
///
/// `@unchecked` is safe because the manager is only started and stopped from its own queue.
public final class MotionGravitySource: GravitySource, @unchecked Sendable {
    private let manager = CMMotionManager()
    private let queue: OperationQueue

    /// - Parameter rate: Readings a second. Thirty looks smooth, costs little and is what `LevelTracker` counts on.
    public init(rate: Double = 30) {
        queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1
        manager.deviceMotionUpdateInterval = 1 / rate
    }

    public func readings() -> AsyncStream<Gravity> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            guard manager.isDeviceMotionAvailable else {
                continuation.finish()
                return
            }
            queue.addOperation { [self] in
                manager.startDeviceMotionUpdates(to: queue) { motion, _ in
                    guard let gravity = motion?.gravity else { return }
                    continuation.yield(Gravity(x: gravity.x, y: gravity.y, z: gravity.z))
                }
            }
            continuation.onTermination = { [self] _ in
                queue.addOperation { [self] in manager.stopDeviceMotionUpdates() }
            }
        }
    }
}
