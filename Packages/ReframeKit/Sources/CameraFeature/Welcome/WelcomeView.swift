import ReframeCore
import SwiftUI

/// The first screen. It shows the one thing to learn, and only then asks for the camera.
struct WelcomeView: View {
    let message: PhaseMessage
    let action: (PhaseMessage.Action) -> Void

    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        // Large text needs the room more than the picture does.
        let isLarge = textSize.isAccessibilitySize
        GeometryReader { space in
            ScrollView {
                VStack(spacing: 12) {
                    Group {
                        if reduceMotion {
                            DemoStills(isLarge: isLarge)
                        } else {
                            // Small phones show the words without scrolling too.
                            DemoLoop(width: isLarge ? 180 : min(230, max(140, (space.size.height - 330) / 1.8)))
                        }
                    }
                    .padding(.bottom, 12)
                    .accessibilityElement(children: .ignore)
                    .accessibilityAddTraits(.isImage)
                    .accessibilityLabel(
                        "Example: a friend stands at the edge. Reframe says where to turn, then when to shoot."
                    )
                    Text(message.title)
                        .font(.title.bold())
                        .foregroundStyle(Color(palette.ink))
                        .accessibilityLabel(message.spokenTitle)
                        .accessibilityAddTraits(.isHeader)
                    Text(message.detail)
                        .foregroundStyle(Color(palette.quietInk))
                }
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
                .padding(.vertical, 24)
                .frame(maxWidth: 420)
                .frame(maxWidth: .infinity)
            }
            .defaultScrollAnchor(.center, for: .alignment)
            .scrollBounceBehavior(.basedOnSize)
        }
        // Always in reach, however large the text is.
        .safeAreaBar(edge: .bottom) {
            if let button = message.button {
                Button {
                    action(button.action)
                } label: {
                    Text(button.label).frame(maxWidth: 320)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.extraLarge)
                .foregroundStyle(Color(palette.onSignal))
                .padding(.horizontal, 32)
                .padding(.vertical, 12)
            }
        }
    }
}

/// A friend at the edge, the advice, and the moment to shoot. It plays three times and rests on the lit ring.
private struct DemoLoop: View {
    private static let demo = GuidanceDemo()

    let width: CGFloat

    @Environment(\.scenePhase) private var scenePhase
    @State private var index = 0
    @State private var lineUps = 0
    @State private var isHidden = false

    var body: some View {
        DemoPicture(beat: Self.demo.beats[index], width: width, lineUps: lineUps)
            .opacity(isHidden ? 0 : 1)
            // Not behind the system's question, and from the start after that.
            .task(id: scenePhase == .active) {
                isHidden = false
                guard scenePhase == .active else { return }
                index = 0
                await play()
            }
    }

    private func play() async {
        let beat = Duration.seconds(1 / GuidanceDemo.rate)
        for round in 1...3 {
            for next in Self.demo.beats.indices.dropFirst() {
                let now = Self.demo.beats[index].state
                // The wait is over before anyone can read it, so the demo takes it slowly.
                guard await pause(now.isHolding ? beat * 4 : beat) else { return }
                if Self.demo.beats[next].state.isAligned, !now.isAligned { lineUps += 1 }
                // A little longer than a beat, so the picture never stands still between two.
                withAnimation(.linear(duration: 1.3 / GuidanceDemo.rate)) { index = next }
            }
            guard round < 3, await pause(.seconds(0.6)) else { return }
            withAnimation(.easeIn(duration: 0.3)) { isHidden = true }
            guard await pause(.seconds(0.35)) else { return }
            index = 0
            // The ring and the frame go back to the start unseen.
            guard await pause(.seconds(0.35)) else { return }
            withAnimation(.easeOut(duration: 0.3)) { isHidden = false }
            guard await pause(.seconds(0.4)) else { return }
        }
    }

    /// False when the screen has gone.
    private func pause(_ time: Duration) async -> Bool {
        try? await Task.sleep(for: time)
        return !Task.isCancelled
    }
}

/// The same story in two pictures that stand still.
private struct DemoStills: View {
    private static let demo = GuidanceDemo()

    let isLarge: Bool

    var body: some View {
        // Side by side they would be too small for someone who needs large text.
        let layout = isLarge ? AnyLayout(VStackLayout(spacing: 24)) : AnyLayout(HStackLayout(spacing: 16))
        let width: CGFloat = isLarge ? 180 : 140
        layout {
            if let before = Self.demo.before { DemoPicture(beat: before, width: width) }
            if let after = Self.demo.after { DemoPicture(beat: after, width: width) }
        }
    }
}

/// A small camera: the picture, what the guidance says about it, and the ring.
private struct DemoPicture: View {
    let beat: GuidanceDemo.Beat
    let width: CGFloat
    var lineUps = 0

    @Environment(\.palette) private var palette
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let height = width * 4 / 3
        let ring = width * 0.46
        VStack(spacing: 0) {
            ZStack {
                SimulatedScene()
                    .frame(width: width * GuidanceDemo.zoom, height: height * GuidanceDemo.zoom)
                    .offset(x: -beat.corner.x * width, y: -beat.corner.y * height)
                    .frame(width: width, height: height, alignment: .topLeading)
                GuidanceOverlay(state: beat.state, hold: .portrait)
            }
            .frame(width: width, height: height)
            .clipShape(.rect(cornerRadius: Metrics.pictureRadius))
            .overlay(alignment: .top) { caption.padding(.top, 14) }
            RingFace(
                state: beat.state,
                symbol: beat.state.isAligned ? "checkmark" : beat.state.advice?.move.symbol,
                lineUps: lineUps
            )
            .scaleEffect(ring / RingFace.diameter)
            .frame(width: ring, height: ring)
            .padding(.top, 14)
        }
    }

    @ViewBuilder private var caption: some View {
        if let words = GuidanceWords.caption(for: beat.state, isCrooked: false) {
            Text(words)
                .font(.system(size: textSize.isAccessibilitySize ? 22 : 15, weight: .semibold))
                .foregroundStyle(Color(palette.ink))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background { Ground().clipShape(.capsule) }
        }
    }
}
