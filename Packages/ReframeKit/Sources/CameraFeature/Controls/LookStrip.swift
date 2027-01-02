import ReframeCore
import SwiftUI

/// The looks side by side. Each one shows what it makes of a sky, a face and a leaf.
struct LookStrip: View {
    let selection: FilmLook
    let hold: DeviceHold
    /// False inside a tray, which has a ground and a tick of its own.
    var hasGround = true
    let choose: (FilmLook) -> Void

    @Environment(\.palette) private var palette

    var body: some View {
        ScrollViewReader { scroll in
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(FilmLook.all) { look in button(for: look) }
                }
                .padding(.horizontal, 14)
            }
            .scrollIndicators(.hidden)
            .onAppear { scroll.scrollTo(selection.id, anchor: .center) }
        }
        .padding(.vertical, 8)
        .background { if hasGround { Ground() } }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .sensoryFeedback(trigger: selection) { _, _ in hasGround ? .selection : nil }
    }

    private func button(for look: FilmLook) -> some View {
        let isSelected = look == selection
        return Button {
            choose(look)
        } label: {
            VStack(spacing: 5) {
                LookSwatch(look: look)
                    .frame(width: 46, height: 46)
                    .overlay { Circle().stroke(.white, lineWidth: isSelected ? 3 : 0).padding(-3) }
                    .rotationEffect(.degrees(hold.contentRotation))
                    .responds(to: hold)
                Text(look.name)
                    .font(.caption.weight(isSelected ? .bold : .regular))
                    .foregroundStyle(.white)
            }
            .frame(minWidth: 62)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(look.name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("look-\(look.id)")
        .id(look.id)
    }
}

/// A tiny landscape in the colours of a look.
struct LookSwatch: View {
    let look: FilmLook

    var body: some View {
        let sky = Color(look.develop(Tint(0x6FA3D8)))
        let sun = Color(look.develop(Tint(0xF3D9B0)))
        let skin = Color(look.develop(Tint(0xB97A57)))
        let leaf = Color(look.develop(Tint(0x4E7A35)))
        Canvas { context, size in
            func hill(_ height: Double, _ bend: Double) -> Path {
                Path { path in
                    path.move(to: CGPoint(x: 0, y: size.height * height))
                    path.addQuadCurve(
                        to: CGPoint(x: size.width, y: size.height * height),
                        control: CGPoint(x: size.width / 2, y: size.height * (height - bend))
                    )
                    path.addLine(to: CGPoint(x: size.width, y: size.height))
                    path.addLine(to: CGPoint(x: 0, y: size.height))
                    path.closeSubpath()
                }
            }
            context.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .linearGradient(
                    Gradient(colors: [sky, sun]),
                    startPoint: .zero,
                    endPoint: CGPoint(x: 0, y: size.height * 0.7)
                )
            )
            context.fill(hill(0.68, 0.3), with: .color(skin))
            context.fill(hill(0.82, -0.12), with: .color(leaf))
        }
        .clipShape(.circle)
        .accessibilityHidden(true)
    }
}
