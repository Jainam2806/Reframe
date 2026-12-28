import Foundation
import Synchronization

/// Counts and times what the app does, for the debug screen. It never holds pictures or places, and stays on the phone
/// until somebody shares it.
public final class Telemetry: Sendable {
    public struct Snapshot: Equatable, Sendable {
        /// Camera frames a second.
        public var framesPerSecond = 0.0
        public var analysesPerSecond = 0.0
        /// Milliseconds for one analysis: the usual, and the slow end.
        public var analysisMedian = 0.0
        public var analysisSlow = 0.0
        /// Milliseconds from opening the app to the first live picture on the screen.
        public var firstPicture: Double?
        /// Milliseconds from the last press of the shutter to the moment it was taken.
        public var shutterLag: Double?
    }

    private struct State {
        var frames: [Double] = []
        var analyses: [(end: Double, duration: Double)] = []
        var lines: [String] = []
        var firstPicture: Double?
        var pressed: Double?
        var shutterLag: Double?
    }

    /// Statistics cover this many seconds.
    private static let window = 3.0
    /// Enough for a long session and still a small file.
    private static let mostLines = 2_000

    private let state = Mutex(State())
    private let start: Double
    private let clock: @Sendable () -> Double
    /// The same lines, for after a crash.
    private let file: LineFile?
    /// What the guidance saw, for somebody who measures.
    public let diary: GuidanceDiary?

    /// - Parameters:
    ///   - folder: Where to keep the lines for the next time. Nil to forget them.
    ///   - about: Which version writes them.
    ///   - clock: Seconds that only ever go up. Tests pass their own.
    public init(
        folder: URL? = nil,
        about: String = "",
        clock: @escaping @Sendable () -> Double = { ProcessInfo.processInfo.systemUptime }
    ) {
        // The pictures count the same seconds, so with this the lines of both files can be put side by side.
        let header = "\(about), \(Date.now.formatted(.iso8601)), opened at \(String(format: "%.2f", clock())) seconds"
        file = folder.map { LineFile(folder: $0, name: "log", header: header) }
        diary = folder.map {
            GuidanceDiary(file: LineFile(folder: $0, name: "guidance", header: header, mostBytes: 40_000_000))
        }
        self.clock = clock
        start = clock()
    }

    public func log(_ event: String) {
        let line = String(format: "%8.2f  %@", clock() - start, event)
        file?.add { Data(line.utf8) }
        state.withLock { state in
            state.lines.append(line)
            if state.lines.count > Self.mostLines { state.lines.removeFirst(Self.mostLines / 10) }
        }
    }

    public func frameArrived() {
        let now = clock()
        state.withLock { state in
            state.frames.append(now)
            state.frames.removeAll { now - $0 > Self.window }
        }
    }

    public func pictureAppeared() {
        let now = clock()
        let first = state.withLock { state -> Double? in
            guard state.firstPicture == nil else { return nil }
            state.firstPicture = (now - start) * 1_000
            return state.firstPicture
        }
        if let first { log("first picture after \(Int(first)) ms") }
    }

    public func shutterPressed() {
        let now = clock()
        state.withLock { $0.pressed = now }
    }

    public func photoTaken() {
        let now = clock()
        let lag = state.withLock { state -> Double? in
            guard let pressed = state.pressed else { return nil }
            state.pressed = nil
            state.shutterLag = (now - pressed) * 1_000
            return state.shutterLag
        }
        if let lag { log("photo taken \(Int(lag)) ms after the press") }
    }

    public func analysisFinished(after duration: Double) {
        let now = clock()
        state.withLock { state in
            state.analyses.append((now, duration))
            state.analyses.removeAll { now - $0.end > Self.window }
        }
    }

    public func snapshot() -> Snapshot {
        let now = clock()
        return state.withLock { state in
            let frames = state.frames.filter { now - $0 <= Self.window }
            let recent = state.analyses.filter { now - $0.end <= Self.window }
            let durations = recent.map { $0.duration * 1_000 }.sorted()
            var snapshot = Snapshot()
            let span = max(0.5, min(Self.window, now - start))
            snapshot.framesPerSecond = Double(frames.count) / span
            snapshot.analysesPerSecond = Double(recent.count) / span
            if !durations.isEmpty {
                snapshot.analysisMedian = durations[durations.count / 2]
                snapshot.analysisSlow = durations[min(durations.count - 1, durations.count * 95 / 100)]
            }
            snapshot.firstPicture = state.firstPicture
            snapshot.shutterLag = state.shutterLag
            return snapshot
        }
    }

    /// The whole log as text, oldest first, and then the ones from before. If the app broke, one of them says when.
    public func report(header: String) -> String {
        var lines = [header, ""] + state.withLock { $0.lines }
        if let file {
            for earlier in file.files where earlier != file.current {
                guard let text = try? String(contentsOf: earlier, encoding: .utf8) else { continue }
                lines += ["", "Before that:", text]
            }
        }
        return lines.joined(separator: "\n") + "\n"
    }
}
