import Foundation

/// Everything done to a photo after it was taken. The original file never changes.
public struct PhotoFinish: Equatable, Sendable {
    public var look: FilmLook
    public var shape: PhotoShape
    public var border: PhotoBorder
    /// The date to burn in, already written out.
    public var stamp: String?
    /// Who the photo is about, so a cut goes around them.
    public var subject: FrameRect?
    /// Set for a product, which is cut to the same size and place every time.
    public var product: ProductStyle?
    /// A better framing from inside the photo. Everything else then sees that part as the whole photo.
    public var recut: Recut?
    /// How crooked the phone was held, in degrees clockwise. Only known while the app runs.
    public var tilt: Double?
    /// A selfie is saved as the screen showed it. The camera does it and the file says so itself, so nothing is left to
    /// do about it, and it is only known while the app runs.
    public var savesTheMirror = false
    /// Also put the photo into the album for the shop.
    public var isForTheAlbum = false

    public init(
        look: FilmLook = .natural,
        shape: PhotoShape = .original,
        border: PhotoBorder = .none,
        stamp: String? = nil,
        subject: FrameRect? = nil,
        product: ProductStyle? = nil
    ) {
        self.look = look
        self.shape = shape
        self.border = border
        self.stamp = stamp
        self.subject = subject
        self.product = product
    }

    /// True when the original can be used as it is.
    public var changesNothing: Bool {
        look == .natural && shape == .original && border == .none && stamp == nil && recut == nil
    }

    /// Where everything goes for a photo of this size, in whole pixels.
    public func layout(width: Double, height: Double) -> FinishLayout {
        let ratio = width / max(height, 1)
        // Another shape for posting keeps the room around the product as well.
        let exact =
            shape == .original
            ? nil
            : product.flatMap { product in
                var style = product
                style.shape = shape
                return subject.flatMap { style.cut(ofRatio: ratio, around: $0) }
            }
        let crop = exact ?? shape.crop(ofRatio: ratio, around: subject)
        let cut = FrameRect(
            x: (crop.x * width).rounded(),
            y: (crop.y * height).rounded(),
            width: (crop.width * width).rounded(.down),
            height: (crop.height * height).rounded(.down)
        )
        let short = min(cut.width, cut.height)
        let side = (border.insets.side * short).rounded()
        let top = (border.insets.top * short).rounded()
        let bottom = (border.insets.bottom * short).rounded()
        let canvas = FramePoint(x: cut.width + 2 * side, y: cut.height + top + bottom)
        // A border would change the shape, so a posted shape gets its missing sides back.
        let wanted = shape.ratio.map { ratio in
            canvas.x / canvas.y < ratio
                ? FramePoint(x: (canvas.y * ratio).rounded(), y: canvas.y)
                : FramePoint(x: canvas.x, y: (canvas.x / ratio).rounded())
        }
        let size = wanted ?? canvas
        let extraX = ((size.x - canvas.x) / 2).rounded(.down)
        let extraY = ((size.y - canvas.y) / 2).rounded(.down)
        return FinishLayout(
            cut: cut,
            canvasWidth: size.x,
            canvasHeight: size.y,
            photo: FrameRect(x: side + extraX, y: top + extraY, width: cut.width, height: cut.height),
            stampHeight: DateStamp.height * short,
            stampMargin: DateStamp.margin * short
        )
    }
}

/// Written next to a photo until it is developed. The look goes by its name, because its numbers may get better.
extension PhotoFinish: Codable {
    private enum Key: String, CodingKey { case look, shape, border, stamp, subject, product, isForTheAlbum, recut }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: Key.self)
        let id = try values.decode(String.self, forKey: .look)
        self.init(
            look: FilmLook.all.first { $0.id == id } ?? .natural,
            shape: try values.decode(PhotoShape.self, forKey: .shape),
            border: try values.decode(PhotoBorder.self, forKey: .border),
            stamp: try values.decodeIfPresent(String.self, forKey: .stamp),
            subject: try values.decodeIfPresent(FrameRect.self, forKey: .subject),
            product: try values.decodeIfPresent(ProductStyle.self, forKey: .product)
        )
        recut = try values.decodeIfPresent(Recut.self, forKey: .recut)
        isForTheAlbum = try values.decodeIfPresent(Bool.self, forKey: .isForTheAlbum) ?? false
    }

    public func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: Key.self)
        try values.encode(look.id, forKey: .look)
        try values.encode(shape, forKey: .shape)
        try values.encode(border, forKey: .border)
        try values.encodeIfPresent(stamp, forKey: .stamp)
        try values.encodeIfPresent(subject, forKey: .subject)
        try values.encodeIfPresent(product, forKey: .product)
        try values.encode(isForTheAlbum, forKey: .isForTheAlbum)
        try values.encodeIfPresent(recut, forKey: .recut)
    }
}

/// Makes finished versions of a photo. The app uses `RenderKit`, tests something simpler.
public protocol PhotoFinishing: Sendable {
    /// - Parameter longestSide: For a smaller version, in pixels.
    func version(of original: Data, as finish: PhotoFinish, longestSide: Double?) async -> Data?
}

/// Places in pixels, from the top left.
public struct FinishLayout: Equatable, Sendable {
    /// The part of the original that is used.
    public let cut: FrameRect
    public let canvasWidth: Double
    public let canvasHeight: Double
    /// Where that part lands on the canvas.
    public let photo: FrameRect
    public let stampHeight: Double
    public let stampMargin: Double
}
