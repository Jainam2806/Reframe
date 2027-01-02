public enum CameraSide: String, Codable, Hashable, Sendable {
    case back, front
}

public enum FlashSetting: String, CaseIterable, Sendable {
    case auto, off, on

    /// Off comes first. People look for it in a dark restaurant, and must not flash the table on the way there.
    public var next: FlashSetting {
        switch self {
        case .auto: .off
        case .off: .on
        case .on: .auto
        }
    }
}

/// What the camera in use can do.
public struct CameraAbilities: Equatable, Sendable {
    public var side: CameraSide
    public var stops: [LensStop]
    public var hasFlash: Bool
    /// The device zoom factor that is 1x to the person.
    public var mainLensFactor: Double
    /// The furthest zoom that still looks good, as a device factor.
    public var maximumFactor: Double

    public init(
        side: CameraSide = .back,
        stops: [LensStop] = [],
        hasFlash: Bool = false,
        mainLensFactor: Double = 1,
        maximumFactor: Double = 1
    ) {
        self.side = side
        self.stops = stops
        self.hasFlash = hasFlash
        self.mainLensFactor = mainLensFactor
        self.maximumFactor = maximumFactor
    }
}

/// One finished shot, as a file ready to be saved.
public struct CapturedPhoto: Equatable, Sendable {
    public var file: PhotoFile
    /// A small picture to show at once.
    public var thumbnail: PhotoFile?

    public init(file: PhotoFile, thumbnail: PhotoFile? = nil) {
        self.file = file
        self.thumbnail = thumbnail
    }
}

public enum CaptureError: Error, Equatable, Sendable {
    case notReady
    case failed
}

/// What somebody did with the Camera Control on the side of the iPhone. The camera has followed already.
public enum DialChange: Equatable, Sendable {
    case zoom(factor: Double)
    case brightness(stops: Double)
    case look(index: Int)
    /// The system shows its own large control over the picture, and wants the rest of the screen to be calm.
    case isOpen(Bool)
}

/// A camera that takes photos and can be aimed and zoomed.
public protocol PhotoCamera: CameraService {
    /// What the Camera Control changes. Meant for one listener.
    var dial: AsyncStream<DialChange> { get }
    /// Puts the looks on the Camera Control, or moves it to the one that was picked on the screen.
    func offerLooks(_ names: [String], selected: Int) async
    func enableDial(_ isOn: Bool) async
    /// Somebody still changes the light with the Camera Control, so a tapped focus has to stay a little longer.
    func waitWithFocus() async
    func abilities() async -> CameraAbilities
    /// Puts the other camera to work and says what it can do.
    func switchSide() async throws(CameraError) -> CameraAbilities
    func zoom(toFactor factor: Double, smoothly: Bool) async
    /// Focuses and sets the brightness for a place on the portrait screen, or goes back to automatic for nil.
    func focus(at point: FramePoint?, locked: Bool) async
    /// Makes the picture brighter above 0 and darker below, in stops. Focusing starts over at 0.
    func brighten(by stops: Double) async
    /// Photos with a look are finished right away, so the camera has to deliver the whole photo at once. Call it again
    /// when Photos was allowed, because that decides what is possible.
    func prepareToFinishPhotos(_ isOn: Bool) async
    /// - Parameters:
    ///   - whole: The same as `prepareToFinishPhotos`, for a look that was changed just before the press.
    ///   - mirrored: Saves a selfie as the screen shows it. Only the front camera listens to it.
    func takePhoto(flash: FlashSetting, whole: Bool, mirrored: Bool) async throws(CaptureError) -> CapturedPhoto
    /// One short, soft flash of the light, so people in front of the phone see that it counts.
    func signal() async
}

/// How far a finger has to move to change the brightness.
public enum BrightnessDrag {
    /// More than this ruins a photo instead of saving it.
    public static let limits = -2.0...2.0
    /// The share of the picture's height for one stop.
    private static let reach = 0.18

    /// - Parameter share: How far the finger moved down, as a share of the picture's height.
    public static func stops(from start: Double, movedDown share: Double) -> Double {
        let wanted = start - share / reach
        // Back at the middle, it holds on for a moment, because that is hard to hit.
        let caught = abs(wanted) < 0.12 ? 0 : wanted
        return min(max(caught, limits.lowerBound), limits.upperBound)
    }
}

/// Turns places on the portrait screen into places on the sensor.
public enum SensorMap {
    /// - Parameters:
    ///   - angle: How far the sensor's picture is turned clockwise for the screen. Most sensors lie on their side,
    ///     which makes it 90. Some front cameras stand upright, which makes it 0.
    ///   - isMirrored: The front picture is shown as in a mirror.
    public static func sensorPoint(for screen: FramePoint, angle: Double, isMirrored: Bool) -> FramePoint {
        let seen = isMirrored ? FramePoint(x: 1 - screen.x, y: screen.y) : screen
        switch (Int((angle / 90).rounded()) % 4 + 4) % 4 {
        case 1: return FramePoint(x: seen.y, y: 1 - seen.x)
        case 2: return FramePoint(x: 1 - seen.x, y: 1 - seen.y)
        case 3: return FramePoint(x: 1 - seen.y, y: seen.x)
        default: return seen
        }
    }

    /// How far a frame still has to be turned when the system has turned it on its way already.
    ///
    /// Newer front sensors stand upright, and the system turns their frames so that older apps see what they know.
    public static func angleLeft(of angle: Double, afterTurning turned: Double) -> Double {
        let left = (angle - turned).truncatingRemainder(dividingBy: 360)
        return left < 0 ? left + 360 : left
    }

    /// Clockwise quarter turns that make a raw frame upright for the person, before any mirroring.
    public static func quarterTurns(angle: Double, hold: DeviceHold, isMirrored: Bool) -> Int {
        let degrees = isMirrored ? angle + hold.contentRotation : angle - hold.contentRotation
        return (Int((degrees / 90).rounded()) % 4 + 4) % 4
    }
}
