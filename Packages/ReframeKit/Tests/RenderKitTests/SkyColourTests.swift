import CoreVideo
import Testing

@testable import SceneAnalysis

@Suite("Sky colour")
struct SkyColourTests {
    /// The upper half has one colour, and the lower half is dark rock.
    private func picture(red: UInt8, green: UInt8, blue: UInt8) throws -> CVPixelBuffer {
        let (width, height) = (240, 320)
        var buffer: CVPixelBuffer?
        let surface = [kCVPixelBufferIOSurfacePropertiesKey: [String: String]()] as CFDictionary
        CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA, surface, &buffer)
        let pixels = try #require(buffer)
        CVPixelBufferLockBaseAddress(pixels, [])
        defer { CVPixelBufferUnlockBaseAddress(pixels, []) }
        let base = try #require(CVPixelBufferGetBaseAddress(pixels)).assumingMemoryBound(to: UInt8.self)
        for row in 0..<height {
            for column in 0..<width {
                let dot = base + row * CVPixelBufferGetBytesPerRow(pixels) + column * 4
                let isSky = row < height / 2
                (dot[0], dot[1], dot[2], dot[3]) = isSky ? (blue, green, red, 255) : (50, 60, 70, 255)
            }
        }
        return pixels
    }

    /// Red and blue in the wrong order would turn every evening into a blue sky.
    @Test("the colour of the sky arrives in the right order")
    func order() throws {
        for (red, green, blue, isBlue) in [(110, 160, 220, true), (220, 160, 110, false), (222, 226, 230, false)] {
            let pixels = try picture(red: UInt8(red), green: UInt8(green), blue: UInt8(blue))
            let skyline = try #require(SmallPicture.farAway(in: pixels, orientation: .up)?.skyline)
            #expect(abs(skyline.row - 0.5) < 0.03)
            #expect(skyline.isBlue == isBlue, "\(red) \(green) \(blue)")
        }
    }
}
