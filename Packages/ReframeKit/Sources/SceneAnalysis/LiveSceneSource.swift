import CaptureKit
import Foundation
import ImageIO
import ReframeCore
import Synchronization

/// Reads the live camera picture, a few times a second and slower when the phone gets hot.
public final class LiveSceneSource: SceneSource {
    let camera: CameraSession
    private let analyzer = SceneAnalyzer()
    private let telemetry: Telemetry
    private let hold = Mutex(DeviceHold.portrait)
    private let order = Mutex<TrackingOrder?>(nil)
    private let isStill = Mutex(false)
    private let productShape = Mutex<PhotoShape?>(nil)

    public init(camera: CameraSession, telemetry: Telemetry = Telemetry()) {
        self.telemetry = telemetry
        self.camera = camera
    }

    public var isTooHot: Bool { AnalysisPace.interval(at: .now, isSavingPower: false) == nil }

    var currentHold: DeviceHold { hold.withLock { $0 } }

    public func setHold(_ hold: DeviceHold) {
        self.hold.withLock { $0 = hold }
    }

    public func lookForProducts(_ shape: PhotoShape?) {
        productShape.withLock { $0 = shape }
    }

    public func setStill(_ isStill: Bool) {
        self.isStill.withLock { $0 = isStill }
    }

    public func follow(_ order: TrackingOrder) {
        self.order.withLock { $0 = order }
    }

    public func readings() -> AsyncStream<SceneReading> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let work = Task(priority: .userInitiated) { [self] in
                let heat = Task { await followHeat() }
                defer { heat.cancel() }
                var pace = ObjectPace()
                var follower = LookFollower()
                var wasOutdoors: Bool?
                var rest = RestWatch()
                for await frame in camera.frames(for: .analysis) {
                    let hold = currentHold
                    let orientation = frame.orientation(for: hold)
                    let start = ContinuousClock.now
                    if let order = order.withLock({ order in
                        defer { order = nil }
                        return order
                    }) {
                        follower.obey(order)
                        rest.wake()
                    }
                    // While nothing moves, there is no news and no reason to get warm.
                    guard rest.isDue(at: frame.time, isPhoneStill: isStill.withLock { $0 }) else { continue }
                    var reading = await read(frame, orientation: orientation, pace: &pace)
                    reading.zoom = frame.zoom
                    reading.focusesClose = frame.focusesClose
                    reading.hold = hold
                    if frame.brightness < 0 { reading.light = nil }
                    if let isOutdoors = reading.isOutdoors, isOutdoors != wasOutdoors {
                        wasOutdoors = isOutdoors
                        telemetry.log("outdoors: \(isOutdoors)")
                    }
                    reading.tracked = await follower.place(in: frame.pixels, orientation: orientation)
                    rest.note(reading)
                    telemetry.analysisFinished(after: (ContinuousClock.now - start) / .seconds(1))
                    continuation.yield(reading)
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in work.cancel() }
        }
    }

    private func read(
        _ frame: VideoFrame,
        orientation: CGImagePropertyOrientation,
        pace: inout ObjectPace
    ) async -> SceneReading {
        guard let shape = productShape.withLock({ $0 }) else {
            return await analyzer.read(
                frame.pixels,
                orientation: orientation,
                side: frame.side,
                time: frame.time,
                pace: &pace
            )
        }
        var reading = SceneReading(time: frame.time, side: frame.side)
        if pace.shouldLookForProducts(at: frame.time) {
            await analyzer.findProduct(in: frame.pixels, orientation: orientation, shape: shape, for: &reading)
        }
        return reading
    }

    public func picture() async -> Data? {
        for await frame in camera.frames(for: .start) {
            return SmallPicture.photo(of: frame, orientation: frame.orientation(for: currentHold))
        }
        return nil
    }

    private func followHeat() async {
        setPace()
        await withTaskGroup(of: Void.self) { group in
            for name in [ProcessInfo.thermalStateDidChangeNotification, .NSProcessInfoPowerStateDidChange] {
                group.addTask { [self] in
                    for await _ in NotificationCenter.default.notifications(named: name).map({ _ in () }) { setPace() }
                }
            }
        }
    }

    private func setPace() {
        let isSavingPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        telemetry.log("heat: \(AnalysisPace.Heat.now), saving power: \(isSavingPower)")
        camera.setAnalysisInterval(AnalysisPace.interval(at: .now, isSavingPower: isSavingPower))
    }
}

extension AnalysisPace.Heat {
    static var now: Self {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: .normal
        case .fair: .warm
        case .serious: .hot
        case .critical: .critical
        @unknown default: .hot
        }
    }
}
