import ReframeCore
import SwiftUI
import UIKit

/// The live picture and what fingers do on it: tap to focus and to pick somebody, tap twice to follow anything, hold to
/// lock, pinch to zoom, swipe sideways for another look.
struct PictureSurface<Picture: View>: View {
    let shooting: ShootingModel
    let isLive: Bool
    let hold: DeviceHold
    /// The place, and whether something that Reframe does not know counts too.
    let choose: (FramePoint, Bool) -> Void
    /// Says how many people are in view, for those who cannot see it.
    let sayWho: () -> Void
    @ViewBuilder let picture: Picture
    /// To the next look, or back.
    let swipe: (Bool) -> Void

    @State private var isBlinking = false
    @GestureState private var isPinching = false
    @GestureState private var isDragging = false
    @State private var dragUse: DragUse?
    @State private var dragStart: CGPoint?
    @State private var lastPinch: ContinuousClock.Instant?
    @State private var lastTap: (time: ContinuousClock.Instant, place: CGPoint)?

    var body: some View {
        GeometryReader { space in
            picture
                .blur(radius: shooting.isSwitching ? 18 : 0)
                .animation(.easeOut(duration: 0.2), value: shooting.isSwitching)
                .overlay { Color.black.opacity(isBlinking ? 0.5 : 0) }
                .contentShape(.rect)
                .gesture(TouchGesture(holds: false) { location in focus(at: location, in: space.size, locked: false) })
                .gesture(TouchGesture(holds: true) { location in focus(at: location, in: space.size, locked: true) })
                .simultaneousGesture(zoomGesture)
                .simultaneousGesture(dragGesture(in: space.size))
                .accessibilityElement()
                .accessibilityLabel("Camera view")
                .accessibilityValue(spokenState)
                .accessibilityIdentifier("viewfinder")
                .accessibilityAdjustableAction(changeLight)
                .accessibilityAction(named: "Who is in view", sayWho)
                .accessibilityAction(named: "Next look") { swipe(true) }
                .accessibilityAction(named: "Previous look") { swipe(false) }
                .accessibilityHidden(!isLive)
                .overlay {
                    if let mark = shooting.focus {
                        FocusMarkView(mark: mark, brightness: shooting.brightness, hold: hold)
                            .rotationEffect(.degrees(hold.contentRotation))
                            .position(x: mark.point.x * space.size.width, y: mark.point.y * space.size.height)
                            .id(mark.number)
                            .task(id: isDragging || shooting.brightness != 0) {
                                // A photo made brighter keeps its sun, or nobody would know why it looks that way.
                                guard !isDragging, shooting.brightness == 0 else { return }
                                try? await Task.sleep(for: shooting.markTime)
                                if !Task.isCancelled { shooting.fadeFocus(mark) }
                            }
                    }
                }
        }
        .onChange(of: isPinching) { _, isPinching in
            // Also reached when a call or a swipe breaks the pinch off.
            guard !isPinching else { return }
            lastPinch = .now
            shooting.endPinch()
        }
        .onChange(of: isDragging) { _, isDragging in
            // Also reached when a call or a second finger breaks the drag off.
            if !isDragging { shooting.endBrightnessDrag() }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: shooting.brightness == 0) { _, isNeutral in
            isNeutral && isDragging
        }
        .sensoryFeedback(.impact(weight: .light), trigger: isLocked) { _, isLocked in isLocked }
        .onChange(of: shooting.shotCount) {
            // The blink answers the finger at once. The photo that flies to its corner comes a moment later.
            isBlinking = true
            withAnimation(.easeOut(duration: 0.22).delay(0.03)) { isBlinking = false }
        }
    }

    private var spokenState: Text {
        let light = shooting.brightness.formatted(.number.precision(.fractionLength(1)).sign(strategy: .always()))
        return switch (isLocked, shooting.brightness == 0) {
        case (true, true): Text("Focus locked")
        case (true, false): Text("Focus locked, brightness \(light)")
        case (false, true): Text(verbatim: "")
        case (false, false): Text("Brightness \(light)")
        }
    }

    private func changeLight(_ direction: AccessibilityAdjustmentDirection) {
        Task { await shooting.stepBrightness(isUp: direction == .increment) }
    }

    private var isLocked: Bool { shooting.focus?.isLocked == true }

    private func focus(at location: CGPoint, in size: CGSize, locked: Bool) {
        let place = FramePoint(x: location.x / size.width, y: location.y / size.height)
        // Holding is about light and focus alone.
        if !locked { choose(place, isSecondTap(at: location)) }
        Task { await shooting.focus(at: place, locked: locked) }
    }

    /// Counted here, because a real double tap would make every single one wait.
    private func isSecondTap(at location: CGPoint) -> Bool {
        let previous = lastTap
        lastTap = (.now, location)
        guard let previous, previous.time.duration(to: .now) < shooting.tapTime else { return false }
        return hypot(location.x - previous.place.x, location.y - previous.place.y) < 44
    }

    /// Up is brighter, as on every camera, and sideways is another look, whichever way the phone is held.
    private func dragGesture(in size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 12)
            .updating($isDragging) { _, isDragging, _ in isDragging = true }
            .onChanged { value in
                let moved = hold.movement(
                    across: Double(value.translation.width),
                    down: Double(value.translation.height)
                )
                // A new drag. An old one that was broken off never said that it ended.
                if dragStart != value.startLocation {
                    dragStart = value.startLocation
                    dragUse = nil
                }
                // One finger that stays behind after a pinch is not a drag.
                if isPinching || lastPinch.map({ $0.duration(to: .now) < .seconds(0.3) }) == true {
                    dragUse = dragUse ?? .nothing
                }
                // Decided once, so that a hand that drifts sideways later still gets back to the middle.
                if dragUse == nil {
                    // Right after a tap the sun is there and asks to be moved, so a slanted drag means the light.
                    let slant = shooting.focus == nil ? 1.0 : 2.0
                    let isAboutLight =
                        abs(moved.down) * slant > abs(moved.across) || isLock(at: value.startLocation, in: size)
                    dragUse = isAboutLight ? .light(from: moved.down) : .look
                }
                guard case .light(let start) = dragUse else { return }
                shooting.dragBrightness(movedDown: (moved.down - start) / size.height)
            }
            .onEnded { value in
                defer { (dragUse, dragStart) = (nil, nil) }
                guard case .look = dragUse else { return }
                // Where the finger was heading counts too, so a short flick is enough. One that was taken back is none.
                let moved = across(value.translation)
                let heading = across(value.predictedEndTranslation)
                if abs(heading) > 70, moved * heading > 0 { swipe(heading < 0) }
            }
    }

    private func across(_ way: CGSize) -> Double {
        hold.movement(across: Double(way.width), down: Double(way.height)).across
    }

    /// A finger that has just locked the focus and moves on means the light, whichever way it slips first.
    private func isLock(at location: CGPoint, in size: CGSize) -> Bool {
        guard let mark = shooting.focus, mark.isLocked else { return false }
        return hypot(location.x - mark.point.x * size.width, location.y - mark.point.y * size.height) < 24
    }

    private enum DragUse {
        case light(from: Double)
        case look
        case nothing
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

    func makeCoordinator(converter: CoordinateSpaceConverter) -> HoldPolicy { HoldPolicy() }

    func makeUIGestureRecognizer(context: Context) -> UIGestureRecognizer {
        guard holds else { return UITapGestureRecognizer() }
        let recognizer = UILongPressGestureRecognizer()
        recognizer.minimumPressDuration = 0.5
        recognizer.delegate = context.coordinator
        return recognizer
    }

    /// Lets a drag go on after a hold, so locking and changing the light are one movement. A tap still loses.
    final class HoldPolicy: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizer(
            _ recognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
        ) -> Bool {
            !(other is UITapGestureRecognizer)
        }
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIGestureRecognizer, context: Context) {
        if recognizer.state == (holds ? .began : .ended) { action(context.converter.localLocation) }
    }
}

/// Shows where the camera is focusing. A lock keeps the mark and says so.
private struct FocusMarkView: View {
    let mark: ShootingModel.FocusMark
    let brightness: Double
    let hold: DeviceHold

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hasLanded = false

    var body: some View {
        EdgedRing()
            .frame(width: 72, height: 72)
            .overlay {
                if mark.isLocked {
                    Image(systemName: "lock.fill")
                        .font(.footnote)
                        .foregroundStyle(.white)
                        .background { Circle().fill(.black.opacity(Metrics.shade)).padding(-6) }
                }
            }
            .overlay(alignment: isNearTheRightEdge ? .leading : .trailing) {
                sun.offset(x: isNearTheRightEdge ? -30 : 30)
            }
            .scaleEffect(hasLanded || reduceMotion ? 1 : 1.35)
            .opacity(hasLanded ? 1 : 0)
            .onAppear { withAnimation(.snappy(duration: 0.22)) { hasLanded = true } }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private var isNearTheRightEdge: Bool { hold.fromScreen(mark.point).x > 0.75 }

    /// A small sun on a line. Where it sits on the line is how bright the photo gets.
    private var sun: some View {
        ZStack {
            EdgedLine(width: 2, height: 96).opacity(brightness == 0 ? 0.5 : 0.8)
            Image(systemName: "sun.max.fill")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.white)
                .background { Circle().fill(.black.opacity(Metrics.shade)).padding(-3) }
                .offset(y: -brightness / BrightnessDrag.limits.upperBound * 48)
        }
        .frame(width: 24)
    }
}
