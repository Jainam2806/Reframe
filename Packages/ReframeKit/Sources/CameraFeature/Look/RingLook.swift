import PhotosUI
import ReframeCore
import SwiftUI

/// The camera as one instrument: a nearly empty picture, and a shutter that shows the way.
///
/// This is the only view that knows the layout. Another look can replace it and use the same models.
struct RingLook<Picture: View, Notice: View>: View {
    @Bindable var guide: GuideModel
    let shooting: ShootingModel
    let tips: TipModel
    let timer: SelfTimer
    let isLive: Bool
    let takesPresses: Bool
    let version: AppVersion
    @ViewBuilder let picture: Picture
    /// Covers the picture and everything on it while the camera is paused.
    @ViewBuilder let notice: Notice

    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openURL) private var openURL
    @Namespace private var shots
    @State private var shelf = ShotShelf()
    /// Fixed while it is open. A photo that arrives late must not change what Share sends.
    @State private var openedRoll: OpenedRoll?
    @State private var edits = ShotEdits()
    @State private var isShowingSettings = false
    @State private var isShowingLooks = false
    @State private var desk = PhotoDesk()

    var body: some View {
        VStack(spacing: 0) {
            framedPicture
                .anchorPreference(key: ShotPlaces.self, value: .bounds) { ShotPlaces.Value(picture: $0) }
            Spacer(minLength: 0)
            LensRow(shooting: shooting, hold: guide.hold).calm(while: shooting.isDialOpen)
            Watching { words }
            controls
            Spacer(minLength: 0)
        }
        .overlayPreferenceValue(ShotPlaces.self) { ShotFlight(shelf: shelf, places: $0) }
        .task(id: shooting.lastShot?.id) {
            guard let shot = shooting.lastShot else { return }
            let place = ShotShelf.Place(guide: guide, shooting: shooting)
            let flies = !reduceMotion && !shooting.isCovered
            await shelf.bring(shot, from: place, finisher: shooting.finisher, flies: flies)
        }
        .accessibilityElement(children: .contain)
        // Two fingers, two taps: a photo from anywhere on the screen with VoiceOver.
        .accessibilityAction(.magicTap) { shoot() }
        .fullScreenCover(item: $openedRoll) { roll in
            opened(roll).navigationTransition(.zoom(sourceID: ShotShelf.corner, in: shots))
        }
        .sheet(isPresented: $isShowingSettings) {
            SettingsView(
                guide: guide,
                places: shooting.places,
                version: version,
                telemetry: guide.telemetry,
                allowAlbum: shooting.allowAlbum
            )
        }
        .onChange(of: guide.changesNothing, initial: true) { shooting.prepare(for: guide.finish()) }
        .onChange(of: shooting.quickOpens) { clearTheWay() }
        .onChange(of: shooting.shotCount) { guide.countHandOver() }
        .onChange(of: shooting.arrivals) { teach() }
        // A tip is about this moment and this place.
        .onChange(of: TipMoment(guide: guide, shooting: shooting)) { tips.dismiss() }
        .onChange(of: isShowingLooks) { _, isOpen in if !isOpen { guide.looksClosed() } }
        .photosPicker(isPresented: $desk.isPicking, selection: $desk.item, matching: .images)
        .onChange(of: desk.item) { _, item in
            guard let item else { return }
            isShowingLooks = false
            Task { await desk.read(item, for: guide) }
        }
        .onChange(of: isShowingSettings || openedRoll != nil || desk.isPicking) { _, isCovered in
            shooting.isCovered = isCovered
        }
    }

    // MARK: - Picture

    private var framedPicture: some View {
        PictureSurface(shooting: shooting, isLive: isLive, hold: guide.hold, choose: guide.choose(at:isAnything:)) {
            picture
        } swipe: { isForward in
            guide.swipeLook(isForward: isForward)
        }
        .overlay { LookName(look: guide.preferences.currentLook, swipe: guide.lookSwipe, hold: guide.hold) }
        .overlay { looksCloser }
        .overlay { GridOverlay(style: guide.preferences.grid) }
        .overlay { Watching { KeptPartOverlay(kept: guide.keptPart.map { guide.hold.toScreen($0) }) } }
        .overlay { Watching { LevelOverlay(reading: guide.shownLevel, isLevel: guide.isLevel, hold: guide.hold) } }
        .overlay {
            Watching { GuidanceOverlay(state: guide.shownGuidance, hold: guide.hold, kept: guide.keptPart ?? .full) }
                .calm(while: isPosing)
        }
        .overlay(alignment: .top) { topControls.calm(while: shooting.isDialOpen || timer.isRunning) }
        .overlay(alignment: .bottomLeading) { measurements }
        .overlay(alignment: .bottomLeading) { copiedPhoto.calm(while: shooting.isDialOpen || isPosing) }
        .overlay(alignment: .bottom) { Watching { shopControls }.calm(while: shooting.isDialOpen) }
        .overlay(alignment: .bottomTrailing) { tipButton.calm(while: shooting.isDialOpen || isPosing) }
        .overlay(alignment: .bottom) { Watching { smallHint } }
        .overlay { TipCard(model: tips, hold: guide.hold) }
        .overlay(alignment: .bottom) { looks.frame(maxWidth: .infinity).responds(to: isShowingLooks) }
        .overlay { Watching { turnedWords } }
        .overlay { CountdownView(timer: timer, hold: guide.hold) }
        .overlay { notice }
        .aspectRatio(3 / 4, contentMode: .fit)
        .clipShape(.rect(cornerRadius: Metrics.pictureRadius))
    }

    private var topControls: some View {
        HStack(spacing: 4) {
            IconButton(title: "Settings", symbol: "gearshape", hold: guide.hold) { isShowingSettings = true }
                .accessibilityIdentifier("settings")
            if shooting.abilities.hasFlash {
                FlashButton(flash: shooting.flash, hold: guide.hold) {
                    shooting.flash = shooting.flash.next
                    guide.tell(shooting.flash.words)
                }
            }
            TimerButton(setting: timer.setting, hold: guide.hold) {
                timer.cancel()
                timer.setting = timer.setting.next
                guide.tell(timer.setting.words)
            }
            Spacer()
            Watching {
                if guide.guidance.isChosen {
                    LetGoButton { guide.letGo() }
                        .transition(.opacity)
                    Spacer()
                }
            }
            IconButton(title: "Looks", symbol: "camera.filters", hold: guide.hold) { isShowingLooks.toggle() }
                .overlay(alignment: .topTrailing) {
                    // A look that a finger switched on by accident would go unnoticed.
                    if guide.preferences.currentLook != .natural { LookIsOn().padding(6) }
                }
                .accessibilityValue(guide.preferences.currentLook.name)
                .accessibilityIdentifier("looks")
        }
        .padding(12)
        .environment(\.isOverPicture, true)
    }

    /// Says that product mode is on. The hint about the background sits right above.
    @ViewBuilder private var shopControls: some View {
        if guide.preferences.isShootingProducts, !isShowingLooks {
            VStack(spacing: 4) {
                if guide.showsBackdropHint { BackdropHint().transition(.opacity) }
                ProductChip(shape: guide.preferences.product.shape) { isShowingLooks = true }
            }
            .responds(to: guide.showsBackdropHint)
            .padding(.bottom, 8)
        }
    }

    @ViewBuilder private var tipButton: some View {
        // The tips are about people and places. Products have a hint of their own.
        if tips.isAvailable, isLive, !isShowingLooks, !guide.preferences.isShootingProducts {
            TipButton(model: tips, hold: guide.hold, side: shooting.abilities.side)
                .padding(12)
                .environment(\.isOverPicture, true)
        }
    }

    /// While the looks are open, a tap on the picture closes them and does nothing else.
    @ViewBuilder private var looksCloser: some View {
        if isShowingLooks {
            Color.clear
                .contentShape(.rect)
                .onTapGesture { isShowingLooks = false }
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder private var looks: some View {
        if isShowingLooks {
            VStack(spacing: 8) {
                if !guide.preferences.isShootingProducts {
                    CopyButton { desk.isPicking = true }
                }
                SubjectSwitch(isShootingProducts: $guide.preferences.isShootingProducts)
                LookStrip(selection: guide.preferences.currentLook, hold: guide.hold) { look in
                    guide.pickLook(look)
                }
            }
            .transition(.opacity)
        }
    }

    // MARK: - Words

    private var caption: String? { isLive ? guide.caption : nil }

    private var captionStyle: Color {
        if caption == GuidanceWords.aligned { return Color(palette.signal) }
        return Color(caption == guide.hint || caption == GuidanceWords.decided ? palette.quietInk : palette.ink)
    }

    private var words: some View {
        AdviceWords(guide: guide, shooting: shooting, caption: caption)
            .font(.title2.bold())
            .foregroundStyle(captionStyle)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .opacity(guide.hold.isLandscape ? 0 : 1)
            .accessibilityHidden(caption == nil || guide.hold.isLandscape)
            .rotationEffect(.degrees(guide.hold == .upsideDown ? 180 : 0))
            .padding(.vertical, 3)
            .animation(.settle, value: caption)
    }

    /// Held sideways, the words move to the edge of the picture that is now at the bottom.
    @ViewBuilder private var turnedWords: some View {
        if guide.hold.isLandscape, caption != nil, !tips.isShowing {
            GeometryReader { space in
                VStack(spacing: 2) {
                    AdviceWords(guide: guide, shooting: shooting, caption: caption).font(.title3.bold())
                    if let hint = guide.smallHint { Text(hint).font(.footnote.weight(.medium)) }
                }
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .multilineTextAlignment(.center)
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                .foregroundStyle(Color(palette.ink))
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Color(palette.body).opacity(0.78), in: .rect(cornerRadius: 20))
                // Settings and the small photo keep their corners.
                .frame(width: max(space.size.height - 150, 0))
                .fixedSize()
                .rotationEffect(.degrees(guide.hold.contentRotation))
                .position(
                    x: guide.hold == .landscapeLeft ? 40 : space.size.width - 40,
                    y: space.size.height / 2
                )
            }
        }
    }

    // MARK: - Controls

    private var controls: some View {
        HStack {
            LastShotButton(
                image: shelf.resting?.image,
                hasShot: shooting.lastShot != nil,
                waitsForPhotos: shooting.waitsForPhotos,
                hold: guide.hold,
                action: { openLastShot(showsStart: false) }
            )
            .matchedTransitionSource(id: ShotShelf.corner, in: shots) { source in
                source.clipShape(.rect(cornerRadius: LastShotButton.radius))
            }
            .anchorPreference(key: ShotPlaces.self, value: .bounds) { ShotPlaces.Value(corner: $0) }
            .frame(maxWidth: .infinity)
            ShutterRing(
                guide: guide,
                shotCount: shooting.shotCount,
                isCounting: timer.isRunning,
                isEnabled: takesPresses && (shooting.canShoot || timer.isRunning),
                action: shoot
            )
            IconButton(title: "Switch camera", symbol: "arrow.triangle.2.circlepath", hold: guide.hold) {
                Task { await shooting.switchSide() }
            }
            .accessibilityValue(shooting.abilities.side == .front ? "Front camera" : "Main camera")
            .disabled(!isLive || shooting.isSwitching)
            .accessibilityIdentifier("switch")
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 8)
        .accessibilityElement(children: .contain)
        .accessibilitySortPriority(1)
    }

    private func shoot() { shooting.press(timer, guide: guide) }
}

extension RingLook {
    fileprivate func opened(_ roll: OpenedRoll) -> some View {
        LastShotView(
            shots: roll.shots,
            edits: $edits,
            start: roll.id,
            startTime: roll.startTime,
            finisher: shooting.finisher,
            hold: guide.hold,
            waitsForPhotos: shooting.waitsForPhotos,
            spares: shooting.spares,
            undecided: shooting.undecided,
            findRecut: guide.recut(of:),
            saveVersion: { shot, finish in await shooting.save(shot, as: finish) },
            takeAgain: { shot in
                openedRoll = nil
                Task { await guide.handOver(shot) }
            },
            keep: { shot, finish in await shooting.keep(shot, as: finish) }
        )
    }

    /// Everybody is on their way into the picture, and nobody holds the phone.
    fileprivate var isPosing: Bool { timer.isRunning && timer.setting == .long }

    /// Held sideways, it stands with the words.
    @ViewBuilder fileprivate var smallHint: some View {
        if !isLive || guide.hold.isLandscape || tips.isShowing || isShowingLooks {
            EmptyView()
        } else if let lesson = guide.lesson {
            PhotoChip(title: LocalizedStringKey(lesson.words), symbol: lesson.symbol) { follow(lesson) }
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: 250)
                .rotationEffect(.degrees(guide.hold.contentRotation))
                .padding(.bottom, 8)
                .transition(.opacity)
                .accessibilityIdentifier("lesson")
        } else if let hint = guide.smallHint {
            SmallHint(words: hint)
                .rotationEffect(.degrees(guide.hold.contentRotation))
                .frame(maxWidth: 230)
                .padding(.bottom, 12)
                .transition(.opacity)
        }
    }

    fileprivate func teach() {
        // Everybody is ten steps away from the phone, or listens to it.
        guard let shot = shooting.lastShot, timer.setting != .long, !UIAccessibility.isVoiceOverRunning else { return }
        let count = shooting.shotCount
        guide.teach(after: shot) {
            shooting.shotCount == count && !shooting.isCovered && !timer.isRunning && !guide.hold.isLandscape
                && !isShowingLooks && !tips.isShowing && UIApplication.shared.applicationState == .active
        }
    }

    /// A tap on what is offered does it.
    fileprivate func follow(_ lesson: Lesson) {
        guide.endLesson()
        switch lesson {
        case .difference, .withMe: openLastShot(showsStart: lesson == .difference)
        case .groupTimer:
            timer.setting = .long
            guide.tell(timer.setting.words)
        case .swipe: isShowingLooks = true
        case .twoTaps, .why: break
        }
    }

    @ViewBuilder fileprivate var measurements: some View {
        if guide.preferences.showsDebug {
            TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                DebugReadout(snapshot: guide.telemetry.snapshot())
            }
            .foregroundStyle(.white)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .padding(10)
            .background(.black.opacity(0.6), in: .rect(cornerRadius: 10))
            .fixedSize()
            .padding(16)
            .allowsHitTesting(false)
        }
    }

    @ViewBuilder fileprivate var copiedPhoto: some View {
        if let copied = guide.copied, !isShowingLooks, !guide.preferences.isShootingProducts {
            CopiedPhotoView(photo: copied, hold: guide.hold) { guide.stopCopying() }
                .padding(12)
                .transition(.opacity)
        }
    }

    fileprivate func openLastShot(showsStart: Bool) {
        guide.endLesson()
        if let shot = shelf.resting?.shot ?? shooting.lastShot {
            openedRoll = OpenedRoll(
                id: shot.id,
                shots: shooting.roll,
                startTime: showsStart ? guide.lessonTime * 0.4 : nil
            )
            guide.endHandOver()
        } else if let photos = URL(string: "photos-redirect://") {
            openURL(photos)
        }
    }

    /// The Action button or Siri asked for the camera, not for what lies over it.
    fileprivate func clearTheWay() {
        openedRoll = nil
        isShowingSettings = false
        desk.isPicking = false
        isShowingLooks = false
        tips.dismiss()
    }
}
