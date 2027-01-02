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
        try change(to: device)
        // After the change is through, because only then the new camera has its final format.
        settle(on: device)
        return abilities()
    }

    private func change(to device: AVCaptureDevice) throws(CameraError) {
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        try use(device)
        preparePhotoOutput(for: device)
        listenToFocus()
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

    public func brighten(by stops: Double) {
        guard let device = input?.device else { return }
        let bias = min(max(Float(stops), device.minExposureTargetBias), device.maxExposureTargetBias)
        withLock(on: device) { $0.setExposureTargetBias(bias, completionHandler: nil) }
        // Someone who is still changing the light is not done with this shot.
        waitWithFocus()
    }

    public func signal() async {
        guard let device = input?.device, device.hasTorch, device.isTorchAvailable else { return }
        withLock(on: device) { try? $0.setTorchModeOn(level: 0.4) }
        try? await Task.sleep(for: .milliseconds(90))
        withLock(on: device) { $0.torchMode = .off }
    }
}
