import ReframeCore
import SwiftUI

/// Dims what a product photo cuts away.
struct KeptPartOverlay: View {
    /// On the portrait screen, or nil when the whole picture is kept.
    let kept: FrameRect?

    var body: some View {
        GeometryReader { space in
            if let kept {
                let hole = CGRect(
                    x: kept.x * space.size.width,
                    y: kept.y * space.size.height,
                    width: kept.width * space.size.width,
                    height: kept.height * space.size.height
                )
                Path { path in
                    path.addRect(CGRect(origin: .zero, size: space.size))
                    path.addRect(hole)
                }
                .fill(.black.opacity(0.55), style: FillStyle(eoFill: true))
                .transition(.opacity)
            }
        }
        .responds(to: kept)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
