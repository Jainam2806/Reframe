import ReframeCore
import SwiftUI
import UIKit

/// Turns all guidance off, so Reframe is a plain camera.
struct GuidanceButton: View {
    let isOn: Bool
    let hold: DeviceHold
    let action: () -> Void

    var body: some View {
        IconButton(
            title: "Guidance",
            symbol: isOn ? "dot.viewfinder" : "viewfinder",
            hold: hold,
            action: action
        )
        .accessibilityValue(isOn ? Text("On") : Text("Off"))
        .accessibilityIdentifier("guidance")
        .sensoryFeedback(.selection, trigger: isOn)
    }
}

/// Shows that the guidance follows what the person tapped, and ends that.
struct LetGoButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label("Following", systemImage: "xmark")
                .labelStyle(TrailingIcon())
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

/// The last photo, small. It opens the shot in full.
struct LastShotButton: View {
    let shot: TakenPhoto?
    let finisher: (any PhotoFinishing)?
    let hold: DeviceHold
    let action: () -> Void

    @Environment(\.palette) private var palette
    @State private var finished: UIImage?

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().fill(Color(palette.ink).opacity(0.1))
                if let shot, let image = finished ?? UIImage(data: shot.quickData) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .rotationEffect(.degrees(hold.contentRotation))
                        .transition(.scale(scale: 0.9).combined(with: .opacity))
                        .id(shot.id)
                }
            }
            .frame(width: 52, height: 52)
            .clipShape(.circle)
            .responds(to: shot)
            .responds(to: hold)
        }
        .buttonStyle(.plain)
        .task(id: shot?.id) {
            finished = nil
            guard let shot, let finisher, !shot.finish.changesNothing else { return }
            let small = await finisher.version(of: shot.quickData, as: shot.finish, longestSide: 400)
            if !Task.isCancelled { finished = small.flatMap { UIImage(data: $0) } }
        }
        .disabled(shot == nil)
        .accessibilityLabel("Last photo")
        .accessibilityHidden(shot == nil)
        .accessibilityIdentifier(shot == nil ? "" : "last-shot")
    }
}
