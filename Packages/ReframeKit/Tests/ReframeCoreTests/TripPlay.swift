@testable import ReframeCore

/// A person in shares of the picture. Bodies are cut at its edges, like a detector does.
struct Friend {
    var body: FrameRect
    var face: FrameRect

    init(x: Double, top: Double, height: Double, isLandscape: Bool = false) {
        let ratio = isLandscape ? 0.75 : 4.0 / 3
        let face = height / 7.5
        self.face = FrameRect(
            x: x - face * ratio * 0.4,
            y: top + face * 0.3,
            width: face * ratio * 0.8,
            height: face
        )
        body = FrameRect(x: x - height * ratio * 0.14, y: top, width: height * ratio * 0.28, height: height)
    }

    mutating func follow(_ move: Move) {
        let step = 0.01
        func moved(_ box: FrameRect) -> FrameRect {
            var box = box
            switch move {
            case .turnLeft: box.x += step
            case .turnRight: box.x -= step
            case .tiltUp: box.y += step
            case .tiltDown: box.y -= step
            case .comeCloser, .zoomIn: box = box.zoomed(by: 1 + step)
            case .stepBack, .zoomOut: box = box.zoomed(by: 1 / (1 + step))
            case .turnSideways, .turnUpright: break
            }
            return box
        }
        body = moved(body)
        face = moved(face)
    }

    var isWhole: Bool { body.x >= 0 && body.maxX <= 1 }
}

struct Walk {
    var moves: [Move] = []
    var states: [GuidanceState] = []
    var friends: [Friend]
    var isAligned: Bool { states.last?.isAligned == true }
    /// Whether the shutter was ever lit while somebody was cut off.
    var wasLitTooEarly = false
}

extension Play {
    /// Somebody who does what the guidance says, until the time is over.
    static func walk(
        _ friends: [Friend],
        side: CameraSide = .back,
        hold: DeviceHold = .portrait,
        objects: [Subject] = [],
        seconds: Double = 25
    ) -> Walk {
        var engine = GuidanceEngine()
        var random = SeededRandom(seed: 5)
        var walk = Walk(friends: friends)
        for index in 0..<Int(seconds * 12) {
            let seen = walk.friends.filter { $0.body.maxX > 0.03 && $0.body.x < 0.97 }
            let state = engine.update(
                SceneReading(
                    time: Double(index) / 12,
                    side: side,
                    faces: seen.map(\.face).filter { $0.x > 0 && $0.maxX < 1 },
                    bodies: seen.map { Play.shaken($0.body, by: 0.003, &random) },
                    objects: objects,
                    hold: hold
                )
            )
            walk.states.append(state)
            if state.isAligned, !walk.friends.allSatisfy(\.isWhole) { walk.wasLitTooEarly = true }
            guard let move = state.advice?.move else { continue }
            if walk.moves.last != move { walk.moves.append(move) }
            for friend in walk.friends.indices { walk.friends[friend].follow(move) }
        }
        return walk
    }
}
