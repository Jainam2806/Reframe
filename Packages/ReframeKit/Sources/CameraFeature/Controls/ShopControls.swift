import ReframeCore
import SwiftUI

/// People and places, or products. Sits with the looks, because each side has its own.
struct SubjectSwitch: View {
    @Binding var isShootingProducts: Bool

    var body: some View {
        Picker("What to photograph", selection: $isShootingProducts) {
            Text("People and places").tag(false)
            Text("Products").tag(true)
        }
        .pickerStyle(.segmented)
        .frame(maxWidth: 320)
        .padding(4)
        .background { Ground().clipShape(.capsule) }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityIdentifier("subject-switch")
    }
}

/// Says that product mode is on. A tap opens the looks and the switch for it.
struct ProductChip: View {
    let shape: PhotoShape
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            Label("Products \(shape.words)", systemImage: "chevron.up")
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
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityLabel("Product mode, \(shape.words)")
        .accessibilityHint("Opens looks and modes")
        .accessibilityIdentifier("products")
    }
}

/// What to do when the background competes with the product.
struct BackdropHint: View {
    var body: some View {
        Label("Busy background. Try a plain surface.", systemImage: "square.on.square.intersection.dashed")
            .font(.subheadline.weight(.medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background { Ground().clipShape(.capsule) }
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .accessibilityIdentifier("busy-background")
    }
}

extension PhotoShape {
    /// The shape in numbers, as posting apps write it.
    var words: String {
        switch self {
        case .original: String(localized: "Full")
        case .post, .portrait: "Post"
        case .square: "Square"
        case .story: "Story"
        }
    }
}
