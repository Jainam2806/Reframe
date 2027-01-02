import ReframeCore

extension ShootingModel {
    func stepFlash(_ guide: GuideModel) {
        flash = flash.next
        guide.preferences.isFlashOff = flash == .off
        guide.tell(flash.words)
    }

    func restoreFlash(from guide: GuideModel) { flash = guide.preferences.isFlashOff ? .off : .auto }
}

extension FlashSetting {
    var words: String {
        switch self {
        case .auto: "Flash automatic"
        case .on: "Flash on"
        case .off: "Flash off"
        }
    }
}
