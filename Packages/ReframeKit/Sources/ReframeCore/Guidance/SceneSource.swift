/// Watches the camera's picture and reports what is in it.
public protocol SceneSource: Sendable {
    /// Readings until the listener stops. Nothing is analysed while nobody listens, which saves the battery.
    func readings() -> AsyncStream<SceneReading>
    /// Which way up the picture is, so people are found when the phone is held sideways.
    func setHold(_ hold: DeviceHold) async
    /// Starts or stops following something by its looks. Readings then carry its place in `tracked`.
    func follow(_ order: TrackingOrder) async
}

/// Says when to look for things as well as people, which is the slowest part of reading a scene.
public struct ObjectPace: Sendable {
    /// Next to someone large, looking now and then is enough to remember the landmark they walk past.
    private static let rest = 0.25
    private var lastLook = -Double.infinity

    public init() {}

    public mutating func shouldLook(in scene: SceneReading) -> Bool {
        // The clock starts over when the camera changes.
        let isRested = scene.time - lastLook >= Self.rest || scene.time < lastLook
        guard isRested || !scene.hasClearSubject else { return false }
        lastLook = scene.time
        return true
    }
}

/// How hard to work, given how warm the phone is.
public enum AnalysisPace {
    public enum Heat: Int, Comparable, Sendable {
        case normal, warm, hot, critical

        public static func < (first: Heat, second: Heat) -> Bool { first.rawValue < second.rawValue }
    }

    /// Seconds between two analysed frames. Nil means stop, so that the camera itself can go on.
    public static func interval(at heat: Heat) -> Double? {
        switch heat {
        case .normal: 1.0 / 12
        case .warm: 1.0 / 10
        case .hot: 1.0 / 5
        case .critical: nil
        }
    }
}
