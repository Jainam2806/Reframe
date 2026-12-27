import Observation
import ReframeCore

/// What the Action button, Siri or a shortcut asked for. It waits here until the camera can show it.
@MainActor
@Observable
public final class QuickOpen {
    /// Goes up with every ask, so asking for the same camera twice counts twice.
    public private(set) var asks = 0
    @ObservationIgnored private var side: CameraSide?
    @ObservationIgnored private var askedAt = ContinuousClock.now

    /// Long enough to allow the camera first. After that nobody remembers what they pressed.
    private static let patience = Duration.seconds(30)

    public init() {}

    public func ask(for side: CameraSide) {
        self.side = side
        askedAt = .now
        asks += 1
    }

    func wish(at time: ContinuousClock.Instant = .now) -> CameraSide? {
        askedAt.duration(to: time) < Self.patience ? side : nil
    }

    /// An ask is answered once. Whoever turns the camera around afterwards keeps it that way.
    func fulfil() { side = nil }
}

extension ShootingModel {
    /// Shows the live picture of the camera that was asked for. Call while the camera runs.
    func answer(_ quickOpen: QuickOpen) async {
        guard quickOpen.wish() != nil else { return }
        // Open photos and settings close at once.
        quickOpens += 1
        while isSwitching {
            try? await Task.sleep(for: .milliseconds(20))
            guard !Task.isCancelled else { return }
        }
        // Somebody may have asked for something else meanwhile, or it is done already.
        guard let side = quickOpen.wish() else { return }
        if abilities.side != side { await switchSide() }
        // When the camera could not turn around, the next start tries again.
        if abilities.side == side { quickOpen.fulfil() }
    }
}
