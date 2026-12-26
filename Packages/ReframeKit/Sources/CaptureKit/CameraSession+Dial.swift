@preconcurrency import AVFoundation
import ReframeCore

/// The Camera Control on the side of the iPhone: zoom, brightness and the looks under one finger.
extension CameraSession {
    public func offerLooks(_ names: [String], selected: Int) {
        let hasNewNames = names != lookNames
        lookNames = names
        selectedLook = selected
        guard session.supportsControls, let device = input?.device else { return }
        if hasNewNames || lookPicker == nil {
            // Or the old one would have the last word about the selection.
            lookPicker = nil
            session.beginConfiguration()
            offerControls(for: device)
            session.commitConfiguration()
        } else if names.indices.contains(selected), lookPicker?.selectedIndex != selected {
            lookPicker?.selectedIndex = selected
        }
    }

    public func enableDial(_ isOn: Bool) {
        isDialOn = isOn
        for control in session.controls { control.isEnabled = isOn }
    }

    public func waitWithFocus() {
        if focusReset != nil, !isFocusLocked { goBackToAutomaticLater() }
    }

    /// Makes new controls, because each one belongs to one camera. Call while the session is being configured.
    func offerControls(for device: AVCaptureDevice) {
        guard session.supportsControls else { return }
        for control in session.controls { session.removeControl(control) }
        // Another camera goes on with the look that the last one had.
        if let lookPicker { selectedLook = lookPicker.selectedIndex }
        lookPicker = nil
        let turned = dialRelay.turned
        var controls: [AVCaptureControl] = [
            AVCaptureSystemZoomSlider(device: device) { turned.yield(.zoom(factor: Double($0))) },
            AVCaptureSystemExposureBiasSlider(device: device) { turned.yield(.brightness(stops: Double($0))) },
        ]
        if lookNames.indices.contains(selectedLook) {
            let picker = AVCaptureIndexPicker(
                String(localized: "Looks"),
                symbolName: "camera.filters",
                localizedIndexTitles: lookNames
            )
            // The same queue as this actor, so the actor may set the selection too.
            picker.setActionQueue(queue) { turned.yield(.look(index: $0)) }
            picker.selectedIndex = selectedLook
            lookPicker = picker
            controls.append(picker)
        }
        for control in controls where session.canAddControl(control) {
            control.isEnabled = isDialOn
            session.addControl(control)
        }
        // Without a delegate the system shows none of them.
        session.setControlsDelegate(dialRelay, queue: queue)
    }
}

/// Passes on what the Camera Control does.
final class DialRelay: NSObject, AVCaptureSessionControlsDelegate {
    let turned: AsyncStream<DialChange>.Continuation

    init(turned: AsyncStream<DialChange>.Continuation) { self.turned = turned }

    deinit { turned.finish() }

    func sessionControlsDidBecomeActive(_ session: AVCaptureSession) {}

    func sessionControlsWillEnterFullscreenAppearance(_ session: AVCaptureSession) { turned.yield(.isOpen(true)) }

    func sessionControlsWillExitFullscreenAppearance(_ session: AVCaptureSession) { turned.yield(.isOpen(false)) }

    func sessionControlsDidBecomeInactive(_ session: AVCaptureSession) { turned.yield(.isOpen(false)) }
}
