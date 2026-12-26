import Foundation

/// Calms a jittery value without making it lag when it really moves.
///
/// The 1€ filter by Casiez, Roussel and Vogel (CHI 2012): smooth hard while still, lightly while moving.
public struct OneEuroFilter: Sendable {
    /// Lower is calmer while still.
    public var minimumCutoff: Double
    /// Higher follows fast movement more closely.
    public var speedCoefficient: Double

    private struct Sample {
        var value: Double
        var speed: Double
        var time: Double
    }

    private var last: Sample?

    public init(minimumCutoff: Double = 1.2, speedCoefficient: Double = 4) {
        self.minimumCutoff = minimumCutoff
        self.speedCoefficient = speedCoefficient
    }

    public mutating func filter(_ value: Double, at time: Double) -> Double {
        guard let last else {
            self.last = Sample(value: value, speed: 0, time: time)
            return value
        }
        let step = time - last.time
        guard step > 0 else { return last.value }

        let speed = Self.blend((value - last.value) / step, last.speed, cutoff: 1, step: step)
        let cutoff = minimumCutoff + speedCoefficient * abs(speed)
        let smoothed = Self.blend(value, last.value, cutoff: cutoff, step: step)
        self.last = Sample(value: smoothed, speed: speed, time: time)
        return smoothed
    }

    public mutating func reset() { last = nil }

    private static func blend(_ new: Double, _ old: Double, cutoff: Double, step: Double) -> Double {
        let weight = 1 / (1 + 1 / (2 * .pi * cutoff * step))
        return old + weight * (new - old)
    }
}

/// Smooths the four edges of an area together.
struct RectFilter: Sendable {
    private var filters = Array(repeating: OneEuroFilter(), count: 4)

    mutating func filter(_ rect: FrameRect, at time: Double) -> FrameRect {
        let left = filters[0].filter(rect.x, at: time)
        let top = filters[1].filter(rect.y, at: time)
        let right = filters[2].filter(rect.maxX, at: time)
        let bottom = filters[3].filter(rect.maxY, at: time)
        return FrameRect(x: left, y: top, width: max(0, right - left), height: max(0, bottom - top))
    }

    mutating func reset() {
        for index in filters.indices { filters[index].reset() }
    }
}
