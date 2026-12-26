import ReframeCore
import SwiftUI

/// The better frame drawn over the picture, and light at the edge to move toward.
///
/// The edge light and the lit border are for the corner of the eye: they work while looking at the subject.
struct GuidanceOverlay: View {
    let state: GuidanceState
    let hold: DeviceHold
    /// The part of the picture that the photo keeps. The suggested frame is drawn for that part.
    var kept = FrameRect.full

    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        GeometryReader { space in
            ZStack {
                edgeLight(in: space.size)
                if let place = framePlace { betterFrame(at: place, in: space.size) }
                if let subject = state.subject {
                    if state.isChosen {
                        ChosenMark().rect(hold.toScreen(subject), in: space.size)
                    } else if !state.isAligned {
                        subjectMark(above: subject, in: space.size)
                    }
                }
            }
        }
        .animation(reduceMotion ? .none : .smooth(duration: 0.18), value: state)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// The better frame, and all that the photo keeps once it is there.
    private var framePlace: FrameRect? {
        state.isAligned ? hold.toScreen(kept) : state.frame.map { hold.toScreen(kept.inside($0)) }
    }

    /// One shape for both. It grows to the edge of the picture when everything is right, which says it without words:
    /// this picture is that frame now.
    private func betterFrame(at place: FrameRect, in size: CGSize) -> some View {
        LockFrame(isLocked: state.isAligned, isStrong: contrast == .increased)
            .frame(width: place.width * size.width, height: place.height * size.height)
            .position(x: place.centre.x * size.width, y: place.centre.y * size.height)
            .animation(reduceMotion ? .none : .smooth(duration: 0.25), value: state.isAligned)
            .transition(.opacity)
    }

    /// A small dot above the subject says "I mean this one".
    private func subjectMark(above subject: FrameRect, in size: CGSize) -> some View {
        let place = hold.toScreen(FramePoint(x: subject.centre.x, y: max(0.02, subject.y - 0.025)))
        return Circle()
            .fill(Color(palette.signal))
            .stroke(.black.opacity(Metrics.shade), lineWidth: 2)
            .frame(width: 11, height: 11)
            .position(x: place.x * size.width, y: place.y * size.height)
            .transition(.opacity)
    }

    /// Glows at the side to move toward, and at every side when the size is wrong.
    /// The solid bar keeps it visible in a sunset, where a glow alone drowns.
    @ViewBuilder private func edgeLight(in size: CGSize) -> some View {
        if let advice = state.advice {
            let sides: [Double] = advice.move.heading.map { [$0 + hold.contentRotation] } ?? [0, 90, 180, 270]
            ForEach(sides, id: \.self) { side in
                let edge = Self.edge(at: side)
                let isUpright = edge.y == 0.5
                let length = (sides.count == 1 ? 80 : 44) + 60 * advice.amount
                LinearGradient(
                    colors: [Color(palette.signal).opacity(0.35 + 0.5 * advice.amount), .clear],
                    startPoint: edge,
                    endPoint: UnitPoint(x: edge.x + (0.5 - edge.x) * 0.32, y: edge.y + (0.5 - edge.y) * 0.32)
                )
                Capsule()
                    .fill(Color(palette.ink))
                    .frame(width: isUpright ? 6 : length, height: isUpright ? length : 6)
                    .padding(3)
                    .background(.black.opacity(Metrics.shade), in: .capsule)
                    .position(
                        x: 12 + (size.width - 24) * edge.x,
                        y: 12 + (size.height - 24) * edge.y
                    )
            }
            .transition(.opacity)
        }
    }

    private static func edge(at degrees: Double) -> UnitPoint {
        let quarter = Int((degrees / 90).rounded()) % 4
        switch (quarter + 4) % 4 {
        case 0: return .top
        case 1: return .trailing
        case 2: return .bottom
        default: return .leading
        }
    }
}

/// Dark, colour and light side by side, so one of them stands out from any picture.
private struct LockFrame: View {
    let isLocked: Bool
    let isStrong: Bool

    @Environment(\.palette) private var palette

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: isLocked ? Metrics.pictureRadius : 14)
        ZStack {
            shape.strokeBorder(.black.opacity(Metrics.shade), lineWidth: isLocked ? 10 : isStrong ? 9 : 6)
            shape.strokeBorder(Color(palette.signal), lineWidth: 7).opacity(isLocked ? 1 : 0)
            // Unlocked, the light line runs in the middle of the dark one.
            shape.inset(by: isLocked ? 0 : 2).strokeBorder(Color(palette.ink), lineWidth: isStrong && !isLocked ? 4 : 2)
        }
    }
}

/// Four corners around what the person picked, like a hand that holds it.
private struct ChosenMark: View {
    @Environment(\.palette) private var palette

    var body: some View {
        ZStack {
            Corners().stroke(.black.opacity(Metrics.shade), style: StrokeStyle(lineWidth: 7, lineCap: .round))
            Corners().stroke(Color(palette.signal), style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
        }
    }

    func rect(_ rect: FrameRect, in size: CGSize) -> some View {
        frame(width: max(36, rect.width * size.width + 12), height: max(36, rect.height * size.height + 12))
            .position(x: rect.centre.x * size.width, y: rect.centre.y * size.height)
            .transition(.opacity)
    }
}

private struct Corners: Shape {
    nonisolated func path(in rect: CGRect) -> Path {
        let arm = min(22, min(rect.width, rect.height) / 3)
        return Path { path in
            for (corner, across, down) in [
                (CGPoint(x: rect.minX, y: rect.minY), arm, arm), (CGPoint(x: rect.maxX, y: rect.minY), -arm, arm),
                (CGPoint(x: rect.minX, y: rect.maxY), arm, -arm), (CGPoint(x: rect.maxX, y: rect.maxY), -arm, -arm),
            ] {
                path.move(to: CGPoint(x: corner.x + across, y: corner.y))
                path.addLine(to: corner)
                path.addLine(to: CGPoint(x: corner.x, y: corner.y + down))
            }
        }
    }
}
