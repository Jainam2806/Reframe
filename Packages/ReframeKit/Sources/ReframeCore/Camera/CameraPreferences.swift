import Foundation

/// The person's camera choices, kept between launches.
public struct CameraPreferences: Equatable, Sendable {
    public var grid: GridStyle
    public var showsGuidance: Bool
    public var showsLevel: Bool
    public var look: FilmLook
    public var border: PhotoBorder
    public var stamp: DateStamp.Style
    /// On while products are photographed. Not kept, because the next photo is probably of a friend.
    public var isShootingProducts: Bool
    public var product: ProductStyle
    /// The shop's own look, so switching back and forth never mixes up a feed.
    public var shopLook: FilmLook
    /// Puts product photos into an album of their own. Photos then asks for more access.
    public var usesTheAlbum: Bool
    /// Tells Photos where a photo was taken. Off until somebody wants it, because it asks for their location.
    public var savesPlaces = false
    /// Three quick photos of a group, of which the best is saved. Off until a phone has shown how quick they are.
    public var takesThree = false
    /// Selfies are saved as the screen showed them, which is a mirror. Off, because writing then reads backwards.
    public var mirrorsSelfies = false
    /// Whoever switches the flash off means it for more than one evening. "On" is for one moment and not kept.
    public var isFlashOff = false
    /// The hidden measurements over the picture.
    public var showsDebug: Bool
    /// Set after the first shot that lined up. From then on nobody has to be told how it works.
    public var hasLinedUp = false
    /// Set after the first swipe to another look.
    public var hasSwipedLooks = false
    /// What was taught already.
    public var lessons = Lessons()
    /// Which look was named when the app opened, and when.
    public var namedLook: NamedLook?

    public struct NamedLook: Codable, Equatable, Sendable {
        public let id: String
        public let date: Date

        public init(id: String, date: Date) {
            self.id = id
            self.date = date
        }
    }

    public init(
        grid: GridStyle = .off,
        showsGuidance: Bool = true,
        showsLevel: Bool = true,
        look: FilmLook = .natural,
        border: PhotoBorder = .none,
        stamp: DateStamp.Style = .off,
        isShootingProducts: Bool = false,
        product: ProductStyle = ProductStyle(),
        shopLook: FilmLook = .natural,
        usesTheAlbum: Bool = false,
        showsDebug: Bool = false
    ) {
        self.grid = grid
        self.showsGuidance = showsGuidance
        self.showsLevel = showsLevel
        self.look = look
        self.border = border
        self.stamp = stamp
        self.isShootingProducts = isShootingProducts
        self.product = product
        self.shopLook = shopLook
        self.usesTheAlbum = usesTheAlbum
        self.showsDebug = showsDebug
    }

    /// Nobody wants the name on a product to read backwards.
    public var savesTheMirror: Bool { mirrorsSelfies && !isShootingProducts }

    /// The look for the next photo.
    public var currentLook: FilmLook {
        get { isShootingProducts ? shopLook : look }
        set { if isShootingProducts { shopLook = newValue } else { look = newValue } }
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
        static let product = "product.style"
        static let shopLook = "product.look"
        static let usesTheAlbum = "product.usesTheAlbum"
        static let savesPlaces = "photo.savesPlaces"
        static let takesThree = "photo.takesThree"
        static let mirrorsSelfies = "photo.mirrorsSelfies"
        static let isFlashOff = "camera.isFlashOff"
        static let showsDebug = "camera.showsDebug"
        static let hasLinedUp = "guide.hasLinedUp"
        static let hasSwipedLooks = "guide.hasSwipedLooks"
        static let lessons = "guide.lessons"
        static let namedLook = "photo.namedLook"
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
        if let look = FilmLook.all.first(where: { $0.id == defaults.string(forKey: Key.shopLook) }) {
            preferences.shopLook = look
        }
        preferences.usesTheAlbum = defaults.bool(forKey: Key.usesTheAlbum)
        if let data = defaults.data(forKey: Key.product),
            let product = try? JSONDecoder().decode(ProductStyle.self, from: data)
        {
            preferences.product = product
        }
        preferences.savesPlaces = defaults.bool(forKey: Key.savesPlaces)
        preferences.takesThree = defaults.bool(forKey: Key.takesThree)
        preferences.mirrorsSelfies = defaults.bool(forKey: Key.mirrorsSelfies)
        preferences.isFlashOff = defaults.bool(forKey: Key.isFlashOff)
        preferences.showsDebug = defaults.bool(forKey: Key.showsDebug)
        preferences.hasLinedUp = defaults.bool(forKey: Key.hasLinedUp)
        preferences.hasSwipedLooks = defaults.bool(forKey: Key.hasSwipedLooks)
        if let data = defaults.data(forKey: Key.lessons),
            let lessons = try? JSONDecoder().decode(Lessons.self, from: data)
        {
            preferences.lessons = lessons
        }
        if let data = defaults.data(forKey: Key.namedLook) {
            preferences.namedLook = try? JSONDecoder().decode(CameraPreferences.NamedLook.self, from: data)
        }
        return preferences
    }

    public func save(_ preferences: CameraPreferences) {
        defaults.set(preferences.grid.rawValue, forKey: Key.grid)
        defaults.set(preferences.showsGuidance, forKey: Key.showsGuidance)
        defaults.set(preferences.showsLevel, forKey: Key.showsLevel)
        defaults.set(preferences.look.id, forKey: Key.look)
        defaults.set(preferences.border.rawValue, forKey: Key.border)
        defaults.set(preferences.stamp.rawValue, forKey: Key.stamp)
        defaults.set(preferences.shopLook.id, forKey: Key.shopLook)
        defaults.set(preferences.usesTheAlbum, forKey: Key.usesTheAlbum)
        defaults.set(try? JSONEncoder().encode(preferences.product), forKey: Key.product)
        defaults.set(preferences.savesPlaces, forKey: Key.savesPlaces)
        defaults.set(preferences.takesThree, forKey: Key.takesThree)
        defaults.set(preferences.mirrorsSelfies, forKey: Key.mirrorsSelfies)
        defaults.set(preferences.isFlashOff, forKey: Key.isFlashOff)
        defaults.set(preferences.showsDebug, forKey: Key.showsDebug)
        defaults.set(preferences.hasLinedUp, forKey: Key.hasLinedUp)
        defaults.set(preferences.hasSwipedLooks, forKey: Key.hasSwipedLooks)
        defaults.set(try? JSONEncoder().encode(preferences.lessons), forKey: Key.lessons)
        defaults.set(preferences.namedLook.flatMap { try? JSONEncoder().encode($0) }, forKey: Key.namedLook)
    }
}
