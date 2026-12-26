import ReframeCore
import SwiftUI
import UIKit

/// The live picture and what fingers do on it: tap to focus, hold to lock, pinch to zoom.
struct PictureSurface<Picture: View>: View {
    let shooting: ShootingModel
    let isLive: Bool
    let choose: (FramePoint) -> Void
    @ViewBuilder let picture: Picture

    @State private var isBlinking = false
    @GestureState private var isPinching = false

    var body: some View {
        GeometryReader { space in
            picture
                .blur(radius: shooting.isSwitching ? 18 : 0)
                .animation(.easeOut(duration: 0.2), value: shooting.isSwitching)
                .overlay { Color.black.opacity(isBlinking ? 0.75 : 0) }
                .contentShape(.rect)
                .gesture(TouchGesture(holds: false) { location in focus(at: location, in: space.size, locked: false) })
                .gesture(TouchGesture(holds: true) { location in focus(at: location, in: space.size, locked: true) })
                .simultaneousGesture(zoomGesture)
                .accessibilityElement()
                .accessibilityLabel("Camera view")
                .accessibilityValue(isLocked ? Text("Focus locked") : Text(verbatim: ""))
                .accessibilityIdentifier("viewfinder")
                .accessibilityHidden(!isLive)
                .overlay {
                    if let mark = shooting.focus {
                        FocusMarkView(mark: mark)
                            .position(x: mark.point.x * space.size.width, y: mark.point.y * space.size.height)
                            .id(mark.number)
                            .task {
                                try? await Task.sleep(for: .seconds(1.6))
                                if !Task.isCancelled { shooting.fadeFocus(mark) }
                            }
                    }
                }
        }
        .onChange(of: isPinching) { _, isPinching in
            // Also reached when a call or a swipe breaks the pinch off.
            if !isPinching { shooting.endPinch() }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: isLocked) { _, isLocked in isLocked }
        .onChange(of: shooting.shotCount) {
            // The blink says "taken" faster than any thumbnail could.
            isBlinking = true
            withAnimation(.easeOut(duration: 0.22).delay(0.03)) { isBlinking = false }
        }
    }

    private var isLocked: Bool { shooting.focus?.isLocked == true }

    private func focus(at location: CGPoint, in size: CGSize, locked: Bool) {
        let place = FramePoint(x: location.x / size.width, y: location.y / size.height)
        // Holding is about light and focus alone.
        if !locked { choose(place) }
        Task { await shooting.focus(at: place, locked: locked) }
    }

    private var zoomGesture: some Gesture {
        MagnifyGesture()
            .updating($isPinching) { _, isPinching, _ in isPinching = true }
            .onChanged { value in shooting.pinch(by: value.magnification) }
    }
}

/// A tap, or a press and hold that acts while the finger is still down.
///
/// Both come from UIKit, where a hold that was recognised stops the tap that would follow it.
private struct TouchGesture: UIGestureRecognizerRepresentable {
    let holds: Bool
    let action: (CGPoint) -> Void

    func makeUIGestureRecognizer(context: Context) -> UIGestureRecognizer {
        guard holds else { return UITapGestureRecognizer() }
        let recognizer = UILongPressGestureRecognizer()
        recognizer.minimumPressDuration = 0.5
        return recognizer
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIGestureRecognizer, context: Context) {
        if recognizer.state == (holds ? .began : .ended) { action(context.converter.localLocation) }
    }
}

/// Shows where the camera is focusing. A lock keeps the mark and says so.
private struct FocusMarkView: View {
    let mark: ShootingModel.FocusMark

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hasLanded = false

    var body: some View {
        Circle()
            .stroke(.white, lineWidth: 2)
            .frame(width: 72, height: 72)
            .overlay {
                if mark.isLocked {
                    Image(systemName: "lock.fill").font(.footnote).foregroundStyle(.white)
                }
            }
            .shadow(color: .black.opacity(0.5), radius: 2)
            .scaleEffect(hasLanded || reduceMotion ? 1 : 1.35)
            .opacity(hasLanded ? 1 : 0)
            .onAppear { withAnimation(.snappy(duration: 0.22)) { hasLanded = true } }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
