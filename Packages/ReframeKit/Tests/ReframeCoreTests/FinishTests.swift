import Foundation
import Testing

@testable import ReframeCore

@Suite("Finishing a photo")
struct FinishTests {
    @Test("every shape is cut as large as it fits", arguments: PhotoShape.allCases, [3.0 / 4, 4.0 / 3, 1, 9.0 / 16])
    func shapes(shape: PhotoShape, photo: Double) {
        let crop = shape.crop(ofRatio: photo)
        #expect(crop.x >= 0 && crop.y >= 0 && crop.maxX <= 1 + 1e-9 && crop.maxY <= 1 + 1e-9)
        #expect(abs(max(crop.width, crop.height) - 1) < 1e-9)
        if let ratio = shape.ratio { #expect(abs(crop.width * photo / crop.height - ratio) < 1e-9) }
        #expect(abs(crop.centre.x - 0.5) < 1e-9 && abs(crop.centre.y - 0.5) < 1e-9)
    }

    @Test("an upright photo is posted whole, and only a sideways one is cut")
    func post() {
        #expect(PhotoShape.post.crop(ofRatio: 3.0 / 4) == .full)
        let cut = PhotoShape.post.crop(ofRatio: 4.0 / 3)
        #expect(cut.height == 1 && abs(cut.width - 9.0 / 16) < 1e-9)
    }

    @Test("the cut goes around the person and not through them")
    func aroundTheSubject() {
        let person = FrameRect(x: 0.72, y: 0.3, width: 0.2, height: 0.6)
        let story = PhotoShape.story.crop(ofRatio: 4.0 / 3, around: person)
        #expect(story.x <= person.x && story.maxX >= person.maxX)
        let low = FrameRect(x: 0.4, y: 0.7, width: 0.2, height: 0.29)
        let square = PhotoShape.square.crop(ofRatio: 3.0 / 4, around: low)
        #expect(square.maxY >= low.maxY)

        let onAThird = FrameRect(x: 0.3, y: 0.3, width: 0.1, height: 0.3)
        #expect(
            PhotoShape.portrait.crop(ofRatio: 3.0 / 4, around: onAThird) == PhotoShape.portrait.crop(ofRatio: 3.0 / 4)
        )
        let tooWide = FrameRect(x: 0.05, y: 0.2, width: 0.8, height: 0.5)
        #expect(abs(PhotoShape.story.crop(ofRatio: 4.0 / 3, around: tooWide).centre.x - 0.45) < 1e-9)
    }

    @Test("the film strip has whole holes, evenly spread", arguments: [300.0, 1_000, 4_032])
    func perforations(length: Double) throws {
        let holes = PhotoBorder.perforations(length: length, stripHeight: 100)
        let first = try #require(holes.first)
        let last = try #require(holes.last)
        #expect(first.x > 0 && last.maxX < 1)
        #expect(abs(first.x - (1 - last.maxX)) < 1e-9)
        #expect(zip(holes, holes.dropFirst()).allSatisfy { $1.x > $0.maxX })
        #expect(PhotoBorder.perforations(length: 0, stripHeight: 10).isEmpty)
    }

    @Test("the date comes in the order people chose")
    func date() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Asia/Kolkata"))
        let evening = Date(timeIntervalSince1970: 1_798_741_800)
        let texts = DateStamp.Style.allCases.map { DateStamp.text(for: evening, style: $0, calendar: calendar) }
        #expect(texts == [nil, "1 1 '27", "1 1 '27", "'27 1 1"])
        let day = Date(timeIntervalSince1970: 1_798_266_600)
        #expect(DateStamp.text(for: day, style: .dayFirst, calendar: calendar) == "26 12 '26")
    }

    @Test("every digit has its own bars and stays in its box")
    func digits() {
        let all = (0...9).map { DateStamp.bars(for: String($0)).bars }
        #expect(all.map(\.count) == [6, 2, 5, 5, 4, 5, 6, 3, 7, 6])
        for (index, digit) in all.enumerated() { #expect(all.firstIndex(of: digit) == index) }
        let (bars, width) = DateStamp.bars(for: "26 12 '26")
        #expect(bars.allSatisfy { (0...width + 1e-9).contains($0.start.x) && (0...width + 1e-9).contains($0.end.x) })
        #expect(DateStamp.bars(for: "").width == 0)
    }

    @Test("borders keep a posted shape, and the stamp is as large on every shape", arguments: PhotoShape.allCases)
    func layout(shape: PhotoShape) {
        for border in PhotoBorder.allCases {
            let layout = PhotoFinish(shape: shape, border: border).layout(width: 4_032, height: 3_024)
            #expect(layout.photo.x >= 0 && layout.photo.maxX <= layout.canvasWidth)
            #expect(layout.photo.y >= 0 && layout.photo.maxY <= layout.canvasHeight)
            #expect(layout.cut.maxX <= 4_032 && layout.cut.maxY <= 3_024)
            if let ratio = shape.ratio { #expect(abs(layout.canvasWidth / layout.canvasHeight - ratio) < 0.001) }
            #expect(abs(layout.stampHeight / min(layout.cut.width, layout.cut.height) - DateStamp.height) < 1e-9)
        }
        #expect(PhotoFinish().changesNothing)
        #expect(!PhotoFinish(border: .film).changesNothing)
    }
}
