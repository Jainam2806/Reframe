import Testing

@testable import ReframeCore

@Suite("Tips")
struct TipTests {
    @Test("measures the face apart from the rest")
    func facts() throws {
        let face = FrameRect(x: 0.4, y: 0.25, width: 0.2, height: 0.25)
        let brightness = (0..<20 * 20).map { index -> UInt8 in
            let place = FramePoint(x: (Double(index % 20) + 0.5) / 20, y: (Double(index / 20) + 0.5) / 20)
            return face.contains(place) ? 51 : 204
        }
        let facts = try #require(LightFacts(brightness: brightness, width: 20, height: 20, faces: [face]))
        #expect(abs((facts.face ?? 0) - 0.2) < 0.001 && abs(facts.around - 0.8) < 0.001)
        #expect(facts.certainTip == nil && facts.allows(.lightBehind))
        #expect(facts.words.contains("20%") && facts.words.contains("80%"))
        #expect(LightFacts(brightness: [], width: 20, height: 20, faces: []) == nil)
        let plain = try #require(LightFacts(brightness: brightness, width: 20, height: 20, faces: []))
        #expect(plain.face == nil && plain.certainTip == nil && plain.words.contains("No face"))
    }

    @Test("dark skin in front of snow is not called badly lit")
    func darkSkin() {
        #expect(LightFacts(overall: 0.85, face: 0.26, around: 0.93).certainTip == nil)
        #expect(LightFacts(overall: 0.45, face: 0.24, around: 0.48).certainTip == nil)
    }

    @Test("measurements overrule a tip that cannot be true")
    func contradictions() {
        let bright = LightFacts(overall: 0.6, face: 0.62, around: 0.6)
        #expect(!bright.allows(.tooDark) && !bright.allows(.lightBehind))
        #expect(!LightFacts(overall: 0.6, around: 0.6).allows(.lightBehind), "a mountain has no face to turn")
        #expect(LightFacts(overall: 0.4, around: 0.4).allows(.tooDark), "the camera brightens a candle-lit room")
        #expect(bright.allows(.hardSun) && bright.allows(.busyBackground) && bright.allows(.nothing))
        let night = LightFacts(overall: 0.08, around: 0.08)
        #expect(night.certainTip == .tooDark && !night.allows(.hardSun))
    }

    @Test("every tip has words that fit on two lines", arguments: PhotoTip.allCases)
    func words(tip: PhotoTip) {
        for side in [CameraSide.back, .front] {
            #expect(tip.words(for: side).count <= 70 && tip.words(for: side).hasSuffix("."))
        }
        #expect(!tip.symbol.isEmpty)
    }
}
