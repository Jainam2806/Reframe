import CameraFeature
import CaptureKit
import MotionKit
import PhotoLibrary
import PhotoTips
import ReframeCore
import RenderKit
import SceneAnalysis
import SwiftUI
import UIKit

/// Creates the real services and hands them to the camera screen. Nothing else in the app knows which ones run.
@main
struct ReframeApp: App {
    @State private var model: CameraModel
    @State private var guide: GuideModel
    @State private var shooting: ShootingModel
    @State private var tips: TipModel
    @State private var timer = SelfTimer(voice: Voice())
    private let quickOpen = QuickOpen.shared
    private let version = ReframeApp.version
    @State private var reminder = EndReminder(version: ReframeApp.version, giver: EndNotice())

    private static let version = AppVersion(infoDictionary: Bundle.main.infoDictionary, profile: signingProfile)

    #if targetEnvironment(simulator)
        // The simulator has no camera, so it runs the same screens on a drawn scene.
        init() {
            let arguments = CommandLine.arguments
            Self.clearChoices(launchArguments: arguments)
            quickOpen.follow(launchArguments: arguments)
            let camera = SimulatedCamera(launchArguments: arguments)
            _model = State(initialValue: CameraModel(camera: camera))
            _tips = State(initialValue: TipModel(giver: SimulatedTipGiver(launchArguments: arguments)))
            let guide = GuideModel(
                gravity: SimulatedGravity(launchArguments: arguments),
                scene: SimulatedSceneSource(launchArguments: arguments),
                reader: SimulatedPhotoReader()
            )
            guide.follow(launchArguments: arguments)
            _guide = State(initialValue: guide)
            let shooting = ShootingModel(
                camera: camera,
                saver: SimulatedPhotoSaver(launchArguments: arguments),
                finisher: PhotoFinisher(),
                eyes: SimulatedEyeReader(launchArguments: arguments)
            )
            // `--marks=stay` keeps the mark of a tap on the screen, and what is offered after a photo.
            if arguments.contains("--marks=stay") {
                (shooting.markTime, shooting.tapTime) = (.seconds(60), .seconds(3))
                guide.lessonTime = .seconds(40)
            }
            _shooting = State(initialValue: shooting)
        }

        private var picture: some View { StillLookPreview { SimulatedScene(aside: SimulatedSceneSource.aside) } }

        private static var signingProfile: Data? { Data.simulatedProfile(launchArguments: CommandLine.arguments) }
    #else
        private let camera: CameraSession

        init() {
            // Not a place that is backed up, so this stays on the phone.
            let telemetry = Telemetry(
                folder: .cachesDirectory.appending(path: "Measurements"),
                about: "Reframe \(version.label)"
            )
            let finisher = PhotoFinisher {
                await MainActor.run { UIApplication.shared.applicationState == .background }
            }
            let camera = CameraSession(telemetry: telemetry) { SystemPhotos.isAllowedNow }
            self.camera = camera
            _model = State(initialValue: CameraModel(camera: camera))
            _tips = State(initialValue: TipModel(giver: LiveTipGiver(camera: camera, telemetry: telemetry)))
            let scene = LiveSceneSource(camera: camera, telemetry: telemetry)
            _guide = State(
                initialValue: GuideModel(
                    gravity: MotionGravitySource(),
                    scene: scene,
                    reader: StillReader(),
                    telemetry: telemetry
                )
            )
            _shooting = State(
                initialValue: ShootingModel(
                    camera: camera,
                    saver: PhotoKeeper(
                        library: SystemPhotos(),
                        finisher: finisher,
                        folder: .applicationSupportDirectory.appending(path: "Outbox", directoryHint: .isDirectory)
                    ),
                    finisher: finisher,
                    eyes: scene,
                    places: PlaceFinder()
                ) {
                    BackgroundTime.begin("Saving a photo")
                }
            )
        }

        private var picture: some View { LivePicture(camera: camera) }

        private static var signingProfile: Data? {
            Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision")
                .flatMap { try? Data(contentsOf: $0) }
        }
    #endif

    var body: some Scene {
        WindowGroup {
            CameraScreen(
                model: model,
                guide: guide,
                shooting: shooting,
                tips: tips,
                timer: timer,
                quickOpen: quickOpen,
                version: version,
                reminder: reminder
            ) {
                picture
            }
        }
    }
}
