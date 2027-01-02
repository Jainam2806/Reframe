@preconcurrency import AVFoundation
import ReframeCore

/// Choosing a camera and connecting it.
extension CameraSession {
    func configure() throws(CameraError) {
        guard let device = Self.bestCamera(on: .back) else { throw .noCamera }

        // One commit for everything, because each one delays the first picture.
        session.beginConfiguration()
        defer { session.commitConfiguration() }

        session.sessionPreset = .photo
        try use(device)
        guard session.canAddOutput(photoOutput) else { throw .cannotConfigure }
        session.addOutput(photoOutput)
        preparePhotoOutput(for: device)
        addFrameOutput()
        addFocusOutput()
        listenToFocus()
    }

    /// Small frames for the guidance. Without them the camera still takes photos, so a refusal is no error.
    private func addFrameOutput() {
        guard session.canAddOutput(frameOutput) else { return }
        frameOutput.alwaysDiscardsLateVideoFrames = true
        frameOutput.setSampleBufferDelegate(relay, queue: frameQueue)
        session.addOutput(frameOutput)
        keepFramesAsTheyCome()
        // The picture comes first. Guidance can start a moment later.
        if frameOutput.isDeferredStartSupported { frameOutput.isDeferredStartEnabled = true }
    }

    /// The system turns the frames of newer front cameras, which costs power on each one. Reframe turns them itself.
    /// Every change of camera makes a new connection, so this has to be said again.
    private func keepFramesAsTheyCome() {
        guard let connection = frameOutput.connection(with: .video), connection.isVideoRotationAngleSupported(0) else {
            return
        }
        connection.videoRotationAngle = 0
    }

    /// Frames for one listener. Nothing is copied or kept while nobody listens.
    public nonisolated func frames(for purpose: FramePurpose) -> AsyncStream<VideoFrame> {
        relay.frames(for: purpose)
    }

    /// Seconds between two frames, or nil to pause them.
    public nonisolated func setAnalysisInterval(_ interval: Double?) { relay.setInterval(interval) }

    func use(_ device: AVCaptureDevice) throws(CameraError) {
        guard let input = try? AVCaptureDeviceInput(device: device) else { throw .cannotConfigure }
        let previous = self.input
        if let previous { session.removeInput(previous) }
        guard session.canAddInput(input) else {
            if let previous, session.canAddInput(previous) { session.addInput(previous) }
            throw .cannotConfigure
        }
        session.addInput(input)
        self.input = input
        keepFramesAsTheyCome()
        followRotation(of: device)
        startAtMainLens(device)
        offerControls(for: device)
    }

    /// Prefers a multi-lens camera, so zooming moves between lenses smoothly.
    static func bestCamera(on side: CameraSide) -> AVCaptureDevice? {
        AVCaptureDevice.DiscoverySession(
            deviceTypes: [
                .builtInTripleCamera, .builtInDualWideCamera, .builtInDualCamera, .builtInWideAngleCamera,
                .builtInUltraWideCamera,
            ],
            mediaType: .video,
            position: side == .back ? .back : .front
        ).devices.first
    }

    func preparePhotoOutput(for device: AVCaptureDevice) {
        photoOutput.maxPhotoQualityPrioritization = .quality
        setPhotoSize(for: device)
        correctWideFaces()
        // Shots are taken from just before the press, may overlap, and finish processing in Photos.
        if photoOutput.isResponsiveCaptureSupported { photoOutput.isResponsiveCaptureEnabled = true }
        if photoOutput.isFastCapturePrioritizationSupported { photoOutput.isFastCapturePrioritizationEnabled = true }
        updateDeferredDelivery()
    }

    /// Call after every change is through, because a camera may only then have its final format. Most of the time
    /// nothing is left to do, and then it costs nothing.
    func settle(on device: AVCaptureDevice) {
        setPhotoSize(for: device)
        correctWideFaces()
        listenToFocus()
    }

    /// Faces near the edge of a wide photo are pulled apart. This puts them right, as Apple's own app does.
    private func correctWideFaces() {
        let isOffered = photoOutput.isContentAwareDistortionCorrectionSupported
        guard photoOutput.isContentAwareDistortionCorrectionEnabled != isOffered else { return }
        photoOutput.isContentAwareDistortionCorrectionEnabled = isOffered
        telemetry.log("wide faces are put right: \(isOffered)")
    }

    private func setPhotoSize(for device: AVCaptureDevice) {
        guard let size = Self.photoSize(for: device) else { return }
        let current = photoOutput.maxPhotoDimensions
        guard size.width != current.width || size.height != current.height else { return }
        photoOutput.maxPhotoDimensions = size
        telemetry.log("photo size \(size.width) x \(size.height)")
    }

    /// Photos finishes quick versions later, but only when Reframe may add them.
    private var canDeferDelivery: Bool {
        photoOutput.isAutoDeferredPhotoDeliverySupported && canFinishPhotosLater() && !finishesPhotos
    }

    var needsOtherDelivery: Bool {
        input != nil && photoOutput.isAutoDeferredPhotoDeliveryEnabled != canDeferDelivery
    }

    func updateDeferredDelivery() {
        guard photoOutput.isAutoDeferredPhotoDeliveryEnabled != canDeferDelivery else { return }
        photoOutput.isAutoDeferredPhotoDeliveryEnabled = canDeferDelivery
    }

    /// 24 megapixels where the camera offers it, like Apple's own app. 48 would double the file for little gain.
    ///
    /// The system only makes 24 when Photos finishes the photo later. A photo with a look is needed at once, so it
    /// comes out at 12, still from several frames. See ADR 6.
    private static func photoSize(for device: AVCaptureDevice) -> CMVideoDimensions? {
        let sizes = device.activeFormat.supportedMaxPhotoDimensions
        func pixels(_ size: CMVideoDimensions) -> Int { Int(size.width) * Int(size.height) }
        let sensible = sizes.filter { pixels($0) <= 26_000_000 }
        return (sensible.isEmpty ? sizes : sensible).max { pixels($0) < pixels($1) }
    }

    /// The screen never turns, so each camera has one fixed angle on it.
    ///
    /// The back sensors lie on their side. Some front sensors stand upright, so for those the system has to say.
    private func followRotation(of device: AVCaptureDevice) {
        let shown = session.connections.first { $0.videoPreviewLayer != nil }
        let rotation = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: shown?.videoPreviewLayer)
        self.rotation = rotation
        uprightAngle =
            device.position == .front && shown != nil ? Double(rotation.videoRotationAngleForHorizonLevelPreview) : 90
        if let shown, shown.isVideoRotationAngleSupported(uprightAngle) { shown.videoRotationAngle = uprightAngle }
        relay.setCamera(
            side: device.position == .front ? .front : .back,
            angle: uprightAngle,
            mainLensFactor: Self.mainLensFactor(of: device),
            focusesClose: Self.focusesClose(device)
        )
    }

    private func startAtMainLens(_ device: AVCaptureDevice) {
        let factor = CGFloat(Self.mainLensFactor(of: device))
        // A failed lock only means the view starts wider than usual, so the camera still opens.
        withLock(on: device) { $0.videoZoomFactor = min(factor, $0.maxAvailableVideoZoomFactor) }
    }

    /// An ultra wide lens that can focus is what iPhones use for macro photos.
    static func focusesClose(_ device: AVCaptureDevice) -> Bool {
        device.constituentDevices.contains {
            $0.deviceType == .builtInUltraWideCamera && $0.isFocusModeSupported(.continuousAutoFocus)
        }
    }

    static func mainLensFactor(of device: AVCaptureDevice) -> Double {
        LensZoom.mainLensFactor(
            startsAtUltraWide: startsAtUltraWide(device),
            switchOverFactors: device.virtualDeviceSwitchOverVideoZoomFactors.map(\.doubleValue)
        )
    }

    static func startsAtUltraWide(_ device: AVCaptureDevice) -> Bool {
        device.constituentDevices.first?.deviceType == .builtInUltraWideCamera
    }

    func withLock(on device: AVCaptureDevice, _ change: (AVCaptureDevice) -> Void) {
        guard (try? device.lockForConfiguration()) != nil else { return }
        change(device)
        device.unlockForConfiguration()
    }
}
