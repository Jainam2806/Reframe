import ReframeCore
import SwiftUI

/// Placeholder that proves the build works. The camera screen replaces it.
struct StartView: View {
    let version: AppVersion

    var body: some View {
        VStack(spacing: 8) {
            Text("Reframe")
                .font(.largeTitle.weight(.semibold))
            Text(version.label)
                .font(.footnote.monospacedDigit())
                .foregroundStyle(.secondary)
                .accessibilityLabel("Version \(version.label)")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black)
    }
}
