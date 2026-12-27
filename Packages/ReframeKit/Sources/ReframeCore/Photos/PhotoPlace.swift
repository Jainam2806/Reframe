/// Where on Earth a photo was taken.
public struct PhotoPlace: Codable, Equatable, Sendable {
    public var latitude: Double
    public var longitude: Double
    /// Metres above the sea, if known.
    public var altitude: Double?
    /// How many metres off it may be.
    public var accuracy: Double

    public init(latitude: Double, longitude: Double, altitude: Double? = nil, accuracy: Double) {
        self.latitude = latitude
        self.longitude = longitude
        self.altitude = altitude
        self.accuracy = accuracy
    }
}

public enum PlaceNews: Equatable, Sendable {
    case here(PhotoPlace)
    /// The phone lost track. The last place may be far away by now.
    case lost
    /// The person said no, or the phone does not allow it.
    case refused
}

/// Knows where the phone is. It only looks while somebody listens, and asks for access the first time.
public protocol PlaceSource: Sendable {
    func places() -> AsyncStream<PlaceNews>
}
