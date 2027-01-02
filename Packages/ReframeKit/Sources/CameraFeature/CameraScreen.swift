import AVKit
import ReframeCore
import SwiftUI
import UIKit

/// The main screen: the live camera, or one clear message about why there is none.
public struct CameraScreen<Preview: View>: View {
    private let model: CameraModel
    private let guide: GuideModel
    private let shooting: ShootingModel
    private let tips: TipModel
    private let timer: SelfTimer
    private let quickOpen: QuickOpen
    private let version: AppVersion
    private let reminder: EndReminder
    private let preview: Preview

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @Environment(\.palette) private var palette
    @State private var isTimerBroken = false

    /// - Parameters:
    ///   - quickOpen: Where the Action button and Siri leave their wishes.
    ///   - preview: The camera's picture. The app passes the real one, the simulator a drawn scene.
    public init(
        model: CameraModel,
        guide: GuideModel,
        shooting: ShootingModel,
        tips: TipModel,
        timer: SelfTimer,
        quickOpen: QuickOpen,
        version: AppVersion,
        reminder: EndReminder,
        @ViewBuilder preview: () -> Preview
    ) {
        self.model = model
        self.guide = guide
        self.shooting = shooting
        self.tips = tips
        self.timer = timer
        self.quickOpen = quickOpen
        self.version = version
        self.reminder = reminder
        self.preview = preview()
    }

    public var body: some View {
        ZStack {
            Color(palette.body).ignoresSafeArea()
            // Always there, even while hidden: the picture has to be connected before the camera starts.
            RingLook(
                guide: guide,
                shooting: shooting,
                tips: tips,
                timer: timer,
                isLive: isLive,
                takesPresses: takesPresses,
                version: version
            ) {
                preview.environment(\.filmLook, guide.preferences.currentLook)
                    .environment(\.isPictureCovered, shooting.isCovered)
            } notice: {
                pauseNotice
            }
            .opacity(showsPicture ? 1 : 0)
            .accessibilityHidden(!showsPicture)
            // It waits a moment before it says anything, so a quick start shows nothing of it.
            if model.phase == .checking || model.phase == .starting || isWakingUp {
                StartingView { perform(.tryAgain) }
            } else if !showsPicture, let message = PhaseMessage(model.phase) {
                if model.phase == .explainingPermission {
                    WelcomeView(message: message, action: perform)
                } else {
                    MessageView(message: message, action: perform)
                }
            }
        }
        .preferredColorScheme(.dark)
        .tint(Color(palette.signal))
        .animation(.settle, value: model.phase)
        .onChange(of: model.phase) { before, phase in if before != .paused || phase != .live { announce(phase) } }
        .onChange(of: shooting.arrivals) { AccessibilityNotification.Announcement("Photo taken").post() }
        .onChange(of: guide.lookSwipe) {
            AccessibilityNotification.Announcement(guide.preferences.currentLook.name).post()
        }
        .onChange(of: shooting.blinks) {
            if isInView { mention("Someone blinked", spoken: "Someone blinked. Take one more.") }
        }
        .onChange(of: isInView && model.needsLensWarning, initial: true) { _, isNeeded in
            guard isNeeded else { return }
            mention("Wipe the lens", spoken: "The picture is hazy. Wipe the lens.")
            model.lensWarningIsShown()
        }
        .onChange(of: isInView && scenePhase != .background && !shooting.isSwitching) { _, canGoOn in
            if !canGoOn {
                isTimerBroken = timer.isRunning
                timer.cancel()
            } else if isTimerBroken {
                // After a call, people stand there and wait for a photo.
                isTimerBroken = false
                mention("Timer stopped", spoken: "The timer stopped.")
            }
        }
        .modifier(StaysAwake(isNeeded: isInView && scenePhase == .active, guide: guide))
        .modifier(SpokenAdvice(guide: guide, isLive: isLive))
        .modifier(SaysWhenItEnds(version: version, guide: guide, isFree: isFree))
        .environment(reminder)
        .onChange(of: guide.spokenNotice) { _, notice in
            if let notice { AccessibilityNotification.Announcement(notice.words).post() }
        }
        .onCameraCaptureEvent(isEnabled: takesPresses && !shooting.isCovered) { event in
            // The volume buttons and Camera Control take photos too.
            if event.phase == .ended {
                shooting.press(timer, guide: guide)
            }
        }
        .problemAlert(shooting: shooting) { perform(.openSettings) }
        .task(id: scenePhase) {
            switch scenePhase {
            case .active:
                await model.activate()
                await reminder.plan()
            case .background:
                shooting.leave()
                await model.deactivate()
            default: break
            }
        }
        .onAppear {
            shooting.followDial { guide.preferences.currentLook = $0 }
            shooting.restoreFlash(from: guide)
        }
        .task(id: guide.preferences.currentLook) {
            await shooting.offerLooks(selected: guide.preferences.currentLook)
        }
        .task(id: isLive) {
            guard isLive else { return }
            await guide.followGravity()
        }
        .onChange(of: isWakingUp) {
            // At once, because the first press can come before the camera is on.
            if isWakingUp { shooting.comeBack(to: guide, timer: timer, for: quickOpen) }
        }
        .task(id: isLive && scenePhase == .active) {
            guard isLive, scenePhase == .active else { return }
            shooting.comeBack(to: guide, timer: timer, for: quickOpen)
            await shooting.cameraStarted(for: quickOpen)
            await tips.prepare()
        }
        .onChange(of: quickOpen.asks) {
            // Asked while the camera is on already. Otherwise the start above answers.
            guard isLive, scenePhase == .active else { return }
            shooting.comeBack(to: guide, timer: timer, for: quickOpen)
            Task { await shooting.answer(quickOpen) }
        }
        .task(id: followsPlaces) {
            guard followsPlaces, await !shooting.places.follow() else { return }
            guide.preferences.savesPlaces = false
        }
        .task(id: followsScene) {
            guard followsScene else { return }
            await guide.followScene()
        }
    }

    private var isLive: Bool { model.phase == .live }

    /// Back from another app, and the camera is on its way.
    private var isWakingUp: Bool { model.phase == .paused && scenePhase == .active }

    /// A press that comes while the camera wakes up is kept until it is on.
    private var takesPresses: Bool { isLive || isWakingUp }

    /// Product photos are for strangers, and usually taken at home. The question about the location makes the app
    /// inactive, so that is no reason to stop.
    private var followsPlaces: Bool {
        isLive && scenePhase != .background && guide.preferences.savesPlaces && !guide.preferences.isShootingProducts
    }

    private var followsScene: Bool {
        isLive && guide.isWatching && !shooting.isSwitching && !shooting.isCovered
    }

    private var showsPicture: Bool {
        switch model.phase {
        case .live, .paused, .interrupted: true
        default: false
        }
    }

    @ViewBuilder private var pauseNotice: some View {
        if case .interrupted = model.phase, let message = PhaseMessage(model.phase) {
            MessageView(message: message, action: perform)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(palette.body).opacity(0.88))
        }
    }

    // MARK: - VoiceOver

    /// The picture is there, and nothing hides it.
    private var isInView: Bool { isLive && !shooting.isCovered }

    private var isFree: Bool { isInView && scenePhase == .active && !timer.isRunning && !guide.isHandedOver }

    /// Says something that matters more than the next line of advice.
    private func mention(_ words: String, spoken: String) {
        guide.tell(words, for: .seconds(3))
        var announcement = AttributedString(spoken)
        announcement.accessibilitySpeechAnnouncementPriority = .high
        AccessibilityNotification.Announcement(announcement).post()
    }

    /// Tells VoiceOver about a change that sighted people see happen.
    private func announce(_ phase: CameraPhase) {
        if let message = PhaseMessage(phase) {
            AccessibilityNotification.ScreenChanged(message.spokenTitle).post()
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

/// Reads the advice out for VoiceOver.
private struct SpokenAdvice: ViewModifier {
    let guide: GuideModel
    let isLive: Bool

    @State private var lines = SpokenLines()

    func body(content: Content) -> some View {
        content
            .task(id: guide.spokenLine) { await announce() }
            .task(id: guide.spokenHint) { await announceHint() }
    }

    /// Once it has settled, and without repeating itself for a while.
    private func announce() async {
        guard UIAccessibility.isVoiceOverRunning, let line = guide.spokenLine, isLive else { return }
        if !guide.guidance.isAligned { try? await Task.sleep(for: .seconds(0.6)) }
        guard !Task.isCancelled else { return }
        if lines.isNew(line) { AccessibilityNotification.Announcement(line).post() }
    }

    /// After "Lined up", so that it does not take the place of it.
    private func announceHint() async {
        guard UIAccessibility.isVoiceOverRunning, let hint = guide.spokenHint, isLive else { return }
        try? await Task.sleep(for: .seconds(2.5))
        guard !Task.isCancelled else { return }
        AccessibilityNotification.Announcement(hint).post()
    }
}

/// Says once a day that the app has to be signed again soon. On a trip nobody thinks of that until it does not open.
private struct SaysWhenItEnds: ViewModifier {
    let version: AppVersion
    let guide: GuideModel
    /// The owner is looking at the picture, and nobody poses for a photo.
    let isFree: Bool

    @AppStorage("endWasSaid") private var lastSaid = 0.0

    func body(content: Content) -> some View {
        content.task(id: isFree) {
            guard isFree, let words = version.reminder(at: .now),
                !Calendar.current.isDateInToday(Date(timeIntervalSinceReferenceDate: lastSaid))
            else { return }
            // Whoever opens the camera wants a photo first, and a dirty lens matters more.
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled, guide.notice == nil else { return }
            lastSaid = Date.now.timeIntervalSinceReferenceDate
            guide.tellAloud(words, for: .seconds(4))
        }
    }
}

/// Keeps the screen on while somebody frames a photo.
private struct StaysAwake: ViewModifier {
    let isNeeded: Bool
    let guide: GuideModel

    func body(content: Content) -> some View {
        content.task(id: isNeeded) {
            while isNeeded, !Task.isCancelled {
                UIApplication.shared.isIdleTimerDisabled = guide.isInHand()
                try? await Task.sleep(for: .seconds(10))
            }
            UIApplication.shared.isIdleTimerDisabled = false
        }
    }
}

extension View {
    /// Says what went wrong with a shot, and that nothing is lost.
    fileprivate func problemAlert(shooting: ShootingModel, openSettings: @escaping () -> Void) -> some View {
        let isShowing = Binding(get: { shooting.problem != nil }, set: { if !$0 { shooting.problem = nil } })
        return alert(problemTitle(shooting.problem), isPresented: isShowing) {
            if shooting.problem?.needsSettings == true {
                Button("Open Settings", action: openSettings)
                Button("Later", role: .cancel) {}
            } else {
                Button("OK", role: .cancel) {}
            }
        } message: {
            Text(problemDetail(shooting.problem))
        }
    }

    private func problemTitle(_ problem: ShootingModel.Problem?) -> LocalizedStringKey {
        switch problem {
        case .photosNotAllowed: "Your photo is waiting"
        case .waiting(let count, _): count == 1 ? "One photo is waiting" : "\(count) photos are waiting"
        case .notSaved: "Photos couldn’t save this one"
        case .savedPlain: "Saved without the look"
        case .lost: "This photo could not be saved"
        case .notTaken, nil: "That photo didn’t work"
        }
    }

    private func problemDetail(_ problem: ShootingModel.Problem?) -> LocalizedStringKey {
        switch problem {
        case .photosNotAllowed:
            "Allow Reframe to add photos in Settings. This one is safe and is added the next time you open Reframe."
        case .waiting(_, isAllowed: false):
            "Allow Reframe to add photos in Settings. Until then they are safe here, as long as you keep Reframe."
        case .waiting(_, isAllowed: true):
            "Photos could not take them yet. Check that your iPhone has free space, then tap again."
        case .notSaved:
            "Reframe kept it and tries again next time you open the app. Check that your iPhone has free space."
        case .savedPlain:
            "The photo is in Photos, but its look could not be added. Your iPhone may be short of memory or space."
        case .lost:
            "Your iPhone may be full, or Photos is not allowed. Try to share it before you close Reframe."
        case .notTaken, nil:
            "The camera didn’t finish the shot. Please take it again."
        }
    }
}
