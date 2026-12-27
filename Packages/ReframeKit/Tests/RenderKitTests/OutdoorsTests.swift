import Testing
import Vision

@testable import SceneAnalysis

@Suite("Outdoors")
struct OutdoorsTests {
    /// A name that Apple does not know would never be found, and nobody would notice.
    @Test("the names for an open sky are names that Vision knows")
    func names() {
        let known = Set(ClassifyImageRequest().supportedIdentifiers)
        // The simulator may know none at all.
        guard !known.isEmpty else { return }
        #expect(known.contains("outdoor"))
        let unknown = SceneAnalyzer.outdoorNames.subtracting(known)
        #expect(unknown.isEmpty, "\(unknown) of \(known.filter { $0.contains("sky") || $0.contains("mountain") })")
    }
}
