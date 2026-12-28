import CoreTransferable
import ImageIO
import ReframeCore
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// The photos since the app was opened, over the whole screen, and the way to share each one as a post needs it.
struct LastShotView: View {
    let shots: [TakenPhoto]
    let finisher: (any PhotoFinishing)?
    var waitsForPhotos = false
    let hold: DeviceHold

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var current: Int?
    @Binding private var edits: ShotEdits
    @State private var isZoomed = false
    /// The picture for the share sheet, once it is ready.
    @State private var finished: (id: Int, image: UIImage)?
    let findRecut: (TakenPhoto) async -> Recut?
    /// Returns whether it worked.
    let saveVersion: (TakenPhoto, PhotoFinish) async -> Bool
    /// Takes the same photo again, for somebody who was behind the camera.
    let takeAgain: (TakenPhoto) -> Void
    /// Saves one that was not the best of its three.
    let keep: (TakenPhoto, PhotoFinish) async -> Bool
    /// The photo that begins with the picture from before the advice, until it has.
    @State private var revealed: Int?
    private let startTime: Duration?
    /// Which ones are not saved. It can change while this is open.
    let spares: Set<Int>
    /// Which ones may still turn out not to be saved.
    let undecided: Set<Int>

    /// - Parameter start: The photo to begin with. The others are a swipe away.
    init(
        shots: [TakenPhoto],
        edits: Binding<ShotEdits>,
        start: Int,
        startTime: Duration? = nil,
        finisher: (any PhotoFinishing)?,
        hold: DeviceHold = .portrait,
        waitsForPhotos: Bool = false,
        spares: Set<Int> = [],
        undecided: Set<Int> = [],
        findRecut: @escaping (TakenPhoto) async -> Recut?,
        saveVersion: @escaping (TakenPhoto, PhotoFinish) async -> Bool,
        takeAgain: @escaping (TakenPhoto) -> Void,
        keep: @escaping (TakenPhoto, PhotoFinish) async -> Bool
    ) {
        self.keep = keep
        _edits = edits
        self.startTime = startTime
        _revealed = State(initialValue: startTime == nil ? nil : start)
        self.findRecut = findRecut
        self.saveVersion = saveVersion
        self.spares = spares
        self.undecided = undecided
        self.takeAgain = takeAgain
        self.shots = shots
        self.finisher = finisher
        // The pages cannot run the other way, and nobody looks at photos like that for long.
        self.hold = hold == .upsideDown ? .portrait : hold
        self.waitsForPhotos = waitsForPhotos
        _current = State(initialValue: start)
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                pages
                topRow
            }
            if let shot, spares.contains(shot.id) {
                KeepButton {
                    let version = finish(of: shot)
                    Task { if await keep(shot, version) { edits.keep(version, of: shot) } }
                }
            } else if waitsForPhotos {
                photosAccess
            } else if let shot, let version = edits.version(of: shot), !undecided.contains(shot.id) {
                SaveVersionButton(isSaved: edits.isSaved(version, of: shot)) { save(version, of: shot) }
                    .disabled(edits.saving.contains(shot.id))
            }
            if shots.count > 1 { ShotRow(shots: shots, current: $current) }
            if finisher != nil, let shot { tray(for: shot) }
        }
        .background {
            ZStack { if let shot { PhotoGround(shot: shot).id(shot.id) } }
                .animation(.easeOut(duration: 0.3), value: current)
        }
        .accessibilityAction(.escape) { dismiss() }
        // Held sideways, the swipe down that closes this is the swipe to the photo before or after.
        .interactiveDismissDisabled(hold.isLandscape)
        .task(id: current) {
            guard finisher != nil, let shot, edits.recuts[shot.id] == nil else { return }
            let recut = await findRecut(shot)
            if !Task.isCancelled, let recut { edits.recuts[shot.id] = recut }
        }
    }

    private var shot: TakenPhoto? { shots.first { $0.id == current } ?? shots.last }

    private var place: Int { shots.firstIndex { $0.id == shot?.id } ?? 0 }

    /// It goes on when this is closed, and must not start twice.
    private func save(_ version: PhotoFinish, of shot: TakenPhoto) {
        edits.saving.insert(shot.id)
        Task {
            if await saveVersion(shot, version) { edits.note(version, isSavedFor: shot) }
            edits.saving.remove(shot.id)
        }
    }

    private func change(_ shot: TakenPhoto, to recut: Recut?) {
        var next = finish(of: shot)
        next.recut = recut
        edits.finishes[shot.id] = next
    }

    private func finish(of shot: TakenPhoto) -> PhotoFinish { edits.finishes[shot.id] ?? shot.finish }

    /// Side by side like in Photos. While one is zoomed in, a drag looks around in it.
    private var pages: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(Array(shots.enumerated()), id: \.element.id) { index, shot in
                    ShotPage(
                        shot: shot,
                        finish: finish(of: shot),
                        finisher: finisher,
                        label: String(localized: "Photo \(index + 1) of \(shots.count)"),
                        distance: abs(index - place),
                        hold: hold,
                        turnPage: turnPage,
                        isZoomed: $isZoomed,
                        startTime: shot.id == revealed ? startTime : nil,
                        onStart: { revealed = nil },
                        recut: edits.recuts[shot.id],
                        reframe: { change(shot, to: $0) },
                        onFinish: { finished = (shot.id, $0) }
                    )
                    .containerRelativeFrame([.horizontal, .vertical])
                    .accessibilityHidden(index != place)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $current)
        .scrollIndicators(.hidden)
        .scrollDisabled(isZoomed || shots.count < 2)
        .onChange(of: current) { isZoomed = false }
    }

    private func turnPage(by pages: Int) {
        guard pages != 0, shots.indices.contains(place + pages) else { return }
        withAnimation(reduceMotion ? nil : .respond) { current = shots[place + pages].id }
    }

    private func preview(of shot: TakenPhoto) -> Image {
        if let finished, finished.id == shot.id { return Image(uiImage: finished.image) }
        return Image(systemName: "photo")
    }

    private var topRow: some View {
        HStack {
            // Older ones are there.
            IconButton(title: "Open Photos", symbol: "photo.stack", hold: hold) {
                if let photos = URL(string: "photos-redirect://") { openURL(photos) }
            }
            .accessibilityIdentifier("open-photos")
            Spacer()
            if let shot, shot.canBeTakenAgain {
                TakeAgainButton { takeAgain(shot) }
                Spacer()
            }
            IconButton(title: "Close", symbol: "xmark", hold: hold) { dismiss() }
        }
        .environment(\.isOverPicture, true)
        .padding(8)
    }

    private var photosAccess: some View {
        Button {
            if let settings = URL(string: UIApplication.openSettingsURLString) { openURL(settings) }
        } label: {
            Label("Kept in Reframe. Allow Photos to add it.", systemImage: "exclamationmark.circle")
                .font(.subheadline)
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .frame(minHeight: Metrics.target)
                .background { Ground().clipShape(.capsule) }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16)
        .accessibilityHint("Opens Settings")
    }

    private func tray(for shot: TakenPhoto) -> some View {
        let finish = Binding {
            self.finish(of: shot)
        } set: {
            edits.finishes[shot.id] = $0
        }
        return VStack(spacing: 16) {
            Picker("Shape", selection: finish.shape) {
                Text("Full").tag(PhotoShape.original)
                Text("Post").tag(PhotoShape.portrait)
                Text("Square").tag(PhotoShape.square)
                Text("Story").tag(PhotoShape.story)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("shape")
            HStack(spacing: 0) {
                BorderRow(selection: finish.border)
                Spacer(minLength: 8)
                if let finisher {
                    ShareLink(
                        item: SharedPhoto(
                            original: shot.photo.file.data,
                            finish: finish.wrappedValue,
                            finisher: finisher
                        ),
                        preview: SharePreview(
                            "Photo",
                            image: Image(uiImage: UIImage(data: shot.quickData) ?? UIImage())
                        )
                    ) {
                        ViewThatFits(in: .horizontal) {
                            Label("Share", systemImage: "square.and.arrow.up").fixedSize()
                            Label("Share", systemImage: "square.and.arrow.up").labelStyle(.iconOnly)
                        }
                        .fontWeight(.semibold)
                        .padding(.horizontal, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    // The signal colour is for the moment to shoot alone.
                    .tint(Color(palette.ink))
                    .foregroundStyle(Color(palette.body))
                    .accessibilityIdentifier("share")
                }
            }
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        }
        .padding(16)
        .glassEffect(.regular, in: .rect(cornerRadius: 28))
        .padding(.horizontal, 12)
        .padding(.bottom, 4)
        .sensoryFeedback(.selection, trigger: edits.finishes)
    }
}

extension PhotoBorder {
    var name: String {
        switch self {
        case .none: String(localized: "No border")
        case .white: String(localized: "White border")
        case .black: String(localized: "Black border")
        case .film: String(localized: "Film strip")
        }
    }
}

/// Made in full size only when an app takes it, so the share sheet opens at once.
private struct SharedPhoto: Transferable {
    let original: Data
    let finish: PhotoFinish
    let finisher: any PhotoFinishing

    private struct NotFinished: Error {}

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .heic) { photo in
            let data = await photo.finisher.version(of: photo.original, as: photo.finish, longestSide: nil)
            guard let data else { throw NotFinished() }
            return data
        }
        .suggestedFileName("Reframe.heic")
    }
}

/// Reads a large photo at the size of the screen. A whole one would take a hundred megabytes.
enum ScreenImage {
    @concurrent
    static func decode(_ data: Data, longestSide: Int) async -> UIImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: longestSide,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
            let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { return nil }
        return UIImage(cgImage: image)
    }
}
