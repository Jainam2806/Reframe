import ReframeCore
import SwiftUI

/// Guide lines that stay readable over snow and over night.
struct GridOverlay: View {
    let style: GridStyle

    var body: some View {
        Canvas { context, size in
            var lines = Path()
            for place in style.lines {
                lines.move(to: CGPoint(x: size.width * place, y: 0))
                lines.addLine(to: CGPoint(x: size.width * place, y: size.height))
                lines.move(to: CGPoint(x: 0, y: size.height * place))
                lines.addLine(to: CGPoint(x: size.width, y: size.height * place))
            }
            context.stroke(lines, with: .color(.black.opacity(0.22)), lineWidth: 2.5)
            context.stroke(lines, with: .color(.white.opacity(0.6)), lineWidth: 1)
        }
        .id(style)
        .transition(.opacity)
        .animation(.respond, value: style)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
