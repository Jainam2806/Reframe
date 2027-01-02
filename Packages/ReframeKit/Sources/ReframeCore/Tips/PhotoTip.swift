/// One thing about light or background that would make the photo better.
///
/// The words are written here and not by the language model, so a tip is always kind, short and true to one idea.
public enum PhotoTip: String, CaseIterable, Sendable {
    case lightBehind, hardSun, tooDark
    case busyBackground, growsFromHead, closeToBackground, emptyForeground
    case eyeLevel
    case nothing

    /// - Parameter side: On the front camera the person in the picture is the one who reads this.
    public func words(for side: CameraSide = .back) -> String {
        if side == .front {
            switch self {
            case .lightBehind: return "The light is behind you. Turn around, so it falls on your face."
            case .growsFromHead: return "Something grows out of your head. Take a step to the side."
            case .closeToBackground: return "Come away from the wall. A few steps give depth."
            case .eyeLevel: return "Hold the phone at eye level."
            default: break
            }
        }
        return switch self {
        case .lightBehind: "The light is behind them. Swap places, so it falls on the face."
        case .hardSun: "Hard sun makes deep shadows. Try the shade."
        case .tooDark: "It is dark here. Find more light, or hold very still."
        case .busyBackground: "The background is busy. Move until it gets calmer."
        case .growsFromHead: "Something grows out of the head. Take a step to the side."
        case .closeToBackground: "Ask them to come away from the wall. A few steps give depth."
        case .emptyForeground: "The front is empty. A path, a rock or a friend there gives depth."
        case .eyeLevel: "Go down to their eye level."
        case .nothing: "Light and background look good. Take it."
        }
    }

    public var symbol: String {
        switch self {
        case .lightBehind: "sun.horizon"
        case .hardSun: "sun.max"
        case .tooDark: "moon"
        case .busyBackground: "square.3.layers.3d"
        case .growsFromHead: "arrow.left.and.right"
        case .closeToBackground: "figure.walk.motion"
        case .emptyForeground: "mountain.2"
        case .eyeLevel: "arrow.down.to.line"
        case .nothing: "checkmark"
        }
    }
}

/// How bright the picture is, measured rather than guessed. A model that looks at a photo gets this wrong at times.
public struct LightFacts: Equatable, Sendable {
    /// The average of the whole picture, 0 to 1.
    public var overall: Double
    /// The average on faces, when there are any.
    public var face: Double?
    /// The average of everything else.
    public var around: Double

    public init(overall: Double, face: Double? = nil, around: Double) {
        self.overall = overall
        self.face = face
        self.around = around
    }

    /// - Parameter brightness: Row by row from the top left, 0 to 255.
    public init?(brightness: [UInt8], width: Int, height: Int, faces: [FrameRect]) {
        guard width > 0, height > 0, brightness.count == width * height else { return nil }
        var inside = (sum: 0.0, count: 0)
        var outside = (sum: 0.0, count: 0)
        for row in 0..<height {
            for column in 0..<width {
                let place = FramePoint(
                    x: (Double(column) + 0.5) / Double(width),
                    y: (Double(row) + 0.5) / Double(height)
                )
                let value = Double(brightness[row * width + column]) / 255
                if faces.contains(where: { $0.contains(place) }) {
                    inside = (inside.sum + value, inside.count + 1)
                } else {
                    outside = (outside.sum + value, outside.count + 1)
                }
            }
        }
        self.init(
            overall: (inside.sum + outside.sum) / Double(brightness.count),
            face: inside.count >= 4 ? inside.sum / Double(inside.count) : nil,
            around: outside.count >= 1 ? outside.sum / Double(outside.count) : 0
        )
    }

    /// Whether the measurements allow a tip. Only what is clearly wrong is ruled out.
    public func allows(_ tip: PhotoTip) -> Bool {
        switch tip {
        // The camera has already brightened a dark scene, so only a really bright one rules this out.
        case .tooDark: overall < 0.6
        case .hardSun: face != nil && overall > 0.25
        case .lightBehind: face.map { $0 < around * 0.9 } ?? false
        case .growsFromHead: face != nil
        default: true
        }
    }

    /// The camera brightens a dark place as much as it can. What is still darker than this has too little light, also
    /// to find anybody in it.
    public static let dark = 0.16

    /// A tip that needs no second opinion.
    ///
    /// A dark face in front of something bright is not one of them: in front of snow, dark skin in the best light
    /// measures the same as fair skin in the shade. Only looking at the picture can tell them apart.
    public var certainTip: PhotoTip? { overall < Self.dark ? .tooDark : nil }

    /// The same facts in words, for the language model.
    public var words: String {
        func percent(_ value: Double) -> String { "\(Int((value * 100).rounded()))%" }
        let picture = "Measured brightness of the picture: \(percent(overall))."
        guard let face else { return picture + " No face was found." }
        return picture + " Brightness of the face: \(percent(face)), of everything around it: \(percent(around))."
    }
}

/// Looks at the picture and gives one tip, on the phone.
public protocol TipGiver: Sendable {
    /// False on phones without the language model, and while it is being downloaded.
    var isAvailable: Bool { get }
    /// Called when the camera is on, so that the first tip does not have to wait for the model to load.
    func prepare() async
    /// Nil when no tip came to mind in time.
    func tip(for hold: DeviceHold) async -> PhotoTip?
}
