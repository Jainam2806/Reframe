import UIKit

/// Asks the system for a little more time when the person leaves the app in the middle of something.
@MainActor
final class BackgroundTime {
    private var identifier = UIBackgroundTaskIdentifier.invalid

    /// Starts, and returns what to call when the work is done.
    static func begin(_ name: String) -> @MainActor () -> Void {
        let time = BackgroundTime(for: name)
        return { time.end() }
    }

    private init(for name: String) {
        identifier = UIApplication.shared.beginBackgroundTask(withName: name) { [weak self] in
            // The system stops the whole app when this is not given back in time.
            MainActor.assumeIsolated { self?.end() }
        }
    }

    private func end() {
        guard identifier != .invalid else { return }
        UIApplication.shared.endBackgroundTask(identifier)
        identifier = .invalid
    }
}
