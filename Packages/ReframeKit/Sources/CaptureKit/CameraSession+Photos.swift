@preconcurrency import AVFoundation
import ReframeCore

/// Taking photos.
extension CameraSession {
    public func prepareToFinishPhotos(_ isOn: Bool) async {
        // Nobody waits for this, so it does not get in the way of a photo.
        await shotsAreDone()
        deliverWholePhotos(isOn)
    }

    private func deliverWholePhotos(_ isOn: Bool) {
        finishesPhotos = isOn
        guard input != nil, photoOutput.isAutoDeferredPhotoDeliveryEnabled != canDeferDelivery else { return }
        session.beginConfiguration()
        updateDeferredDelivery()
        session.commitConfiguration()
    }

    public func takePhoto(flash: FlashSetting, whole: Bool) async throws(CaptureError) -> CapturedPhoto {
        telemetry.shutterPressed()
        // Without a pause up to the photo, or a stop could slip in between.
        deliverWholePhotos(whole)
        guard session.isRunning, let connection = photoOutput.connection(with: .video), connection.isActive else {
            throw .notReady
        }
        if let angle = rotation?.videoRotationAngleForHorizonLevelCapture,
            connection.isVideoRotationAngleSupported(angle)
        {
            connection.videoRotationAngle = angle
        }

        let settings = photoSettings(flash: flash)
        let (results, finish) = AsyncStream<CapturedPhoto?>.makeStream()
        let receiver = PhotoReceiver(telemetry: telemetry) { photo in
            finish.yield(photo)
            finish.finish()
        }
        receivers[settings.uniqueID] = receiver
        defer { finishShot(settings.uniqueID) }
        photoOutput.capturePhoto(with: settings, delegate: receiver)
        for await result in results {
            if let result { return result }
        }
        throw .failed
    }

    /// Waits for photos that are still being made. Stopping or switching the camera would lose them.
    func shotsAreDone() async {
        guard !receivers.isEmpty else { return }
        await withCheckedContinuation { waitingForShots.append($0) }
    }

    private func finishShot(_ number: Int64) {
        receivers[number] = nil
        guard receivers.isEmpty else { return }
        for waiting in waitingForShots { waiting.resume() }
        waitingForShots = []
    }

    private func photoSettings(flash: FlashSetting) -> AVCapturePhotoSettings {
        let settings =
            photoOutput.availablePhotoCodecTypes.contains(.hevc)
            ? AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.hevc])
            : AVCapturePhotoSettings()
        settings.maxPhotoDimensions = photoOutput.maxPhotoDimensions
        settings.photoQualityPrioritization = .quality
        let mode: AVCaptureDevice.FlashMode =
            switch flash {
            case .auto: .auto
            case .on: .on
            case .off: .off
            }
        if photoOutput.supportedFlashModes.contains(mode) { settings.flashMode = mode }
        if let format = settings.availablePreviewPhotoPixelFormatTypes.first {
            settings.previewPhotoFormat = [
                kCVPixelBufferPixelFormatTypeKey as String: format,
                kCVPixelBufferWidthKey as String: 512,
                kCVPixelBufferHeightKey as String: 512,
            ]
        }
        return settings
    }
}
