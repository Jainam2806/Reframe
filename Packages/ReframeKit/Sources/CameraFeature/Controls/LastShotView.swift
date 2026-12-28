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

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.palette) private var palette
    @State private var current: Int?
    /// What was changed here, by photo. Everything else stays as it was taken.
    @State private var changes: [Int: PhotoFinish] = [:]
    @State private var isZoomed = false
    /// The picture for the share sheet, once it is ready.
    @State private var finished: (id: Int, image: UIImage)?
    /// What was found to be better, by photo.
    @State private var recuts: [Int: Recut] = [:]
    /// The versions that are in Photos, too.
    @State private var savedVersions: [Int: PhotoFinish] = [:]
    let findRecut: (TakenPhoto) async -> Recut?
    /// Returns whether it worked.
    let saveVersion: (TakenPhoto, PhotoFinish) async -> Bool
    @State private var isSaving = false
    /// Takes the same photo again, for somebody who was behind the camera.
    let takeAgain: (TakenPhoto) -> Void
    /// Saves one that was not the best of its three.
    let keep: (TakenPhoto) -> Void
    /// The photo that begins with the picture from before the advice, until it has.
    @State private var revealed: Int?
    private let startTime: Duration?
    /// Which ones are not saved. It can change while this is open.
    let spares: Set<Int>

    /// - Parameter start: The photo to begin with. The others are a swipe away.
    init(
        shots: [TakenPhoto],
        start: Int,
        startTime: Duration? = nil,
        finisher: (any PhotoFinishing)?,
        waitsForPhotos: Bool = false,
        spares: Set<Int> = [],
        findRecut: @escaping (TakenPhoto) async -> Recut?,
        saveVersion: @escaping (TakenPhoto, PhotoFinish) async -> Bool,
        takeAgain: @escaping (TakenPhoto) -> Void,
        keep: @escaping (TakenPhoto) -> Void
    ) {
        self.keep = keep
        self.startTime = startTime
        _revealed = State(initialValue: startTime == nil ? nil : start)
        self.findRecut = findRecut
        self.saveVersion = saveVersion
        self.spares = spares
        self.takeAgain = takeAgain
        self.shots = shots
        self.finisher = finisher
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
                KeepButton { keep(shot) }
            } else if waitsForPhotos {
                photosAccess
            } else if let shot, finish(of: shot).recut != nil {
                let version = finish(of: shot)
                SaveVersionButton(isSaved: savedVersions[shot.id] == version) {
                    isSaving = true
                    Task {
                        if await saveVersion(shot, version) { savedVersions[shot.id] = version }
                        isSaving = false
                    }
                }
                .disabled(isSaving)
            }
            if shots.count > 1 { ShotRow(shots: shots, current: $current) }
            if finisher != nil, let shot { tray(for: shot) }
        }
        .background {
            ZStack { if let shot { PhotoGround(shot: shot).id(shot.id) } }
                .animation(.easeOut(duration: 0.3), value: current)
        }
        .accessibilityAction(.escape) { dismiss() }
        .task(id: current) {
            guard finisher != nil, let shot, recuts[shot.id] == nil else { return }
            let recut = await findRecut(shot)
            if !Task.isCancelled, let recut { recuts[shot.id] = recut }
        }
    }

    private var shot: TakenPhoto? { shots.first { $0.id == current } ?? shots.last }

    private var place: Int { shots.firstIndex { $0.id == shot?.id } ?? 0 }

    private func change(_ shot: TakenPhoto, to recut: Recut?) {
        var next = finish(of: shot)
        next.recut = recut
        changes[shot.id] = next
    }

    private func finish(of shot: TakenPhoto) -> PhotoFinish { changes[shot.id] ?? shot.finish }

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
                        isZoomed: $isZoomed,
                        startTime: shot.id == revealed ? startTime : nil,
                        onStart: { revealed = nil },
                        recut: recuts[shot.id],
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

    private func preview(of shot: TakenPhoto) -> Image {
        if let finished, finished.id == shot.id { return Image(uiImage: finished.image) }
        return Image(systemName: "photo")
    }

    private var topRow: some View {
        HStack {
            // Older ones are there.
            IconButton(title: "Open Photos", symbol: "photo.stack") {
                if let photos = URL(string: "photos-redirect://") { openURL(photos) }
            }
            .accessibilityIdentifier("open-photos")
            Spacer()
            // Whoever took a selfie is in it.
            if let shot, shot.finish.product == nil, shot.side == .back {
                TakeAgainButton { takeAgain(shot) }
                Spacer()
            }
            IconButton(title: "Close", symbol: "xmark") { dismiss() }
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
            changes[shot.id] = $0
        }
        return VStack(spacing: 16) {
            Picker("Shape", selection: finish.shape) {
                Text("Full").tag(PhotoShape.original)
                Text("4:5").tag(PhotoShape.portrait)
                Text("1:1").tag(PhotoShape.square)
                Text("9:16").tag(PhotoShape.story)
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
        .sensoryFeedback(.selection, trigger: changes)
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
