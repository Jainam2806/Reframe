import Dispatch
import Foundation
import Synchronization

/// A text file that grows line by line, so that it is still there when the app is not. The last few are kept.
public final class LineFile: Sendable {
    private struct State {
        var handle: FileHandle?
        var url: URL?
        var size = 0
        var isFull = false
    }

    private let folder: URL
    private let name: String
    private let mostBytes: Int
    private let header: String
    private let queue = DispatchQueue(label: "reframe.lines", qos: .utility)
    private let state = Mutex(State())

    /// Iphones end apps all the time, and each time begins a new file.
    private static let kept = 8

    /// - Parameters:
    ///   - header: The first line.
    ///   - mostBytes: For all of them together. When one alone gets there it ends, because its beginning is worth more.
    public init(folder: URL, name: String, header: String = "", mostBytes: Int = 2_000_000) {
        self.folder = folder
        self.name = name
        self.header = header
        self.mostBytes = mostBytes
    }

    /// - Parameter line: Made later and not on the caller's time.
    public func add(_ line: @escaping @Sendable () -> Data?) {
        queue.async { [self] in
            guard !state.withLock(\.isFull), let data = line() else { return }
            state.withLock { state in
                if state.handle == nil { open(&state) }
                // It ends here for good. A small line that still fits would stand next to the wrong one.
                state.isFull = state.size + data.count >= mostBytes
                guard !state.isFull else { return }
                state.size += data.count + 1
                try? state.handle?.write(contentsOf: data + Data("\n".utf8))
            }
        }
    }

    /// The newest first. The first one can still grow.
    public var files: [URL] {
        let all = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        return (all ?? []).filter { $0.lastPathComponent.hasPrefix("\(name) ") }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    /// The one that is being written, if there is one.
    public var current: URL? { state.withLock(\.url) }

    public func deleteAll() {
        queue.async { [self] in
            state.withLock { $0 = State() }
            for file in files { try? FileManager.default.removeItem(at: file) }
        }
    }

    /// Everything that was added so far is in the file afterwards.
    func finish() { queue.sync {} }

    private func open(_ state: inout State) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        makeRoom()
        let format = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
        let date = Date.now.formatted(format).replacingOccurrences(of: ":", with: ".")
        let url = folder.appending(path: "\(name) \(date).txt", directoryHint: .notDirectory)
        try? Data((header + "\n").utf8).write(to: url)
        state.handle = try? FileHandle(forWritingTo: url)
        _ = try? state.handle?.seekToEnd()
        state.url = url
    }

    private func makeRoom() {
        var room = mostBytes
        for (index, file) in files.enumerated() {
            room -= (try? file.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
            if index >= Self.kept - 1 || room < 0 { try? FileManager.default.removeItem(at: file) }
        }
    }
}
