import ReframeCore
import SwiftUI
import UIKit

/// A photo to look at closely: pinch or double tap to zoom in, drag to look around, rest a finger to compare.
///
/// UIKit's scroll view already does all of this the way the Photos app does.
struct ZoomablePhoto: UIViewRepresentable {
    let image: UIImage
    let label: String
    let canCompare: Bool
    let isInView: Bool
    let hold: DeviceHold
    /// Goes on by so many photos.
    let turnPage: (Int) -> Void
    @Binding var isZoomed: Bool
    /// True while the person wants to see the original.
    let compare: (Bool) -> Void

    func makeUIView(context: Context) -> PhotoScrollView { PhotoScrollView() }

    func updateUIView(_ view: PhotoScrollView, context: Context) {
        view.onCompare = compare
        view.onZoom = { if isInView, isZoomed != $0 { isZoomed = $0 } }
        view.pageSwipe.isEnabled = isInView && hold.isLandscape
        view.pageSwipe.onSwipe = { turnPage(hold.pages(across: $0.x, down: $0.y)) }
        view.show(image)
        view.describe(as: label, canCompare: canCompare)
        // Whoever comes back finds the whole photo again.
        if !isInView, view.zoomScale > view.minimumZoomScale {
            view.setZoomScale(view.minimumZoomScale, animated: false)
        }
    }
}

final class PhotoScrollView: UIScrollView, UIScrollViewDelegate {
    private let picture = UIImageView()
    private var laidOutSize = CGSize.zero
    private var isComparing = false
    private var canCompare = false
    var onCompare: (Bool) -> Void = { _ in }
    var onZoom: (Bool) -> Void = { _ in }
    let pageSwipe = PageSwipe.ready()

    init() {
        super.init(frame: .zero)
        delegate = self
        maximumZoomScale = 5
        showsHorizontalScrollIndicator = false
        showsVerticalScrollIndicator = false
        contentInsetAdjustmentBehavior = .never
        picture.contentMode = .scaleAspectFit
        picture.isAccessibilityElement = true
        picture.accessibilityTraits = .image
        picture.accessibilityIdentifier = "photo"
        addSubview(picture)
        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(toggleZoom))
        doubleTap.numberOfTapsRequired = 2
        addGestureRecognizer(doubleTap)
        let rest = UILongPressGestureRecognizer(target: self, action: #selector(press))
        rest.minimumPressDuration = 0.4
        addGestureRecognizer(rest)
        addGestureRecognizer(pageSwipe)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    func describe(as label: String, canCompare: Bool) {
        picture.accessibilityLabel = label
        guard canCompare != self.canCompare else { return }
        self.canCompare = canCompare
        let action = UIAccessibilityCustomAction(
            name: String(localized: "Compare with the original"),
            target: self,
            selector: #selector(toggleComparison)
        )
        picture.accessibilityCustomActions = canCompare ? [action] : []
    }

    @objc private func toggleComparison() -> Bool {
        isComparing.toggle()
        onCompare(isComparing)
        let words = isComparing ? String(localized: "Original") : String(localized: "With your look")
        UIAccessibility.post(notification: .announcement, argument: words)
        return true
    }

    /// Another version of the same photo keeps the place and the zoom.
    func show(_ image: UIImage) {
        guard picture.image !== image else { return }
        let old = picture.image?.size
        let isSameShape = old.map { abs($0.width / $0.height - image.size.width / image.size.height) < 0.01 } ?? false
        if isSameShape {
            // Fades instead of snapping when the sharp version is ready.
            UIView.transition(with: picture, duration: 0.2, options: .transitionCrossDissolve) {
                self.picture.image = image
            }
        } else {
            picture.image = image
            laidOutSize = .zero
            setNeedsLayout()
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if bounds.size != laidOutSize, let image = picture.image, bounds.width > 0, image.size.height > 0 {
            let old = laidOutSize
            laidOutSize = bounds.size
            let zoom = zoomScale
            // The middle of what was on the screen before, which had another shape when the phone was turned.
            let before = old == .zero ? bounds.size : old
            let place = CGPoint(
                x: (contentOffset.x + before.width / 2) / max(contentSize.width, 1),
                y: (contentOffset.y + before.height / 2) / max(contentSize.height, 1)
            )
            zoomScale = 1
            let scale = min(bounds.width / image.size.width, bounds.height / image.size.height)
            picture.frame = CGRect(x: 0, y: 0, width: image.size.width * scale, height: image.size.height * scale)
            contentSize = picture.frame.size
            zoomScale = zoom
            centre()
            if zoom > minimumZoomScale { goBack(to: place) }
        }
        centre()
    }

    /// - Parameter place: What was in the middle of the screen, in shares of the photo.
    private func goBack(to place: CGPoint) {
        let furthest = CGPoint(
            x: max(contentSize.width - bounds.width, -contentInset.left),
            y: max(contentSize.height - bounds.height, -contentInset.top)
        )
        contentOffset = CGPoint(
            x: min(max(place.x * contentSize.width - bounds.width / 2, -contentInset.left), furthest.x),
            y: min(max(place.y * contentSize.height - bounds.height / 2, -contentInset.top), furthest.y)
        )
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { picture }

    func scrollViewDidZoom(_ scrollView: UIScrollView) { centre() }

    /// Two fingers are no swipe to the next photo.
    func scrollViewWillBeginZooming(_ scrollView: UIScrollView, with view: UIView?) { onZoom(true) }

    func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) {
        onZoom(scale > minimumZoomScale * 1.01)
    }

    @objc private func press(_ rest: UILongPressGestureRecognizer) {
        guard canCompare else { return }
        switch rest.state {
        case .began: onCompare(true)
        case .ended, .cancelled, .failed: onCompare(false)
        default: break
        }
    }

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
            // Without an animation nobody else would say so.
            onZoom(false)
            setZoomScale(minimumZoomScale, animated: !UIAccessibility.isReduceMotionEnabled)
            return
        }
        onZoom(true)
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

/// Turns the page while the phone is held sideways.
///
/// The pages lie side by side on the portrait screen, which is up and down for whoever holds it sideways. Down is also
/// how the system closes a photo that grew out of its small picture, so everything around the photo waits for this one.
final class PageSwipe: UIPanGestureRecognizer, UIGestureRecognizerDelegate {
    /// Gets how far the finger went on the portrait screen.
    var onSwipe: (CGPoint) -> Void = { _ in }

    static func ready() -> PageSwipe {
        let swipe = PageSwipe(target: nil, action: nil)
        swipe.maximumNumberOfTouches = 1
        swipe.isEnabled = false
        swipe.delegate = swipe
        swipe.addTarget(swipe, action: #selector(move))
        return swipe
    }

    /// While the photo is zoomed in, a drag looks around in it.
    private var isWhole: Bool {
        guard let photo = view as? UIScrollView else { return false }
        return photo.zoomScale <= photo.minimumZoomScale * 1.01 && !photo.isZooming
    }

    @objc private func move() {
        if state == .ended, isWhole { onSwipe(translation(in: nil)) }
    }

    func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
        // The photo is turned with the phone, so this is sideways for the person.
        let way = velocity(in: view)
        return isWhole && abs(way.x) > abs(way.y)
    }

    func gestureRecognizer(
        _ recognizer: UIGestureRecognizer,
        shouldBeRequiredToFailBy other: UIGestureRecognizer
    ) -> Bool {
        guard let view, let around = other.view else { return false }
        return around !== view && view.isDescendant(of: around)
    }
}
