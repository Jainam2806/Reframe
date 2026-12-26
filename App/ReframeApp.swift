import CameraFeature
import CaptureKit
import MotionKit
import PhotoLibrary
import ReframeCore
import SceneAnalysis
import SwiftUI

/// Creates the real services and hands them to the camera screen. Nothing else in the app knows which ones run.
@main
struct ReframeApp: App {
    @State private var model: CameraModel
    @State private var guide: GuideModel
    @State private var shooting: ShootingModel
    private let version = AppVersion(infoDictionary: Bundle.main.infoDictionary)

    #if targetEnvironment(simulator)
        // The simulator has no camera, so it runs the same screens on a drawn scene.
        init() {
            let arguments = CommandLine.arguments
            Self.clearChoices(launchArguments: arguments)
            let camera = SimulatedCamera(launchArguments: arguments)
            _model = State(initialValue: CameraModel(camera: camera))
            _guide = State(
                initialValue: GuideModel(
                    gravity: SimulatedGravity(launchArguments: arguments),
                    scene: SimulatedSceneSource(launchArguments: arguments)
                )
            )
            _shooting = State(
                initialValue: ShootingModel(camera: camera, saver: SimulatedPhotoSaver(launchArguments: arguments))
            )
        }

        private var picture: some View { SimulatedScene() }
    #else
        private let camera: CameraSession

        init() {
            let telemetry = Telemetry()
            let camera = CameraSession(telemetry: telemetry) { PhotoKeeper.isAllowedNow }
            self.camera = camera
            _model = State(initialValue: CameraModel(camera: camera))
            _guide = State(
                initialValue: GuideModel(
                    gravity: MotionGravitySource(),
                    scene: LiveSceneSource(camera: camera, telemetry: telemetry),
                    telemetry: telemetry
                )
            )
            _shooting = State(
                initialValue: ShootingModel(camera: camera, saver: PhotoKeeper()) {
                    BackgroundTime.begin("Saving a photo")
                }
            )
        }

        private var picture: some View { CameraPreview(source: camera.preview) }
    #endif

    var body: some Scene {
        WindowGroup {
            CameraScreen(model: model, guide: guide, shooting: shooting, version: version) { picture }
        }
    }
}
