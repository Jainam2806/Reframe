import Foundation

/// What the guidance saw and what it said, so that a wrong word on a walk can be played again at a desk.
///
/// It holds boxes and numbers and never a picture, a face or a place. Nothing is written until somebody turns the
/// measurements on, and nothing leaves the phone unless that person shares it.
public struct GuidanceDiary: Sendable {
    public enum Event: Codable, Equatable, Sendable {
        case start(product: ProductStyle?, target: FramingTarget?)
        case look(SceneReading, isStraight: Bool, elevation: Double?)
        case choose(FramePoint, isAnything: Bool)
        case letGo, reset, pause, photo
        /// What was said about the last look. Only written when it changes.
        case said(String)
    }

    public let file: LineFile

    public init(file: LineFile) { self.file = file }

    func note(_ event: Event) {
        file.add {
            let encoder = JSONEncoder()
            encoder.outputFormatting = .sortedKeys
            return try? encoder.encode(event)
        }
    }

    public static func events(in text: String) -> [Event] {
        text.split(separator: "\n").compactMap { try? JSONDecoder().decode(Event.self, from: Data($0.utf8)) }
    }

    /// One look, what was said then and what is said now.
    public struct Line: Equatable, Sendable {
        public let time: Double
        public var then: String
        public let now: String
    }

    /// Plays a diary to the guidance as it is now.
    public static func replay(_ events: [Event]) -> [Line] {
        var engine = RecordedEngine()
        var lines: [Line] = []
        var said = ""
        for event in events {
            switch event {
            case .start(let product, let target): engine = RecordedEngine(product: product, target: target)
            case .look(let scene, let isStraight, let elevation):
                let state = engine.update(scene, isStraight: isStraight, elevation: elevation)
                lines.append(Line(time: scene.time, then: said, now: state.summary(isStraight: isStraight)))
            case .choose(let place, let isAnything): engine.choose(at: place, isAnything: isAnything)
            case .letGo: engine.letGo()
            case .reset: engine.reset()
            case .pause: engine.pause()
            case .photo: engine.photoTaken()
            case .said(let words):
                said = words
                if !lines.isEmpty { lines[lines.count - 1].then = words }
            }
        }
        return lines
    }
}

extension SceneReading {
    /// Four digits are finer than any detector, and make a long walk a small file.
    fileprivate var rounded: SceneReading {
        func short(_ box: FrameRect) -> FrameRect {
            FrameRect(x: box.x.short, y: box.y.short, width: box.width.short, height: box.height.short)
        }
        var scene = self
        scene.time = time.short
        scene.faces = faces.map(short)
        scene.bodies = bodies.map(short)
        scene.tracked = tracked.map(short)
        for index in objects.indices { scene.objects[index].box = short(objects[index].box) }
        return scene
    }
}

extension Double {
    fileprivate var short: Double { (self * 10_000).rounded() / 10_000 }
}

extension GuidanceState {
    /// The words on the screen, and the reason behind them.
    func summary(isStraight: Bool) -> String {
        let words = GuidanceWords.caption(for: self, isCrooked: !isStraight) ?? "nothing"
        return reason.map { "\(words) (\($0))" } ?? words
    }
}

/// The engine, with somebody who takes notes when asked to.
public struct RecordedEngine: Sendable {
    private var engine: GuidanceEngine
    private var said = ""
    /// Nil while nobody measures.
    public var diary: GuidanceDiary? {
        didSet {
            // Whoever reads it later knows nothing of what came before, so neither may the engine.
            if oldValue == nil, diary != nil { start(product: engine.product, target: engine.target) }
        }
    }

    public init(product: ProductStyle? = nil, target: FramingTarget? = nil) {
        engine = GuidanceEngine(product: product, target: target)
    }

    public var product: ProductStyle? { engine.product }
    public var target: FramingTarget? { engine.target }

    /// Starts over with other things to look for.
    public mutating func start(product: ProductStyle?, target: FramingTarget?) {
        engine = GuidanceEngine(product: product, target: target)
        said = ""
        diary?.note(.start(product: engine.product, target: engine.target))
    }

    public mutating func update(_ scene: SceneReading, isStraight: Bool, elevation: Double?) -> GuidanceState {
        guard let diary else { return engine.update(scene, isStraight: isStraight, elevation: elevation) }
        // The engine gets what is written down, digit for digit, or it would say something else the second time.
        let (scene, elevation) = (scene.rounded, elevation?.short)
        let state = engine.update(scene, isStraight: isStraight, elevation: elevation)
        diary.note(.look(scene, isStraight: isStraight, elevation: elevation))
        let summary = state.summary(isStraight: isStraight)
        if summary != said {
            said = summary
            diary.note(.said(summary))
        }
        return state
    }

    public mutating func choose(at place: FramePoint, isAnything: Bool) {
        diary?.note(.choose(place, isAnything: isAnything))
        engine.choose(at: place, isAnything: isAnything)
    }

    public mutating func letGo() {
        diary?.note(.letGo)
        engine.letGo()
    }

    public mutating func reset() {
        diary?.note(.reset)
        engine.reset()
    }

    public mutating func pause() {
        diary?.note(.pause)
        engine.pause()
    }

    public mutating func photoTaken() {
        diary?.note(.photo)
        engine.photoTaken()
    }

    public mutating func takeOrder() -> TrackingOrder? { engine.takeOrder() }
}
