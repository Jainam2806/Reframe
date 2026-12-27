import Observation
import ReframeCore

/// Knows where the phone is, while the person wants their photos on the map.
@MainActor
@Observable
final class PlaceModel {
    private(set) var here: PhotoPlace?
    /// Shown the next time the settings are open.
    var isRefused = false
    private let source: (any PlaceSource)?

    init(source: (any PlaceSource)?) { self.source = source }

    /// Goes on until the task is cancelled. Returns false when the phone may not tell.
    func follow() async -> Bool {
        defer { here = nil }
        guard let source else { return true }
        for await news in source.places() {
            switch news {
            case .here(let place): here = place
            case .lost: here = nil
            case .refused:
                isRefused = true
                return false
            }
        }
        return true
    }
}
