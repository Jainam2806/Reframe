import SwiftUI

/// A drawn landscape with a person in it, so screens look like a real shot without a photo in the repo.
public struct SimulatedScene: View {
    public init() {}

    public var body: some View {
        Canvas { context, size in
            func point(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x * size.width, y: y * size.height) }
            func ridge(_ points: [(Double, Double)]) -> Path {
                Path { path in
                    path.move(to: point(0, 1))
                    for (x, y) in points { path.addLine(to: point(x, y)) }
                    path.addLine(to: point(1, 1))
                    path.closeSubpath()
                }
            }

            let sky = Gradient(colors: [
                Color(red: 0.24, green: 0.42, blue: 0.62), Color(red: 0.96, green: 0.78, blue: 0.60),
            ])
            context.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .linearGradient(sky, startPoint: point(0, 0), endPoint: point(0, 0.62))
            )
            context.fill(
                ridge([(0, 0.52), (0.18, 0.36), (0.34, 0.50), (0.60, 0.28), (0.82, 0.47), (1, 0.40)]),
                with: .color(Color(red: 0.42, green: 0.46, blue: 0.58))
            )
            context.fill(
                ridge([(0, 0.66), (0.40, 0.60), (0.75, 0.65), (1, 0.60)]),
                with: .color(Color(red: 0.28, green: 0.34, blue: 0.30))
            )

            let coat = Color(red: 0.78, green: 0.27, blue: 0.20)
            let head = CGRect(
                x: 0.445 * size.width,
                y: 0.46 * size.height,
                width: 0.08 * size.width,
                height: 0.08 * size.width
            )
            let body = CGRect(
                x: 0.42 * size.width,
                y: 0.525 * size.height,
                width: 0.13 * size.width,
                height: 0.26 * size.height
            )
            context.fill(Path(roundedRect: body, cornerRadius: 0.05 * size.width), with: .color(coat))
            context.fill(Path(ellipseIn: head), with: .color(Color(red: 0.55, green: 0.38, blue: 0.28)))
        }
        .accessibilityHidden(true)
    }
}
