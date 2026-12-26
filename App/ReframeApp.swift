import ReframeCore
import SwiftUI

@main
struct ReframeApp: App {
    var body: some Scene {
        WindowGroup {
            StartView(version: AppVersion(infoDictionary: Bundle.main.infoDictionary))
        }
    }
}
