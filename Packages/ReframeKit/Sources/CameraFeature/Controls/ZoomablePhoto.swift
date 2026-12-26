import SwiftUI
import UIKit

/// A photo to look at closely: pinch or double tap to zoom in, drag to look around.
///
/// UIKit's scroll view already does all of this the way the Photos app does.
struct ZoomablePhoto: UIViewRepresentable {
    let image: UIImage

    func makeUIView(context: Context) -> PhotoScrollView { PhotoScrollView() }

    func updateUIView(_ view: PhotoScrollView, context: Context) { view.show(image) }
}

final class PhotoScrollView: UIScrollView, UIScrollViewDelegate {
    private let picture = UIImageView()
    private var laidOutSize = CGSize.zero

    init() {
        super.init(frame: .zero)
        delegate = self
        maximumZoomScale = 5
        showsHorizontalScrollIndicator = false
        showsVerticalScrollIndicator = false
        contentInsetAdjustmentBehavior = .never
        picture.contentMode = .scaleAspectFit
        picture.isAccessibilityElement = true
        picture.accessibilityLabel = String(localized: "Last photo")
        picture.accessibilityTraits = .image
        picture.accessibilityIdentifier = "photo"
        addSubview(picture)
        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(toggleZoom))
        doubleTap.numberOfTapsRequired = 2
        addGestureRecognizer(doubleTap)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    /// A sharper version of the same photo keeps the zoom.
    func show(_ image: UIImage) {
        guard picture.image !== image else { return }
        picture.image = image
        laidOutSize = .zero
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if bounds.size != laidOutSize, let image = picture.image, bounds.width > 0, image.size.height > 0 {
            laidOutSize = bounds.size
            let zoom = zoomScale
            zoomScale = 1
            let scale = min(bounds.width / image.size.width, bounds.height / image.size.height)
            picture.frame = CGRect(x: 0, y: 0, width: image.size.width * scale, height: image.size.height * scale)
            contentSize = picture.frame.size
            zoomScale = zoom
        }
        centre()
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { picture }

    func scrollViewDidZoom(_ scrollView: UIScrollView) { centre() }

    /// Keeps a photo that is smaller than the screen in the middle.
    private func centre() {
        contentInset = UIEdgeInsets(
            top: max(0, (bounds.height - contentSize.height) / 2),
            left: max(0, (bounds.width - contentSize.width) / 2),
            bottom: 0,
            right: 0
        )
    }

    @objc private func toggleZoom(_ tap: UITapGestureRecognizer) {
        guard zoomScale <= minimumZoomScale else {
            setZoomScale(minimumZoomScale, animated: !UIAccessibility.isReduceMotionEnabled)
            return
        }
        let place = tap.location(in: picture)
        let size = CGSize(width: bounds.width / 2.5, height: bounds.height / 2.5)
        let part = CGRect(
            x: place.x - size.width / 2,
            y: place.y - size.height / 2,
            width: size.width,
            height: size.height
        )
        zoom(to: part, animated: !UIAccessibility.isReduceMotionEnabled)
    }
}
