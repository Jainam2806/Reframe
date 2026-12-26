import Foundation
import Observation
import ReframeCore

/// The button that asks for a tip, and the tip itself.
@MainActor
@Observable
public final class TipModel {
    public enum State: Equatable, Sendable {
        case idle
        case thinking
        case shown(PhotoTip, CameraSide)
        /// The model gave no answer in time.
        case none
    }

    public private(set) var state = State.idle
    public private(set) var isAvailable = false

    private let giver: (any TipGiver)?
    private let stay: Duration
    /// False while VoiceOver is on.
    @ObservationIgnored var goesAway = true
    private var hasPrepared = false
    @ObservationIgnored private var work: Task<Void, Never>?

    /// - Parameter stay: How long a tip can be read before it goes away by itself.
    public init(giver: (any TipGiver)? = nil, stay: Duration = .seconds(7)) {
        self.giver = giver
        self.stay = stay
        isAvailable = giver?.isAvailable ?? false
    }

    /// The language model can arrive or go away while the app is open.
    func refresh() {
        let isAvailable = giver?.isAvailable ?? false
        if isAvailable != self.isAvailable { self.isAvailable = isAvailable }
    }

    /// Gets the model ready once, a moment after the camera is on so the two do not start together.
    func prepare(after delay: Duration = .seconds(2)) async {
        refresh()
        guard isAvailable, !hasPrepared, let giver else { return }
        try? await Task.sleep(for: delay)
        guard !Task.isCancelled else { return }
        hasPrepared = true
        await giver.prepare()
    }

    /// Asks for a tip, or puts away the one that is shown.
    @discardableResult
    func ask(hold: DeviceHold, side: CameraSide = .back) -> Task<Void, Never>? {
        guard let giver, state == .idle else {
            dismiss()
            return nil
        }
        state = .thinking
        let work = Task {
            let tip = await giver.tip(for: hold)
            guard !Task.isCancelled else { return }
            state = tip.map { .shown($0, side) } ?? .none
            // Someone who listens needs their own time.
            guard goesAway else { return }
            try? await Task.sleep(for: stay)
            if !Task.isCancelled { state = .idle }
        }
        self.work = work
        return work
    }

    func dismiss() {
        guard state != .idle else { return }
        work?.cancel()
        work = nil
        state = .idle
    }
}
