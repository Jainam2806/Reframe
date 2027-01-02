@preconcurrency import AVFoundation
import ReframeCore

/// Sharpness and light for the place that somebody tapped.
extension CameraSession {
    public func focus(at point: FramePoint?, locked: Bool) {
        focusReset?.cancel()
        focusReset = nil
        guard let device = input?.device else { return }
        let sensor = SensorMap.sensorPoint(
            for: point ?? .centre,
            angle: uprightAngle,
            isMirrored: device.position == .front
        )
        let place = CGPoint(x: sensor.x, y: sensor.y)
        let once = point != nil
        let follows = once && !locked && canFollowFocus(of: device)
        withLock(on: device) { device in
            if device.isFocusPointOfInterestSupported { device.focusPointOfInterest = place }
            if device.isContinuousAutoFocusTrackingEnabled != follows {
                device.isContinuousAutoFocusTrackingEnabled = follows
            }
            let focus: AVCaptureDevice.FocusMode = once && !follows ? .autoFocus : .continuousAutoFocus
            if device.isFocusModeSupported(focus) { device.focusMode = focus }
            if device.isExposurePointOfInterestSupported { device.exposurePointOfInterest = place }
            let exposure: AVCaptureDevice.ExposureMode = locked ? .autoExpose : .continuousAutoExposure
            if device.isExposureModeSupported(exposure) { device.exposureMode = exposure }
            device.setExposureTargetBias(0, completionHandler: nil)
        }
        // Only here and not while somebody changes the light, because light is a change too.
        watchForMovement(once && !locked && !follows)
        isFocusLocked = once && locked
        guard once, !locked else { return }
        goBackToAutomaticLater()
    }

    /// A tap is about this shot. After a while the camera looks after itself again.
    func goBackToAutomaticLater() { goBackToAutomatic(in: .seconds(8)) }

    /// Whoever follows the advice and steps closer after a tap would be out of focus where the camera focuses only
    /// once. So it looks after itself as soon as the picture has changed.
    func pictureHasMoved() {
        guard focusReset != nil, !isFocusLocked else { return }
        // It is said again and again while somebody walks.
        watchForMovement(false)
        goBackToAutomatic(in: .seconds(1))
    }

    private func watchForMovement(_ isOn: Bool) {
        guard let device = input?.device else { return }
        withLock(on: device) { $0.isSubjectAreaChangeMonitoringEnabled = isOn }
    }

    private func goBackToAutomatic(in time: Duration) {
        focusReset?.cancel()
        focusReset = Task { [weak self] in
            try? await Task.sleep(for: time)
            guard !Task.isCancelled else { return }
            await self?.goBackToAutomatic()
        }
    }

    private func goBackToAutomatic() {
        focusReset = nil
        guard let device = input?.device else { return }
        guard device.exposureTargetBias != 0 else { return focus(at: nil, locked: false) }
        // The light was somebody's choice and stays. Only the sharpness follows the scene again.
        withLock(on: device) { device in
            device.isSubjectAreaChangeMonitoringEnabled = false
            if device.isContinuousAutoFocusTrackingEnabled { device.isContinuousAutoFocusTrackingEnabled = false }
            if device.isFocusModeSupported(.continuousAutoFocus) { device.focusMode = .continuousAutoFocus }
        }
    }

    // MARK: - Focus that follows

    /// The camera can keep whoever was tapped in focus while they or the phone move. It only does so when somebody
    /// listens to where they are. Reframe has no use for that, because it follows people itself.
    func addFocusOutput() {
        guard session.canAddOutput(focusOutput) else { return }
        session.addOutput(focusOutput)
        // The camera starts the guidance and the photos only after every output that is not put off has sent something,
        // and this one has nothing to send before the first tap.
        guard focusOutput.isDeferredStartSupported else {
            session.removeOutput(focusOutput)
            return telemetry.log("focus cannot follow without holding up the start")
        }
        focusOutput.isDeferredStartEnabled = true
        focusOutput.setMetadataObjectsDelegate(focusListener, queue: frameQueue)
    }

    /// Call after every change of camera, because each one offers something else, and again once the change is through.
    func listenToFocus() {
        let offered = focusOutput.availableMetadataObjectTypes.contains(.focusTrackedObject)
        let wanted: [AVMetadataObject.ObjectType] = offered ? [.focusTrackedObject] : []
        guard focusOutput.metadataObjectTypes != wanted else { return }
        focusOutput.metadataObjectTypes = wanted
        telemetry.log("focus can follow: \(offered)")
    }

    private func canFollowFocus(of device: AVCaptureDevice) -> Bool {
        device.activeFormat.isContinuousAutoFocusTrackingSupported
            && focusOutput.metadataObjectTypes.contains(.focusTrackedObject)
    }
}

/// The output wants a listener.
final class FocusListener: NSObject, AVCaptureMetadataOutputObjectsDelegate {
    func metadataOutput(
        _ output: AVCaptureMetadataOutput,
        didOutput metadataObjects: [AVMetadataObject],
        from connection: AVCaptureConnection
    ) {}
}
