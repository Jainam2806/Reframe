import ReframeCore
import SwiftUI
import UIKit

/// Shows that the guidance follows what the person tapped, and ends that.
struct LetGoButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            // Next to four other buttons there may only be room for the cross.
            ViewThatFits(in: .horizontal) {
                Label("Following", systemImage: "xmark").labelStyle(TrailingIcon()).fixedSize()
                Image(systemName: "xmark")
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .frame(height: 36)
            .background { Ground().clipShape(.capsule) }
            .frame(minHeight: Metrics.target)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityLabel("Stop following")
        .accessibilityIdentifier("let-go")
    }
}

/// Words first, then the symbol that says what a tap does.
struct TrailingIcon: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.title
            configuration.icon.font(.caption.weight(.bold))
        }
    }
}

struct FlashButton: View {
    let flash: FlashSetting
    let hold: DeviceHold
    let action: () -> Void

    var body: some View {
        IconButton(title: "Flash", symbol: symbol, hold: hold, action: action)
            .accessibilityValue(name)
            .accessibilityIdentifier("flash")
            .sensoryFeedback(.selection, trigger: flash)
    }

    private var symbol: String {
        switch flash {
        case .auto: "bolt.badge.automatic.fill"
        case .on: "bolt.fill"
        case .off: "bolt.slash.fill"
        }
    }

    private var name: Text {
        switch flash {
        case .auto: Text("Automatic")
        case .on: Text("On")
        case .off: Text("Off")
        }
    }
}

extension FlashSetting {
    var words: String {
        switch self {
        case .auto: "Flash automatic"
        case .on: "Flash on"
        case .off: "Flash off"
        }
    }
}

/// One button for each lens. The one in use shows the exact zoom.
struct LensRow: View {
    let shooting: ShootingModel
    let hold: DeviceHold

    @Environment(\.palette) private var palette
    @Namespace private var row

    var body: some View {
        HStack(spacing: 0) {
            ForEach(shooting.abilities.stops) { stop in
                button(for: stop, isActive: stop == shooting.activeStop)
            }
        }
        .responds(to: shooting.activeStop)
        .sensoryFeedback(.selection, trigger: shooting.activeStop)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .frame(minHeight: Metrics.target)
    }

    private func button(for stop: LensStop, isActive: Bool) -> some View {
        Button {
            Task { await shooting.choose(stop) }
        } label: {
            Text(isActive ? exactZoom : stop.label)
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(Color(isActive ? palette.body : palette.ink))
                .fixedSize()
                .rotationEffect(.degrees(hold.contentRotation))
                .responds(to: hold)
                .frame(minWidth: 38, minHeight: 34)
                .padding(.horizontal, isActive ? 4 : 0)
                .background {
                    if isActive {
                        Capsule().fill(Color(palette.ink)).matchedGeometryEffect(id: "active", in: row)
                    }
                }
                .frame(minWidth: Metrics.target, minHeight: Metrics.target)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(stop.zoom == 0.5 ? Text("Zoom out, half") : Text("Zoom \(stop.label)"))
        .accessibilityValue(isActive ? exactZoom : "")
        .accessibilityAddTraits(isActive ? .isSelected : [])
        .accessibilityIdentifier("zoom-\(stop.label)")
    }

    private var exactZoom: String {
        let rounded = (shooting.zoom * 10).rounded() / 10
        return rounded.formatted(.number.precision(.fractionLength(0...1))) + "×"
    }
}

/// The last photo, small. It opens the shot in full. Before the first one it opens Photos.
struct LastShotButton: View {
    let image: UIImage?
    /// True a moment before the picture lands here.
    let hasShot: Bool
    var waitsForPhotos = false
    let hold: DeviceHold
    let action: () -> Void

    @Environment(\.palette) private var palette

    static let radius: CGFloat = 12

    var body: some View {
        Button(action: action) {
            ZStack {
                Color(palette.ink).opacity(0.1)
                if let image {
                    TurnedPhoto(image: image, hold: hold)
                } else if !hasShot {
                    Image(systemName: "photo.on.rectangle")
                        .font(.system(size: 20))
                        .foregroundStyle(Color(palette.ink))
                        .rotationEffect(.degrees(hold.contentRotation))
                }
            }
            // The shape of the live picture.
            .frame(width: 46, height: 61)
            .clipShape(.rect(cornerRadius: Self.radius))
            .overlay(alignment: .topTrailing) {
                if waitsForPhotos {
                    Image(systemName: "exclamationmark.circle.fill")
                        .font(.body.weight(.bold))
                        .foregroundStyle(.black, .white)
                        .offset(x: 6, y: -6)
                }
            }
            .responds(to: hold)
            .contentShape(.rect.inset(by: -4))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(hasShot ? "Last photo" : "Open Photos")
        .accessibilityValue(waitsForPhotos ? Text("Waiting for access to Photos") : Text(verbatim: ""))
        .accessibilityIdentifier(hasShot ? "last-shot" : "open-photos")
    }
}
