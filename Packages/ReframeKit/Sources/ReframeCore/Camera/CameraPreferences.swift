import Foundation

/// The person's camera choices, kept between launches.
public struct CameraPreferences: Equatable, Sendable {
    public var grid: GridStyle
    public var showsGuidance: Bool
    public var showsLevel: Bool
    /// The hidden measurements over the picture.
    public var showsDebug: Bool

    public init(
        grid: GridStyle = .thirds,
        showsGuidance: Bool = true,
        showsLevel: Bool = true,
        showsDebug: Bool = false
    ) {
        self.grid = grid
        self.showsGuidance = showsGuidance
        self.showsLevel = showsLevel
        self.showsDebug = showsDebug
    }
}

/// Reads and writes preferences on this phone only.
public struct PreferencesStore {
    private enum Key {
        static let grid = "camera.grid"
        static let showsGuidance = "camera.showsGuidance"
        static let showsLevel = "camera.showsLevel"
        static let showsDebug = "camera.showsDebug"
    }

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func load() -> CameraPreferences {
        var preferences = CameraPreferences()
        // A value from a newer version that this one does not know falls back to the default.
        if let grid = defaults.string(forKey: Key.grid).flatMap(GridStyle.init) {
            preferences.grid = grid
        }
        if let shows = defaults.object(forKey: Key.showsGuidance) as? Bool {
            preferences.showsGuidance = shows
        }
        if let shows = defaults.object(forKey: Key.showsLevel) as? Bool {
            preferences.showsLevel = shows
        }
        preferences.showsDebug = defaults.bool(forKey: Key.showsDebug)
        return preferences
    }

    public func save(_ preferences: CameraPreferences) {
        defaults.set(preferences.grid.rawValue, forKey: Key.grid)
        defaults.set(preferences.showsGuidance, forKey: Key.showsGuidance)
        defaults.set(preferences.showsLevel, forKey: Key.showsLevel)
        defaults.set(preferences.showsDebug, forKey: Key.showsDebug)
    }
}
