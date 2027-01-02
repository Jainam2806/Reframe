import ReframeCore
import SwiftUI
import UIKit

/// The other photos from today, small.
struct ShotRow: View {
    let shots: [TakenPhoto]
    @Binding var current: Int?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollViewReader { scroll in
            ScrollView(.horizontal) {
                HStack(spacing: 0) {
                    ForEach(Array(shots.enumerated()), id: \.element.id) { index, shot in
                        let isCurrent = shot.id == current
                        Button {
                            withAnimation(reduceMotion ? nil : .respond) { current = shot.id }
                        } label: {
                            SmallShot(shot: shot)
                                .frame(width: 40, height: 52)
                                .clipShape(.rect(cornerRadius: 8))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 10)
                                        .stroke(.white, lineWidth: isCurrent ? 2.5 : 0)
                                        .padding(-3)
                                }
                                .padding(.vertical, 6)
                                .frame(width: Metrics.target)
                                .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Photo \(index + 1) of \(shots.count)")
                        .accessibilityAddTraits(isCurrent ? .isSelected : [])
                        .accessibilityIdentifier("shot-\(index + 1)")
                    }
                }
                .padding(.horizontal, 20)
            }
            .scrollIndicators(.hidden)
            .defaultScrollAnchor(.center, for: .alignment)
            .onAppear { scroll.scrollTo(current, anchor: .center) }
            .onChange(of: current) { _, current in
                withAnimation(reduceMotion ? nil : .respond) { scroll.scrollTo(current, anchor: .center) }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, 6)
        .sensoryFeedback(.selection, trigger: current)
    }
}

private struct SmallShot: View {
    let shot: TakenPhoto
    @State private var image: UIImage?

    var body: some View {
        Color.white.opacity(0.1)
            .overlay {
                if let image { Image(uiImage: image).resizable().scaledToFill() }
            }
            .task { image = await ScreenImage.decode(shot.quickData, longestSide: 200) }
    }
}

/// Says that this one is not in Photos, and changes that.
struct KeepButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label("Not saved. Keep this one too", systemImage: "square.and.arrow.down")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .frame(minHeight: Metrics.target)
                .background { Ground().clipShape(.capsule) }
        }
        .buttonStyle(.plain)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityIdentifier("keep")
    }
}

/// The better framing was made here, and Photos does not know it yet.
struct SaveVersionButton: View {
    let isSaved: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(
                isSaved ? "Saved in Photos" : "Save this version too",
                systemImage: isSaved ? "checkmark" : "square.and.arrow.down"
            )
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .frame(minHeight: Metrics.target)
            .background { Ground().clipShape(.capsule) }
        }
        .buttonStyle(.plain)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .disabled(isSaved)
        .accessibilityIdentifier("save-version")
    }
}

/// A button on an opened photo.
struct PhotoChip: View {
    let title: LocalizedStringKey
    let symbol: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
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
    }
}

/// The shapes people post in. A shop has a post of its own.
struct ShapePicker: View {
    @Binding var selection: PhotoShape
    let isProduct: Bool

    var body: some View {
        Picker("Shape", selection: $selection) {
            Text("Full").tag(PhotoShape.original)
            Text("Post").tag(isProduct ? PhotoShape.portrait : .post)
            Text("Square").tag(PhotoShape.square)
            Text("Story").tag(PhotoShape.story)
        }
        .pickerStyle(.segmented)
        .accessibilityIdentifier("shape")
    }
}

/// Opens the looks for a photo that is taken already.
struct LookToggle: View {
    let look: FilmLook
    let isOn: Bool
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            LookSwatch(look: look)
                .frame(width: 32, height: 32)
                .overlay { Circle().stroke(.white, lineWidth: isOn ? 2.5 : 0).padding(-4) }
                .frame(width: 44, height: Metrics.target)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Look")
        .accessibilityValue(look.name)
        .accessibilityHint(isOn ? "Shows the shapes" : "Shows the looks")
        .accessibilityIdentifier("photo-look")
    }
}

/// The borders as small pictures of themselves.
struct BorderRow: View {
    @Binding var selection: PhotoBorder

    var body: some View {
        HStack(spacing: 0) {
            ForEach(PhotoBorder.allCases, id: \.self) { border in
                let isSelected = border == selection
                Button {
                    selection = border
                } label: {
                    BorderSwatch(border: border)
                        .frame(width: 27, height: 36)
                        .overlay {
                            RoundedRectangle(cornerRadius: 7)
                                .stroke(.white, lineWidth: isSelected ? 2.5 : 0)
                                .padding(-4)
                        }
                        .frame(width: 44, height: Metrics.target)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(border.name)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityIdentifier("border-\(border.rawValue)")
            }
        }
    }
}

private struct BorderSwatch: View {
    let border: PhotoBorder

    var body: some View {
        Canvas { context, size in
            let frame = CGRect(origin: .zero, size: size)
            let isFilm = border == .film
            let strip = isFilm ? size.height * 0.2 : 4
            context.fill(
                Path(roundedRect: frame, cornerRadius: 3),
                with: .color(border == .white ? .white : .black)
            )
            let photo = border == .none ? frame : frame.insetBy(dx: isFilm ? 1.5 : 4, dy: strip)
            context.fill(
                Path(roundedRect: photo, cornerRadius: border == .none ? 3 : 1),
                with: .linearGradient(
                    Gradient(colors: [.gray, Color(white: 0.75)]),
                    startPoint: .zero,
                    endPoint: CGPoint(x: 0, y: size.height)
                )
            )
            guard isFilm else { return }
            for hole in PhotoBorder.perforations(length: size.width, stripHeight: strip) {
                for top in [0, size.height - strip] {
                    let rect = CGRect(
                        x: hole.x * size.width,
                        y: top + hole.y * strip,
                        width: hole.width * size.width,
                        height: hole.height * strip
                    )
                    context.fill(Path(roundedRect: rect, cornerRadius: 0.8), with: .color(.white))
                }
            }
        }
        .accessibilityHidden(true)
    }
}
