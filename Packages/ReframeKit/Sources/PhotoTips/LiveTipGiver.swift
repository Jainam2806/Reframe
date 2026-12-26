import CaptureKit
import CoreVideo
import Foundation
import FoundationModels
import ReframeCore
import SceneAnalysis

/// Asks Apple's language model on the phone about one camera frame. Nothing is sent anywhere.
public struct LiveTipGiver: TipGiver {
    private let camera: CameraSession
    private let telemetry: Telemetry
    private static let patience = Duration.seconds(10)

    public init(camera: CameraSession, telemetry: Telemetry = Telemetry()) {
        self.camera = camera
        self.telemetry = telemetry
    }

    public var isAvailable: Bool { SystemLanguageModel.default.isAvailable }

    public func prepare() async {
        LanguageModelSession(instructions: Self.instructions).prewarm()
    }

    /// Gives up after a while even when the model does not stop when told to, which a task group would wait for.
    public func tip(for hold: DeviceHold) async -> PhotoTip? {
        let (answers, answer) = AsyncStream<PhotoTip?>.makeStream()
        let work = Task {
            answer.yield(await think(hold: hold))
            answer.finish()
        }
        let clock = Task {
            try? await Task.sleep(for: Self.patience)
            answer.finish()
        }
        defer {
            work.cancel()
            clock.cancel()
        }
        for await tip in answers { return tip }
        telemetry.log("tip: none in time")
        return nil
    }

    private func think(hold: DeviceHold) async -> PhotoTip? {
        guard let frame = await nextFrame() else { return nil }
        let start = ContinuousClock.now
        let orientation = frame.orientation(for: hold)
        let facts = await SceneAnalyzer().light(in: frame.pixels, orientation: orientation)
        // What can be measured needs no model, and is right more often.
        // A picture that somebody made darker on purpose measures dark as well.
        if frame.brightness >= 0, let certain = facts?.certainTip { return certain }
        do {
            let session = LanguageModelSession(instructions: Self.instructions)
            let answer = try await session.respond(
                generating: Judgement.self,
                options: GenerationOptions(samplingMode: .greedy, maximumResponseTokens: 120)
            ) {
                Self.question(facts: facts, side: frame.side)
                Attachment(frame.pixels, orientation: orientation)
            }
            let choice = answer.content.tip.rawValue
            telemetry.log("tip: \(choice) after \(ContinuousClock.now - start)")
            guard let tip = PhotoTip(rawValue: choice), facts?.allows(tip) != false else { return nil }
            return tip
        } catch {
            telemetry.log("tip: failed after \(ContinuousClock.now - start), \(type(of: error))")
            return nil
        }
    }

    private static func question(facts: LightFacts?, side: CameraSide) -> String {
        let kind = side == .front ? "This is a selfie. " : ""
        return "\(kind)Judge the light and the background of this photo before it is taken. \(facts?.words ?? "")"
    }

    private func nextFrame() async -> VideoFrame? {
        for await frame in camera.frames(for: .tip) { return frame }
        return nil
    }

    private static let instructions = """
        You help people take better photos of friends and places with a phone. You see the photo before it is taken. \
        Choose the one change that would help most. Only choose a change when you clearly see the problem. \
        When light and background are fine, choose nothing. \
        A face can be darker than a bright background because of skin tone, so choose lightBehind only when you \
        see that the light comes from behind. A silhouette against a sunset is a choice, and nothing to fix.
        lightBehind: the light comes from behind the person and the face is dark.
        hardSun: hard sunlight with deep shadows on a face.
        tooDark: too little light for a sharp photo.
        busyBackground: many things behind the subject take attention away from it.
        growsFromHead: a pole, tree or line seems to come out of someone's head.
        closeToBackground: the person stands right in front of a wall.
        emptyForeground: a wide view of a place without people, and the lower third is empty.
        eyeLevel: a child or an animal seen from high above.
        nothing: light and background are fine.
        """
}

/// What the model fills in. Looking at light and background first makes the choice at the end better.
@Generable
struct Judgement {
    @Guide(description: "The light, in at most five words")
    var light: String
    @Guide(description: "The background, in at most five words")
    var background: String
    @Guide(description: "The one change that would help most")
    var tip: Choice

    @Generable
    enum Choice: String {
        case lightBehind, hardSun, tooDark
        case busyBackground, growsFromHead, closeToBackground, emptyForeground
        case eyeLevel
        case nothing
    }
}
