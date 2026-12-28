import struct Foundation.Data

/// Watches the camera's picture and reports what is in it.
public protocol SceneSource: Sendable {
    /// Readings until the listener stops. Nothing is analysed while nobody listens, which saves the battery.
    func readings() -> AsyncStream<SceneReading>
    /// Which way up the picture is, so people are found when the phone is held sideways.
    func setHold(_ hold: DeviceHold) async
    /// Looks for products and their background instead of people. Nil goes back to people.
    /// - Parameter shape: The part of the picture that is kept, which is where the background matters.
    func lookForProducts(_ shape: PhotoShape?) async
    /// Starts or stops following something by its looks. Readings then carry its place in `tracked`.
    func follow(_ order: TrackingOrder) async
    /// Whether the phone lies on a table or stands on a tripod. Then a look now and then is enough.
    func setStill(_ isStill: Bool) async
    /// The picture as it is now, small and the way a photo would show it. It stays in memory.
    func picture() async -> Data?
    /// True while the phone is so hot that nothing is looked at. Photos still work.
    var isTooHot: Bool { get }
}

extension SceneSource {
    public var isTooHot: Bool { false }
    public func setStill(_ isStill: Bool) {}
    public func picture() -> Data? { nil }
}

/// Says when to look for things as well as people, which is the slowest part of reading a scene.
public struct ObjectPace: Sendable {
    /// Next to someone large, looking now and then is enough to remember the landmark they walk past.
    private static let rest = 0.25
    /// Next to someone small, who may only be passing in front of what the photo is about.
    private static let shortRest = 0.15
    private static let emptyRest = 0.3
    private static let productRest = 0.2
    private static let faceRest = 0.3
    private static let placeRest = 0.5
    private var lastLook = -Double.infinity
    private var lastPlace = -Double.infinity
    private var lastFaces = -Double.infinity
    private static let outdoorsRest = 2.0
    private var hasThings = false
    private var lastOutdoors = -Double.infinity

    public init() {}

    public mutating func shouldLook(in scene: SceneReading) -> Bool {
        // The clock starts over when the camera changes.
        let isEmpty = scene.bodies.isEmpty && scene.faces.isEmpty
        // Whatever has the guidance needs a fresh look often. Where nothing stood out, nothing will in a moment.
        let rest = scene.hasClearSubject ? Self.rest : !isEmpty ? Self.shortRest : hasThings ? 0 : Self.emptyRest
        // A selfie is about people.
        guard scene.side == .back else { return false }
        guard scene.time - lastLook >= rest || scene.time < lastLook else { return false }
        lastLook = scene.time
        return true
    }

    public mutating func note(things: [Subject]) { hasThings = !things.isEmpty }

    /// Buildings stand still.
    public mutating func shouldLookAtThePlace(at time: Double) -> Bool {
        guard time - lastPlace >= Self.placeRest || time < lastPlace else { return false }
        lastPlace = time
        return true
    }

    /// Whether this is a view or a room. People do not go through doors that often.
    public mutating func shouldAskWhetherOutdoors(at time: Double) -> Bool {
        guard time - lastOutdoors >= Self.outdoorsRest || time < lastOutdoors else { return false }
        lastOutdoors = time
        return true
    }

    /// Which way people look. A pose lasts longer than this.
    public mutating func shouldLookAtFaces(at time: Double) -> Bool {
        guard time - lastFaces >= Self.faceRest || time < lastFaces else { return false }
        lastFaces = time
        return true
    }

    /// Cutting out a product is the most work of all, and products stand still.
    public mutating func shouldLookForProducts(at time: Double) -> Bool {
        guard time - lastLook >= Self.productRest || time < lastLook else { return false }
        lastLook = time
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
    /// - Parameter isSavingPower: The person asked the phone to make the battery last.
    public static func interval(at heat: Heat, isSavingPower: Bool = false) -> Double? {
        switch heat {
        case .normal: isSavingPower ? 1.0 / 8 : 1.0 / 12
        case .warm: 1.0 / 8
        case .hot: 1.0 / 5
        case .critical: nil
        }
    }
}
