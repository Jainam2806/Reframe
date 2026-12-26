import ReframeCore
import SwiftUI

/// The better frame drawn over the picture, and light at the edge to move toward.
///
/// The edge light and the lit border are for the corner of the eye: they work while looking at the subject.
struct GuidanceOverlay: View {
    let state: GuidanceState
    let hold: DeviceHold

    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        GeometryReader { space in
            ZStack {
                edgeLight(in: space.size)
                if let frame = state.frame, !state.isAligned {
                    suggestedFrame(onScreen(frame), in: space.size)
                }
                if let subject = state.subject {
                    if state.isChosen {
                        ChosenMark().rect(onScreen(subject), in: space.size)
                    } else if !state.isAligned {
                        subjectMark(above: subject, in: space.size)
                    }
                }
                litBorder.opacity(state.isAligned ? 1 : 0)
            }
        }
        .animation(reduceMotion ? .none : .smooth(duration: 0.18), value: state)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Dark, colour and light side by side, so one of them stands out from any picture.
    private var litBorder: some View {
        let shape = RoundedRectangle(cornerRadius: Metrics.pictureRadius)
        return ZStack {
            shape.strokeBorder(.black.opacity(Metrics.shade), lineWidth: 10)
            shape.strokeBorder(Color(palette.signal), lineWidth: 7)
            shape.strokeBorder(Color(palette.ink), lineWidth: 2)
        }
    }

    private func onScreen(_ rect: FrameRect) -> FrameRect {
        let first = hold.toScreen(FramePoint(x: rect.x, y: rect.y))
        let second = hold.toScreen(FramePoint(x: rect.maxX, y: rect.maxY))
        return FrameRect(
            x: min(first.x, second.x),
            y: min(first.y, second.y),
            width: abs(first.x - second.x),
            height: abs(first.y - second.y)
        )
    }

    private func suggestedFrame(_ rect: FrameRect, in size: CGSize) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 14).stroke(
                .black.opacity(Metrics.shade),
                lineWidth: contrast == .increased ? 9 : 6
            )
            RoundedRectangle(cornerRadius: 14).stroke(Color(palette.ink), lineWidth: contrast == .increased ? 4 : 2)
        }
        .frame(width: rect.width * size.width, height: rect.height * size.height)
        .position(x: rect.centre.x * size.width, y: rect.centre.y * size.height)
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
