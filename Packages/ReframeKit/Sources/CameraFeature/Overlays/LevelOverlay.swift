import ReframeCore
import SwiftUI

/// A short line that stays level with the world, and a bubble for shots straight down.
struct LevelOverlay: View {
    let reading: LevelReading?
    let isLevel: Bool
    let hold: DeviceHold

    @Environment(\.palette) private var palette
    /// True once the phone has been level for a moment. The line has done its work and leaves the picture.
    @State private var isDone = false

    /// A stronger tilt than this is meant, so the line gets out of the way.
    private static let widestTilt = 20.0

    var body: some View {
        ZStack {
            switch reading {
            case .horizon(let tilt) where abs(tilt) <= Self.widestTilt:
                horizon(tilt: tilt)
            case .flat(let offset):
                bubble(offset: offset)
            default:
                EmptyView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func horizon(tilt: Double) -> some View {
        ZStack {
            // Two fixed marks to line up with.
            HStack {
                mark
                Spacer()
                mark
            }
            .frame(width: 150)
            .rotationEffect(.degrees(hold.contentRotation))
            Capsule()
                .fill(isLevel ? .white : Color(palette.signal))
                .frame(width: 92, height: 2.5)
                .rotationEffect(.degrees(hold.contentRotation - (isLevel ? 0 : tilt)))
        }
        .shadow(color: .black.opacity(0.5), radius: 1.5)
        .opacity(isDone ? 0 : 1)
        .animation(.settle, value: isDone)
        .task(id: isLevel) {
            isDone = false
            guard isLevel else { return }
            try? await Task.sleep(for: .seconds(0.8))
            if !Task.isCancelled { isDone = true }
        }
        .animation(.linear(duration: 0.08), value: tilt)
        .animation(.respond, value: isLevel)
    }

    private var mark: some View {
        Capsule().fill(.white).frame(width: 18, height: 2.5)
    }

    private func bubble(offset: FramePoint) -> some View {
        let isFlat = abs(offset.x) < 0.02 && abs(offset.y) < 0.02
        return ZStack {
            Circle().stroke(.white, lineWidth: isFlat ? 5 : 2).frame(width: 44)
            Circle()
                .fill(.white)
                .frame(width: 14)
                .offset(x: offset.x * 140, y: offset.y * 140)
        }
        .shadow(color: .black.opacity(0.5), radius: 1.5)
        .animation(.linear(duration: 0.08), value: offset)
    }
}
