import CameraFeature
import CaptureKit
import ReframeCore
import SwiftUI

@main
struct ReframeApp: App {
    private let version = AppVersion(infoDictionary: Bundle.main.infoDictionary)

    #if targetEnvironment(simulator)
        // The simulator has no camera, so it runs the same screens on a drawn scene.
        @State private var model = CameraModel(camera: SimulatedCamera(launchArguments: CommandLine.arguments))
    #else
        private let camera: CameraSession
        @State private var model: CameraModel

        init() {
            let camera = CameraSession()
            self.camera = camera
            _model = State(initialValue: CameraModel(camera: camera))
        }
    #endif

    var body: some Scene {
        WindowGroup {
            CameraScreen(model: model, version: version) {
                #if targetEnvironment(simulator)
                    SimulatedScene()
                #else
                    CameraPreview(source: camera.preview)
                #endif
            }
        }
    }
}

#if targetEnvironment(simulator)
    extension SimulatedCamera {
        /// Lets UI tests open the app in a given state, for example `--camera=denied`.
        fileprivate init(launchArguments: [String]) {
            if launchArguments.contains("--camera=not-asked") {
                self.init(permission: .notAsked)
            } else if launchArguments.contains("--camera=denied") {
                self.init(permission: .denied)
            } else if launchArguments.contains("--camera=broken") {
                self.init(startError: .cannotConfigure)
            } else {
                self.init()
            }
        }
    }
#endif
