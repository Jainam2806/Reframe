import SwiftUI

/// A drawn landscape with a person in it, so screens look like a real shot without a photo in the repo.
///
/// `GuidanceDemo` and the simulator's pretend readings say where the person stands, so they have to stay there.
public struct SimulatedScene: View {
    private let aside: Double

    /// - Parameter aside: Moves the person to the right, in shares of the width.
    public init(aside: Double = 0) { self.aside = aside }

    public var body: some View {
        Canvas { context, size in
            let brush = Brush(context: context, size: size)
            brush.sky()
            brush.mountains()
            context.translateBy(x: aside * size.width, y: 0)
            Brush(context: context, size: size).person()
        }
        .accessibilityHidden(true)
    }
}

/// Draws with places from 0 to 1, so the scene fits any size.
private struct Brush {
    let context: GraphicsContext
    let size: CGSize

    typealias Place = (x: Double, y: Double)

    func sky() {
        fill(
            Path(CGRect(origin: .zero, size: size)),
            from: (0, 0),
            to: (0, 0.62),
            [Color(hex: 0x27456E), Color(hex: 0x8D8FB0), Color(hex: 0xFFCF9C)]
        )
        let sun = point((0.16, 0.40))
        let reach = 0.45 * size.width
        context.fill(
            Path(ellipseIn: CGRect(x: sun.x - reach, y: sun.y - reach, width: reach * 2, height: reach * 2)),
            with: .radialGradient(
                Gradient(stops: [
                    .init(color: Color(hex: 0xFFF1D0).opacity(0.95), location: 0),
                    .init(color: Color(hex: 0xFFE3B0).opacity(0.6), location: 0.12),
                    .init(color: Color(hex: 0xFFCF9C).opacity(0), location: 1),
                ]),
                center: sun,
                startRadius: 0,
                endRadius: reach
            )
        )
    }

    func mountains() {
        let far: [Place] = [
            (0, 0.47), (0.07, 0.43), (0.13, 0.45), (0.22, 0.36), (0.27, 0.39), (0.34, 0.33), (0.43, 0.42),
            (0.50, 0.385), (0.61, 0.27), (0.66, 0.31), (0.70, 0.295), (0.80, 0.40), (0.88, 0.36), (1, 0.43),
        ]
        let snow: [[Place]] = [
            [
                (0.22, 0.36), (0.27, 0.39), (0.34, 0.33), (0.40, 0.39), (0.365, 0.383), (0.345, 0.405),
                (0.315, 0.385), (0.285, 0.42), (0.245, 0.395), (0.205, 0.395), (0.19, 0.386),
            ],
            [
                (0.61, 0.27), (0.66, 0.31), (0.70, 0.295), (0.76, 0.36), (0.725, 0.352), (0.70, 0.375),
                (0.672, 0.35), (0.64, 0.385), (0.61, 0.345), (0.575, 0.36), (0.55, 0.338),
            ],
        ]
        let middle: [Place] = [
            (0, 0.56), (0.12, 0.50), (0.25, 0.55), (0.38, 0.49), (0.52, 0.56), (0.66, 0.50), (0.82, 0.55), (1, 0.49),
        ]
        let near: [Place] = [(0, 0.665), (0.2, 0.64), (0.42, 0.655), (0.7, 0.63), (1, 0.655)]
        // Air makes the far ones paler toward the ground.
        fill(ridge(far), from: (0, 0.27), to: (0, 1), [Color(hex: 0x5A6A92), Color(hex: 0xD3B7B4)])
        for patch in snow {
            context.fill(shape(patch), with: .color(Color(hex: 0xFFF4EA).opacity(0.85)))
        }
        fill(ridge(middle), from: (0, 0.49), to: (0, 0.745), [Color(hex: 0x475775), Color(hex: 0xA3909A)])
        fill(ridge(near), from: (0, 0.63), to: (0, 1), [Color(hex: 0x8F8A58), Color(hex: 0x23302A)])
    }

    func person() {
        oval(centre: (0.53, 0.781), width: 0.22, height: 0.02, .black.opacity(0.28))
        let trousers: [Place] = [
            (0.448, 0.68), (0.453, 0.778), (0.48, 0.778), (0.485, 0.705), (0.49, 0.778), (0.517, 0.778), (0.522, 0.68),
        ]
        context.fill(shape(trousers), with: .color(Color(hex: 0x262B3D)))
        for shoe in [0.449, 0.488] {
            context.fill(box(shoe, 0.772, 0.034, 0.013, radius: 0.008), with: .color(Color(hex: 0x141722)))
        }
        fill(coat, from: (0.42, 0.6), to: (0.55, 0.6), [Color(hex: 0xE0673C), Color(hex: 0xA83324)])
        var zip = Path()
        zip.move(to: point((0.485, 0.535)))
        zip.addLine(to: point((0.485, 0.688)))
        context.stroke(zip, with: .color(Color(hex: 0x7D2219).opacity(0.7)), lineWidth: 0.005 * size.width)
        context.fill(box(0.462, 0.512, 0.046, 0.024, radius: 0.015), with: .color(Color(hex: 0xF0C25A)))
        oval(centre: (0.485, 0.49), width: 0.06, height: 0.053, Color(hex: 0xB97F5C))
        context.fill(hair, with: .color(Color(hex: 0x2B1D18)))
    }

    private var coat: Path {
        Path { path in
            path.move(to: point((0.456, 0.528)))
            curve(&path, (0.435, 0.532), (0.426, 0.552), to: (0.424, 0.585))
            curve(&path, (0.4205, 0.63), (0.4205, 0.655), to: (0.423, 0.675))
            for place in [(0.44, 0.676), (0.442, 0.69), (0.528, 0.69), (0.53, 0.676), (0.547, 0.675)] {
                path.addLine(to: point(place))
            }
            curve(&path, (0.5495, 0.655), (0.5495, 0.63), to: (0.546, 0.585))
            curve(&path, (0.544, 0.552), (0.535, 0.532), to: (0.514, 0.528))
            path.closeSubpath()
        }
    }

    private var hair: Path {
        Path { path in
            path.move(to: point((0.4535, 0.489)))
            curve(&path, (0.452, 0.452), (0.518, 0.452), to: (0.5165, 0.489))
            curve(&path, (0.507, 0.474), (0.463, 0.474), to: (0.4535, 0.489))
            path.closeSubpath()
        }
    }

    private func point(_ place: Place) -> CGPoint { CGPoint(x: place.x * size.width, y: place.y * size.height) }

    private func curve(_ path: inout Path, _ first: Place, _ second: Place, to end: Place) {
        path.addCurve(to: point(end), control1: point(first), control2: point(second))
    }

    private func shape(_ places: [Place]) -> Path {
        Path { path in
            path.addLines(places.map(point))
            path.closeSubpath()
        }
    }

    /// Mountains reach down to the ground.
    private func ridge(_ places: [Place]) -> Path {
        let ground: [Place] = [(1, 1), (0, 1)]
        return shape(places + ground)
    }

    private func box(_ x: Double, _ y: Double, _ width: Double, _ height: Double, radius: Double) -> Path {
        let corner = point((x, y))
        let rect = CGRect(x: corner.x, y: corner.y, width: width * size.width, height: height * size.height)
        return Path(roundedRect: rect, cornerRadius: radius * size.width)
    }

    private func oval(centre: Place, width: Double, height: Double, _ colour: Color) {
        let corner = point((centre.x - width / 2, centre.y - height / 2))
        let rect = CGRect(x: corner.x, y: corner.y, width: width * size.width, height: height * size.height)
        context.fill(Path(ellipseIn: rect), with: .color(colour))
    }

    private func fill(_ path: Path, from start: Place, to end: Place, _ colours: [Color]) {
        context.fill(
            path,
            with: .linearGradient(Gradient(colors: colours), startPoint: point(start), endPoint: point(end))
        )
    }
}

extension Color {
    fileprivate init(hex: UInt32) {
        self.init(
            red: Double(hex >> 16 & 0xFF) / 255,
            green: Double(hex >> 8 & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}
