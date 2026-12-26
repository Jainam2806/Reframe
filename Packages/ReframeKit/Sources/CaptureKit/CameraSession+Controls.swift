@preconcurrency import AVFoundation
import ReframeCore

/// Aiming and zooming.
extension CameraSession {
    public func abilities() -> CameraAbilities {
        guard let device = input?.device else { return CameraAbilities() }
        let main = Self.mainLensFactor(of: device)
        // Past about 15x there is little left to see.
        let maximum = min(Double(device.maxAvailableVideoZoomFactor), main * 15)
        return CameraAbilities(
            side: device.position == .front ? .front : .back,
            stops: LensZoom.stops(
                startsAtUltraWide: Self.startsAtUltraWide(device),
                switchOverFactors: device.virtualDeviceSwitchOverVideoZoomFactors.map(\.doubleValue),
                sharpCropFactors: device.activeFormat.secondaryNativeResolutionZoomFactors.map { Double($0) },
                maximum: maximum
            ),
            hasFlash: device.hasFlash,
            mainLensFactor: main,
            maximumFactor: maximum
        )
    }

    public func switchSide() async throws(CameraError) -> CameraAbilities {
        await shotsAreDone()
        let side: CameraSide = input?.device.position == .front ? .back : .front
        guard let device = Self.bestCamera(on: side) else { throw .noCamera }
        focusReset?.cancel()
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        try use(device)
        preparePhotoOutput(for: device)
        return abilities()
    }

    public func zoom(toFactor factor: Double, smoothly: Bool) {
        guard let device = input?.device else { return }
        withLock(on: device) { device in
            let allowed = min(
                max(CGFloat(factor), device.minAvailableVideoZoomFactor),
                device.maxAvailableVideoZoomFactor
            )
            if smoothly {
                device.ramp(toVideoZoomFactor: allowed, withRate: 12)
            } else {
                device.cancelVideoZoomRamp()
                device.videoZoomFactor = allowed
            }
        }
    }

    public func focus(at point: FramePoint?, locked: Bool) {
        focusReset?.cancel()
        guard let device = input?.device else { return }
        let sensor = SensorMap.sensorPoint(
            for: point ?? .centre,
            angle: uprightAngle,
            isMirrored: device.position == .front
        )
        let place = CGPoint(x: sensor.x, y: sensor.y)
        let once = point != nil
        withLock(on: device) { device in
            if device.isFocusPointOfInterestSupported { device.focusPointOfInterest = place }
            let focus: AVCaptureDevice.FocusMode = once ? .autoFocus : .continuousAutoFocus
            if device.isFocusModeSupported(focus) { device.focusMode = focus }
            if device.isExposurePointOfInterestSupported { device.exposurePointOfInterest = place }
            let exposure: AVCaptureDevice.ExposureMode = locked ? .autoExpose : .continuousAutoExposure
            if device.isExposureModeSupported(exposure) { device.exposureMode = exposure }
        }
        guard once, !locked else { return }
        // A tap is about this shot. After a while the camera looks after itself again.
        focusReset = Task { [weak self] in
            try? await Task.sleep(for: .seconds(8))
            guard !Task.isCancelled else { return }
            await self?.focus(at: nil, locked: false)
        }
    }
}
