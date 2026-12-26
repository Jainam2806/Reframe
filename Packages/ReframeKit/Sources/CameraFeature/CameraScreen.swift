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
            content
        }
        .preferredColorScheme(.dark)
        .animation(.easeOut(duration: 0.2), value: model.phase)
        .task { await model.followCamera() }
        .task(id: scenePhase) {
            switch scenePhase {
            case .active: await model.activate()
            case .background: await model.deactivate()
            default: break
            }
        }
    }

    @ViewBuilder private var content: some View {
        switch model.phase {
        case .checking:
            EmptyView()
        case .starting, .live, .interrupted:
            viewfinder
        case .explainingPermission, .blocked, .failed:
            if let message = PhaseMessage(model.phase) {
                MessageView(message: message, action: perform)
            }
        }
    }

    private var viewfinder: some View {
        VStack(spacing: 16) {
            preview
                .aspectRatio(3 / 4, contentMode: .fit)
                .clipShape(.rect(cornerRadius: 20))
                .overlay { pauseNotice }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Camera view")
                .accessibilityIdentifier("viewfinder")
            Text("Reframe \(version.label)")
                .font(.footnote.monospacedDigit())
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("version")
        }
        .frame(maxHeight: .infinity)
        .opacity(model.phase == .starting ? 0 : 1)
    }

    @ViewBuilder private var pauseNotice: some View {
        if case .interrupted = model.phase, let message = PhaseMessage(model.phase) {
            ZStack {
                Rectangle().fill(.ultraThinMaterial)
                MessageView(message: message, action: perform)
            }
            .clipShape(.rect(cornerRadius: 20))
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
