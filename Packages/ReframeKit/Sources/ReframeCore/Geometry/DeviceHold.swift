import Foundation

/// How the phone is held. The screen layout stays in portrait, so guidance has to turn by itself.
public enum DeviceHold: String, Codable, Equatable, Sendable, CaseIterable {
    case portrait
    /// Turned a quarter to the left, so the top of the phone points left.
    case landscapeLeft
    /// Turned a quarter to the right, so the top of the phone points right.
    case landscapeRight
    case upsideDown

    public var isLandscape: Bool { self == .landscapeLeft || self == .landscapeRight }

    /// Clockwise degrees that make something on the portrait screen look upright to the person.
    public var contentRotation: Double {
        switch self {
        case .portrait: 0
        case .landscapeLeft: 90
        case .landscapeRight: -90
        case .upsideDown: 180
        }
    }

    /// How far a finger that moved across the portrait screen went down and to the right for the person.
    public func movement(across: Double, down: Double) -> (across: Double, down: Double) {
        switch self {
        case .portrait: (across, down)
        case .landscapeLeft: (down, -across)
        case .landscapeRight: (-down, across)
        case .upsideDown: (-across, -down)
        }
    }

    /// Which way a swipe turns the page: 1 to the next photo, -1 back, 0 when it was no swipe.
    /// - Parameters: Where the finger went on the portrait screen, in points.
    public func pages(across: Double, down: Double) -> Int {
        let seen = movement(across: across, down: down)
        guard abs(seen.across) > 50, abs(seen.across) > abs(seen.down) * 1.5 else { return 0 }
        return seen.across < 0 ? 1 : -1
    }

    /// Moves a point from the picture as the person sees it to the portrait screen.
    public func toScreen(_ point: FramePoint) -> FramePoint {
        switch self {
        case .portrait: point
        case .landscapeLeft: FramePoint(x: 1 - point.y, y: point.x)
        case .landscapeRight: FramePoint(x: point.y, y: 1 - point.x)
        case .upsideDown: FramePoint(x: 1 - point.x, y: 1 - point.y)
        }
    }

    /// The same for a box.
    public func toScreen(_ rect: FrameRect) -> FrameRect {
        let first = toScreen(FramePoint(x: rect.x, y: rect.y))
        let second = toScreen(FramePoint(x: rect.maxX, y: rect.maxY))
        return FrameRect(
            x: min(first.x, second.x),
            y: min(first.y, second.y),
            width: abs(first.x - second.x),
            height: abs(first.y - second.y)
        )
    }

    /// Moves a point from the portrait screen to the picture as the person sees it.
    public func fromScreen(_ point: FramePoint) -> FramePoint {
        switch self {
        case .portrait: point
        case .landscapeLeft: FramePoint(x: point.y, y: 1 - point.x)
        case .landscapeRight: FramePoint(x: 1 - point.y, y: point.x)
        case .upsideDown: FramePoint(x: 1 - point.x, y: 1 - point.y)
        }
    }
}

/// The pull of gravity along the phone's axes, in g: x to the right edge, y to the top edge, z out of the screen.
public struct Gravity: Equatable, Sendable {
    public var x: Double
    public var y: Double
    public var z: Double

    public init(x: Double, y: Double, z: Double) {
        self.x = x
        self.y = y
        self.z = z
    }

    /// How far up the camera on the back points, in degrees. Straight down is -90.
    public var elevation: Double { asin(min(1, max(-1, z))) * 180 / .pi }
}
