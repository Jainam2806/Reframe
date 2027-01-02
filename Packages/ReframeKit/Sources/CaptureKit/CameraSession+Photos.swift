@preconcurrency import AVFoundation
import ReframeCore

/// Taking photos.
extension CameraSession {
    public func prepareToFinishPhotos(_ isOn: Bool) async {
        // Nobody waits for this, so it does not get in the way of a photo.
        await shotsAreDone()
        finishesPhotos = isOn
        changeDelivery()
    }

    /// Rebuilds a part of the camera, which would lose every photo that is still being made.
    private func changeDelivery() {
        guard receivers.isEmpty, needsOtherDelivery else { return }
        session.beginConfiguration()
        updateDeferredDelivery()
        session.commitConfiguration()
    }

    public func takePhoto(
        flash: FlashSetting,
        whole: Bool,
        mirrored: Bool
    ) async throws(CaptureError) -> CapturedPhoto {
        telemetry.shutterPressed()
        finishesPhotos = whole
        // A photo with a look can't be a quick version, so it waits for the ones before it. One without a look does not
        // have to wait: it comes out whole this once, and the moment is not missed.
        while whole, needsOtherDelivery, !receivers.isEmpty {
            // Once for each round. Several waiting photos go together as soon as the camera is ready for them.
            await shotsHaveStopped()
            finishesPhotos = whole
        }
        // Without a pause up to the photo, or a stop could slip in between.
        changeDelivery()
        guard session.isRunning, let connection = photoOutput.connection(with: .video), connection.isActive else {
            throw .notReady
        }
        if let angle = rotation?.videoRotationAngleForHorizonLevelCapture,
            connection.isVideoRotationAngleSupported(angle)
        {
            connection.videoRotationAngle = angle
        }
        mirror(connection, mirrored && input?.device.position == .front)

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

    /// The file only gets a note that it is a mirror picture, as with the angle. Nothing is computed again.
    private func mirror(_ connection: AVCaptureConnection, _ isOn: Bool) {
        guard connection.isVideoMirroringSupported else { return }
        // Setting it while the system decides would end the app.
        if connection.automaticallyAdjustsVideoMirroring { connection.automaticallyAdjustsVideoMirroring = false }
        if connection.isVideoMirrored != isOn { connection.isVideoMirrored = isOn }
    }

    /// Waits for photos that are still being made. Stopping or switching the camera would lose them.
    func shotsAreDone() async {
        // Another photo can begin between the last one and the end of this wait.
        while !receivers.isEmpty { await shotsHaveStopped() }
    }

    private func shotsHaveStopped() async {
        await withCheckedContinuation { waitingForShots.append($0) }
    }

    private func finishShot(_ number: Int64) {
        receivers[number] = nil
        guard receivers.isEmpty else { return }
        // A change that had to wait for these photos happens now, and not at the next press.
        if waitingForShots.isEmpty, needsOtherDelivery { Task { changeDelivery() } }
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
        if photoOutput.isContentAwareDistortionCorrectionEnabled {
            settings.isAutoContentAwareDistortionCorrectionEnabled = true
        }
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
