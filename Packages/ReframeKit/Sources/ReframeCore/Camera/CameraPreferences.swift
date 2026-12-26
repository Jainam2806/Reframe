import Foundation

/// The person's camera choices, kept between launches.
public struct CameraPreferences: Equatable, Sendable {
    public var grid: GridStyle
    public var showsGuidance: Bool
    public var showsLevel: Bool
    public var look: FilmLook
    public var border: PhotoBorder
    public var stamp: DateStamp.Style
    /// The hidden measurements over the picture.
    public var showsDebug: Bool

    public init(
        grid: GridStyle = .off,
        showsGuidance: Bool = true,
        showsLevel: Bool = true,
        look: FilmLook = .natural,
        border: PhotoBorder = .none,
        stamp: DateStamp.Style = .off,
        showsDebug: Bool = false
    ) {
        self.grid = grid
        self.showsGuidance = showsGuidance
        self.showsLevel = showsLevel
        self.look = look
        self.border = border
        self.stamp = stamp
        self.showsDebug = showsDebug
    }
}

/// Reads and writes preferences on this phone only.
public struct PreferencesStore {
    private enum Key {
        static let grid = "camera.grid"
        static let showsGuidance = "camera.showsGuidance"
        static let showsLevel = "camera.showsLevel"
        static let look = "photo.look"
        static let border = "photo.border"
        static let stamp = "photo.stamp"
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
        if let look = FilmLook.all.first(where: { $0.id == defaults.string(forKey: Key.look) }) {
            preferences.look = look
        }
        preferences.border = defaults.string(forKey: Key.border).flatMap(PhotoBorder.init) ?? preferences.border
        preferences.stamp = defaults.string(forKey: Key.stamp).flatMap(DateStamp.Style.init) ?? preferences.stamp
        preferences.showsDebug = defaults.bool(forKey: Key.showsDebug)
        return preferences
    }

    public func save(_ preferences: CameraPreferences) {
        defaults.set(preferences.grid.rawValue, forKey: Key.grid)
        defaults.set(preferences.showsGuidance, forKey: Key.showsGuidance)
        defaults.set(preferences.showsLevel, forKey: Key.showsLevel)
        defaults.set(preferences.look.id, forKey: Key.look)
        defaults.set(preferences.border.rawValue, forKey: Key.border)
        defaults.set(preferences.stamp.rawValue, forKey: Key.stamp)
        defaults.set(preferences.showsDebug, forKey: Key.showsDebug)
    }
}
