import Foundation
import Testing

@testable import ReframeCore

@Suite("Grid and preferences")
struct GridTests {
    @Test("the grid button steps through all four and comes back")
    func cycle() {
        var seen: [GridStyle] = [.thirds]
        for _ in 0..<4 { seen.append(seen[seen.count - 1].next) }
        #expect(seen == [.thirds, .golden, .centre, .off, .thirds])
    }

    @Test("lines are symmetric", arguments: GridStyle.allCases)
    func symmetric(style: GridStyle) {
        #expect(zip(style.lines, style.lines.reversed()).allSatisfy { abs($0 + $1 - 1) < 1e-9 })
    }

    @Test("choices survive a restart, and unknown ones fall back")
    func storage() throws {
        let name = "grid-tests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }

        #expect(PreferencesStore(defaults: defaults).load() == CameraPreferences())
        var chosen = CameraPreferences(
            grid: .golden,
            showsGuidance: false,
            look: FilmLook.all[2],
            border: .film,
            stamp: .yearFirst,
            showsDebug: true
        )
        chosen.isFlashOff = true
        chosen.mirrorsSelfies = true
        chosen.namedLook = CameraPreferences.NamedLook(id: "dusk", date: Date(timeIntervalSince1970: 1_000))
        PreferencesStore(defaults: defaults).save(chosen)
        #expect(PreferencesStore(defaults: defaults).load() == chosen)

        defaults.set("spiral", forKey: "camera.grid")
        #expect(PreferencesStore(defaults: defaults).load().grid == .off)
    }
}
