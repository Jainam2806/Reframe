#if targetEnvironment(simulator)
    import CameraFeature
    import Foundation
    import ReframeCore

    // UI tests open the app in a given state with these launch arguments.

    extension ReframeApp {
        /// `--fresh` forgets every setting from an earlier start.
        static func clearChoices(launchArguments: [String]) {
            guard launchArguments.contains("--fresh"), let name = Bundle.main.bundleIdentifier else { return }
            UserDefaults.standard.removePersistentDomain(forName: name)
        }
    }

    extension Data {
        /// `--ends=soon` acts as if the app had been signed with a free Apple ID nearly a week ago.
        static func simulatedProfile(launchArguments: [String]) -> Data? {
            guard launchArguments.contains("--ends=soon") else { return nil }
            let values = ["ExpirationDate": Date.now.addingTimeInterval(40 * 3_600)]
            return try? PropertyListSerialization.data(fromPropertyList: values, format: .xml, options: 0)
        }
    }

    extension GuideModel {
        /// `--copy=photo` acts as if a photo had been picked to frame like, and `--edit=photo` as if one had been
        /// picked to change.
        func follow(launchArguments: [String]) {
            if launchArguments.contains("--edit=photo") { Task { await openOlder { SimulatedPhotoReader.photo } } }
            guard launchArguments.contains("--copy=photo") else { return }
            Task { await copyFraming { SimulatedPhotoReader.photo } }
        }
    }

    extension QuickOpen {
        /// `--open=selfie` acts as if the Action button had asked for the front camera.
        func follow(launchArguments: [String]) {
            if launchArguments.contains("--open=selfie") { ask(for: .front) }
        }
    }

    extension SimulatedCamera {
        /// `--camera=not-asked`, `--camera=denied` or `--camera=broken`.
        init(launchArguments: [String]) {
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

    extension SimulatedGravity {
        /// `--tilt=4` turns the phone four degrees clockwise. `--tilt=-90` holds it sideways.
        init(launchArguments: [String]) {
            let tilt = launchArguments.lazy
                .filter { $0.hasPrefix("--tilt=") }
                .compactMap { Double($0.dropFirst("--tilt=".count)) }
                .first
            let radians = (tilt ?? 0) * .pi / 180
            self.init(Gravity(x: sin(radians), y: -cos(radians), z: 0))
        }
    }

    extension SimulatedSceneSource {
        /// `--scene=lined-up`, `--scene=arriving`, `--scene=product`, `--scene=close` or `--scene=empty`.
        init(launchArguments: [String]) {
            if launchArguments.contains("--scene=lined-up") {
                self = .linedUp
            } else if launchArguments.contains("--scene=arriving") {
                self = .arriving
            } else if launchArguments.contains("--scene=product") {
                self = .product
            } else if launchArguments.contains("--scene=close") {
                self = .close
            } else if launchArguments.contains("--scene=empty") {
                self = .empty
            } else {
                self.init()
            }
        }
    }

    extension SimulatedEyeReader {
        /// `--eyes=closed` has somebody blink in every photo.
        init(launchArguments: [String]) { self.init(blinks: launchArguments.contains("--eyes=closed")) }
    }

    extension SimulatedTipGiver {
        /// `--tips=none` is a phone without the language model.
        init(launchArguments: [String]) {
            self.init(isAvailable: !launchArguments.contains("--tips=none"))
        }
    }

    extension SimulatedPhotoSaver {
        /// `--photos=denied` acts as if adding to Photos was not allowed. With `--waiting=3`, that many photos are left
        /// from before.
        init(launchArguments: [String]) {
            var waiting = WaitingShots()
            waiting.isNotAllowed = launchArguments.contains("--photos=denied")
            if launchArguments.contains("--waiting=3") { waiting.left = 3 }
            self.init(error: waiting.isNotAllowed ? .notAllowed : nil, waiting: waiting)
        }
    }
#endif
