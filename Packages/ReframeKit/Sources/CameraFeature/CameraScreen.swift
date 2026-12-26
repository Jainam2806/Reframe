import ReframeCore
import SwiftUI
import UIKit

/// The main screen: the live camera, or one clear message about why there is none.
public struct CameraScreen<Preview: View>: View {
    private let model: CameraModel
    private let version: AppVersion
    private let preview: Preview

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL

    /// - Parameter preview: The camera's picture. The app passes the real one, the simulator a drawn scene.
    public init(model: CameraModel, version: AppVersion, @ViewBuilder preview: () -> Preview) {
        self.model = model
        self.version = version
        self.preview = preview()
    }

    public var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            // Always there, even while hidden: the picture has to be connected before the camera starts.
            viewfinder
                .opacity(showsPicture ? 1 : 0)
                .accessibilityHidden(!showsPicture)
            if model.phase == .checking || model.phase == .starting {
                StartingView { perform(.tryAgain) }
            } else if !showsPicture, let message = PhaseMessage(model.phase) {
                MessageView(message: message, action: perform)
            }
        }
        .preferredColorScheme(.dark)
        .animation(.easeOut(duration: 0.2), value: model.phase)
        .onChange(of: model.phase) { _, phase in announce(phase) }
        .task(id: scenePhase) {
            switch scenePhase {
            case .active: await model.activate()
            case .background: await model.deactivate()
            default: break
            }
        }
    }

    private var showsPicture: Bool {
        switch model.phase {
        case .live, .interrupted: true
        default: false
        }
    }

    private var isInterrupted: Bool {
        if case .interrupted = model.phase { true } else { false }
    }

    private var viewfinder: some View {
        VStack(spacing: 16) {
            preview
                .aspectRatio(3 / 4, contentMode: .fit)
                .clipShape(.rect(cornerRadius: 20))
                .accessibilityElement()
                .accessibilityLabel("Camera view")
                .accessibilityIdentifier("viewfinder")
                .accessibilityHidden(isInterrupted)
                .overlay { pauseNotice }
            Text("Reframe \(version.label)")
                .font(.footnote.monospacedDigit())
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("version")
        }
        .frame(maxHeight: .infinity)
    }

    @ViewBuilder private var pauseNotice: some View {
        if isInterrupted, let message = PhaseMessage(model.phase) {
            MessageView(message: message, action: perform)
                .background(.ultraThinMaterial, in: .rect(cornerRadius: 20))
        }
    }

    /// Tells VoiceOver about a change that sighted people see happen.
    private func announce(_ phase: CameraPhase) {
        if let message = PhaseMessage(phase) {
            AccessibilityNotification.ScreenChanged(message.title).post()
        } else if phase == .live {
            AccessibilityNotification.Announcement("The camera is on").post()
        }
    }

    private func perform(_ action: PhaseMessage.Action) {
        switch action {
        case .askForCamera: Task { await model.continueToPermission() }
        case .openSettings:
            if let settings = URL(string: UIApplication.openSettingsURLString) { openURL(settings) }
        case .tryAgain: Task { await model.retry() }
        }
    }
}
