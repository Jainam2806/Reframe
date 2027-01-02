import ReframeCore
import SwiftUI

/// What is needed less often than the shutter, over the picture.
struct TopControls: View {
    let guide: GuideModel
    let shooting: ShootingModel
    let timer: SelfTimer
    let openSettings: () -> Void
    let toggleLooks: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            IconButton(title: "Settings", symbol: "gearshape", hold: guide.hold) { openSettings() }
                .accessibilityIdentifier("settings")
            // While somebody is followed, a small screen first loses the word and then one of the buttons. The ones at
            // the ends stay the same, so a finger or VoiceOver never loses them.
            ViewThatFits(in: .horizontal) {
                middle()
                middle(isShort: true)
                middle(isShort: true, hasBoth: false)
            }
            IconButton(title: "Looks", symbol: "camera.filters", hold: guide.hold) { toggleLooks() }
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

    private func middle(isShort: Bool = false, hasBoth: Bool = true) -> some View {
        // A timer that is set has to be seen, or the next press looks broken.
        let isTimerSet = timer.setting != .off
        return HStack(spacing: 4) {
            if shooting.abilities.hasFlash, hasBoth || !isTimerSet {
                FlashButton(flash: shooting.flash, hold: guide.hold) { shooting.stepFlash(guide) }
            }
            if hasBoth || isTimerSet {
                TimerButton(setting: timer.setting, hold: guide.hold) {
                    timer.cancel()
                    timer.setting = timer.setting.next
                    guide.tell(timer.setting.words)
                }
            }
            Spacer(minLength: 0)
            if guide.isFollowing {
                LetGoButton(isShort: isShort) { guide.letGo() }.transition(.opacity)
                Spacer(minLength: 0)
            }
        }
    }
}
