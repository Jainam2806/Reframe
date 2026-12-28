import Foundation

/// Guides to a photo of a view, without anybody in it.
///
/// It asks for one thing at most: a peak that is cut off, or the half of the picture that is worth more. Otherwise a
/// view that is straight is right as it is, and the light says so.
struct ViewGuide: Sendable {
    /// What would make this view better.
    private enum Goal: Hashable {
        /// More to see above the horizon, or below it.
        case sky, ground
        /// A mountain goes on above the picture.
        case top
        /// Most of the picture is plain sky.
        case lessSky
    }

    /// What was seen last. Far things move with the phone alone, so between two looks its tilt says where they are now.
    private struct Sight {
        var time: Double
        var elevation: Double
        /// Measured from where a horizon has to be.
        var row: Double?
        var top: Double?
        var zoom: Double
    }

    /// Seconds a look counts. There are two in a second.
    private static let lasting = 1.6
    /// Seconds after which somebody who does not follow has decided.
    private static let patience = 8.0
    /// Seconds before the same thing is asked again.
    private static let memory = 30.0
    /// Seconds after somebody left the picture. They may come back.
    static let afterSomebody = 3.0
    /// Further up or down than this, in degrees, it is a ceiling or a table.
    private static let steepest = 40.0
    private static let halves = 0.42...0.58
    private static let mostSky = 0.68
    /// Degrees up or down that the light survives without another look.
    private static let swing = 4.0
    private static let leastRoomAbove = 0.06

    private var sight: Sight?
    private var candidate: Goal?
    /// How many looks in a row wanted the same.
    private var agreed = 0
    private var goal: (goal: Goal, since: Double)?
    private var done: [Goal: Double] = [:]
    private var outdoors: (isTrue: Bool, time: Double)?
    /// When something reached from side to side, with room above it.
    private var wideSeen = -Double.infinity
    private var calmSince: Double?
    private var isAligned = false

    /// People who are too small or too many to be what the photo is about.
    private var somebodySeen: Double?

    func sawSomebody(at time: Double) -> Bool { somebodySeen.map { time - $0 < 2 } ?? false }

    /// Something in front of a horizon is where it is. Nobody can zoom in on the sun.
    func hasHorizon(at time: Double) -> Bool {
        sight.map { $0.row != nil && $0.top == nil && time - $0.time <= Self.lasting } ?? false
    }

    private static func horizon(_ elevation: Double, in scene: SceneReading) -> Double {
        HorizonLine.row(elevation: elevation, zoom: scene.zoom, pictureRatio: scene.pictureRatio)
    }

    /// Call with every reading, also while something else has the guidance.
    mutating func note(_ scene: SceneReading, elevation: Double?) {
        if !scene.bodies.isEmpty || !scene.faces.isEmpty { somebodySeen = scene.time }
        if let isOutdoors = scene.isOutdoors { outdoors = (isOutdoors, scene.time) }
        if let sight, scene.time - sight.time > Self.lasting || sight.zoom != scene.zoom || scene.time < sight.time {
            forget()
        }
        // A bus or a hedge is as wide, but not as high in the picture.
        if scene.objects.contains(where: {
            $0.confidence >= 0.5 && $0.box.width > 0.72 && (0.1...0.42).contains($0.box.y)
        }) {
            wideSeen = scene.time
        }
        guard scene.side == .back, let elevation, abs(elevation) <= Self.steepest else { return forget() }
        guard let look = look(at: scene, elevation: elevation) else { return }
        sight = look.sight
        agreed = look.wish == candidate ? agreed + 1 : 1
        candidate = look.wish
        // Two looks, because one can be wrong.
        guard agreed >= 2 else { return }
        if let wish = look.wish {
            guard goal == nil else { return }
            // Whoever heard it and stays where they are has decided, however long they stay.
            if let last = done[wish], scene.time - last <= Self.memory {
                done[wish] = scene.time
                return
            }
            goal = (wish, scene.time)
        }
    }

    /// The picture is covered. What was asked already is not asked again.
    mutating func cover() { forget() }

    private mutating func forget() {
        sight = nil
        candidate = nil
        agreed = 0
        goal = nil
        calmSince = nil
        isAligned = false
    }

    private func look(at scene: SceneReading, elevation: Double) -> (sight: Sight, wish: Goal?)? {
        guard let lines = scene.horizons else { return nil }
        let horizon = Self.horizon(elevation, in: scene)
        var sight = Sight(time: scene.time, elevation: elevation, zoom: scene.zoom)
        let isOutdoors = outdoors.flatMap { scene.time - $0.time < 6 ? $0.isTrue : nil }
        // Without an answer the horizon counts all the same, because it has to be at the right height.
        if isOutdoors != false, let line = HorizonWatch.match(lines, in: scene, elevation: elevation) {
            sight.row = line.row - horizon
            if let skyline = scene.skyline, line.row > Self.mostSky, !skyline.isBacklit { return (sight, .lessSky) }
            guard Self.halves.contains(line.row), !line.isMirrored else { return (sight, nil) }
            return (sight, line.richer.map { $0 == .sky ? .sky : .ground })
        }
        // A ceiling above a wall looks the same.
        guard isOutdoors == true else { return nil }
        if let skyline = scene.skyline {
            sight.row = skyline.row - horizon
            sight.top = skyline.top - horizon
            if skyline.top < Self.leastRoomAbove / 2 { return (sight, .top) }
            // Less sky must not cost the peak.
            let isPlain = skyline.row > Self.mostSky && !skyline.isBacklit
            let roomLeft = skyline.top - (skyline.row - Self.row(of: .lessSky))
            return (sight, isPlain && roomLeft >= Self.leastRoomAbove ? .lessSky : nil)
        }
        // A range of mountains under a sky full of clouds.
        return scene.time - wideSeen < 1 ? (sight, nil) : nil
    }

    /// Where the horizon or the top is once the goal is reached.
    private static func row(of goal: Goal) -> Double {
        switch goal {
        case .sky: 0.61
        case .ground: 0.39
        case .top: leastRoomAbove
        case .lessSky: 0.54
        }
    }

    /// How far to go. Zero or less when it is done.
    private func way(to goal: Goal, elevation: Double, in scene: SceneReading) -> Double? {
        let horizon = Self.horizon(elevation, in: scene)
        guard let place = goal == .top ? sight?.top : sight?.row else { return nil }
        let way = Self.row(of: goal) - (place + horizon)
        if goal == .lessSky, let top = sight?.top { return min(-way, top + horizon - Self.leastRoomAbove) }
        return goal == .sky || goal == .top ? way : -way
    }

    /// - Returns: Nil when there is no view, or nothing that can be judged.
    mutating func guide(
        _ scene: SceneReading,
        elevation: Double?,
        isStraight: Bool,
        tuning: GuidanceEngine.Tuning
    ) -> GuidanceState? {
        guard let elevation, sight != nil else { return nil }
        var state = GuidanceState(side: scene.side)
        if let goal, let way = way(to: goal.goal, elevation: elevation, in: scene) {
            if way > 0, scene.time - goal.since < Self.patience {
                isAligned = false
                calmSince = nil
                let isUp = goal.goal == .sky || goal.goal == .top
                // It starts at the bar where moving begins to matter, so the ring is never empty and never closed.
                let amount = min(1, max(0.1, way / tuning.longMove))
                state.advice = .init(move: isUp ? .tiltUp : .tiltDown, amount: amount)
                state.reason = Self.reason(for: goal.goal)
                return state
            }
            done[goal.goal] = scene.time
            self.goal = nil
            candidate = nil
        }
        // One look that wants something is not enough to ask for it, but the light waits for the next one.
        let isUndecided = !isAligned && (agreed < 2 || candidate.map { done[$0] == nil } ?? false)
        // Somebody who swings the phone away looks at something else, and the next look says what.
        let isElsewhere = abs(elevation - (sight?.elevation ?? elevation)) > Self.swing
        guard isStraight, !isUndecided, !isElsewhere else {
            isAligned = false
            calmSince = nil
            return state
        }
        let since = calmSince ?? scene.time
        calmSince = since
        isAligned = scene.time - since >= tuning.settle - 1e-6
        state.isAligned = isAligned
        state.isHolding = !isAligned
        return state
    }

    private static func reason(for goal: Goal) -> Reason {
        switch goal {
        case .sky: .moreInTheSky
        case .ground: .moreOnTheGround
        case .top: .topIsCutOff
        case .lessSky: .muchSky
        }
    }
}
