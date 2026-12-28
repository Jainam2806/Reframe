import Foundation
import ReframeCore

/// Keeps how the picture looked when the advice began, to show it next to the photo that came out of it.
@MainActor
final class StartKeeper {
    private struct Start {
        let time: ContinuousClock.Instant
        let picture: Task<Data?, Never>
        /// A photo shows it already. The next advice is the start of another one.
        var isUsed = false
    }

    private let scene: any SceneSource
    private var start: Start?

    /// After longer than this, it was another place or another idea.
    private static let memory = Duration.seconds(90)
    /// Somebody who was nearly there already has nothing to compare.
    private static let shortest = Duration.seconds(1)

    init(scene: any SceneSource) { self.scene = scene }

    func note(_ state: GuidanceState) {
        guard state.advice != nil, start?.isUsed ?? true else { return }
        start = Start(time: .now, picture: Task { [scene] in await scene.picture() })
    }

    func forget() { start = nil }

    /// - Parameter isAligned: Whether the photo is what the advice was about. Otherwise it proves nothing.
    /// - Returns: The picture from before, small. Nil without a way from there to here.
    func take(isAligned: Bool, at time: ContinuousClock.Instant = .now) -> Task<Data?, Never>? {
        guard isAligned, let start, !start.isUsed else { return nil }
        self.start?.isUsed = true
        return (Self.shortest...Self.memory).contains(start.time.duration(to: time)) ? start.picture : nil
    }
}
