import ReframeCore

/// The words for each phase that needs some. Kept apart from the view so tests can read them.
struct PhaseMessage: Equatable {
    enum Action: Equatable {
        case askForCamera
        case openSettings
        case tryAgain
    }

    struct Button: Equatable {
        let label: String
        let action: Action
    }

    let symbol: String
    let title: String
    let detail: String
    var button: Button?
    /// For VoiceOver, where the title talks about something to look at.
    var spoken: String?

    var spokenTitle: String { spoken ?? title }
}

extension PhaseMessage {
    /// Nil when the camera picture speaks for itself.
    init?(_ phase: CameraPhase) {
        switch phase {
        case .checking, .starting, .live, .paused:
            return nil
        case .explainingPermission:
            self.init(
                symbol: "camera.viewfinder",
                title: "Follow the ring. Shoot on “Now”.",
                detail: "Reframe looks through your camera to help you frame. The picture stays on this iPhone.",
                button: Button(label: "Continue", action: .askForCamera),
                spoken: "Reframe says where to aim, and when to take the photo"
            )
        case .blocked(.denied):
            self.init(
                symbol: "camera",
                title: "The camera is off for Reframe",
                detail: "Turn on Camera in Settings and come back. Reframe needs it to show you anything.",
                button: Button(label: "Open Settings", action: .openSettings)
            )
        case .blocked(.restricted):
            self.init(
                symbol: "lock",
                title: "The camera is locked on this iPhone",
                detail: "Screen Time or a work profile is blocking it. Whoever manages that can allow the camera."
            )
        case .interrupted(let reason):
            self.init(reason)
        case .failed(.noCamera):
            self.init(
                symbol: "camera",
                title: "No camera found",
                detail: "Reframe needs an iPhone with a back camera."
            )
        case .failed:
            self.init(
                symbol: "exclamationmark.triangle",
                title: "The camera didn't start",
                detail: "This is usually temporary. If it keeps happening, restart your iPhone.",
                button: Button(label: "Try again", action: .tryAgain)
            )
        }
    }

    private init(_ reason: CameraInterruption) {
        switch reason {
        case .usedByAnotherApp:
            self.init(
                symbol: "video",
                title: "Another app has the camera",
                detail: "Reframe continues when that call or app is done."
            )
        case .sharingTheScreen:
            self.init(
                symbol: "rectangle.split.2x1",
                title: "The camera needs the whole screen",
                detail: "Close the other app to go on."
            )
        case .tooHot:
            self.init(
                symbol: "thermometer.high",
                title: "Your iPhone is too warm",
                detail: "The camera comes back once it cools down."
            )
        case .other:
            self.init(
                symbol: "pause",
                title: "The camera is paused",
                detail: "It comes back by itself in a moment."
            )
        }
    }
}
