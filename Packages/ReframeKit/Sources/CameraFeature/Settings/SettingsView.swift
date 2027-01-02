import CoreTransferable
import ReframeCore
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// The few choices that do not belong next to the shutter.
struct SettingsView: View {
    @Bindable var guide: GuideModel
    @Bindable var places: PlaceModel
    let version: AppVersion
    let telemetry: Telemetry
    let allowAlbum: () async -> Bool

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(EndReminder.self) private var reminder
    @State private var isAlbumRefused = false
    @State private var diaries: [URL] = []

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Guidance", isOn: $guide.preferences.showsGuidance)
                        .accessibilityIdentifier("guidance")
                    Toggle("Level", isOn: $guide.preferences.showsLevel)
                    Picker("Grid", selection: $guide.preferences.grid) {
                        Text("Thirds").tag(GridStyle.thirds)
                        Text("Golden ratio").tag(GridStyle.golden)
                        Text("Centre").tag(GridStyle.centre)
                        Text("Off").tag(GridStyle.off)
                    }
                } footer: {
                    Text(
                        """
                        Tap the words to see why. Hold them for quiet until next time. When it says to step back, look \
                        behind you first.
                        """
                    )
                }
                Section {
                    Picker("Border", selection: $guide.preferences.border) {
                        ForEach(PhotoBorder.allCases, id: \.self) { Text($0.name).tag($0) }
                    }
                    Picker("Date on photos", selection: $guide.preferences.stamp) {
                        ForEach(DateStamp.Style.allCases, id: \.self) { style in
                            Text(DateStamp.text(for: .now, style: style) ?? String(localized: "Off")).tag(style)
                        }
                    }
                } footer: {
                    Text("Photos keeps the original. Open a photo there and choose Revert to take the look off.")
                }
                Section {
                    Toggle("Three quick photos of groups", isOn: $guide.preferences.takesThree)
                        .accessibilityIdentifier("three")
                } footer: {
                    Text(
                        """
                        Taken without flash. Saves the one where most eyes are open. The other two stay next to it \
                        in Reframe for a while, and can be kept too.
                        """
                    )
                }
                Section {
                    Toggle("Mirror selfies", isOn: $guide.preferences.mirrorsSelfies)
                        .accessibilityIdentifier("mirror")
                } footer: {
                    Text("Saves selfies as you saw them on the screen. Writing in them then reads backwards.")
                }
                Section {
                    Toggle("Save where photos were taken", isOn: $guide.preferences.savesPlaces)
                        .accessibilityIdentifier("places")
                } footer: {
                    Text(
                        """
                        Photos then shows them on its map, and can include the place when you share from there. \
                        Photos you share from Reframe do not carry it, and product photos never get one.
                        """
                    )
                }
                products
                Section {
                    LabeledContent("Version", value: version.label)
                        .contentShape(.rect)
                        .onLongPressGesture { guide.preferences.showsDebug.toggle() }
                        .accessibilityElement(children: .combine)
                        .accessibilityAction(named: "Show measurements") { guide.preferences.showsDebug.toggle() }
                        .accessibilityIdentifier("version")
                    if let end = version.end(after: .now) {
                        LabeledContent("Opens until") { Text(end, format: .dateTime.weekday().day().month().hour()) }
                            .accessibilityElement(children: .combine)
                            .accessibilityIdentifier("opens-until")
                    }
                    remindRow
                } footer: {
                    Text(about)
                }
                if guide.preferences.showsDebug {
                    measurements
                }
            }
            .alert("Photos said no to the album", isPresented: $isAlbumRefused) {
                Button("Open Settings") {
                    if let settings = URL(string: UIApplication.openSettingsURLString) { openURL(settings) }
                }
                Button("Not now", role: .cancel) {}
            } message: {
                Text("Your photos still go to your library. The album needs full access to Photos.")
            }
            .alert("Reframe may not see where you are", isPresented: $places.isRefused) {
                Button("Open Settings") {
                    if let settings = URL(string: UIApplication.openSettingsURLString) { openURL(settings) }
                }
                Button("Not now", role: .cancel) {}
            } message: {
                Text(
                    """
                    Your photos are saved without a place. To change that, allow Location for Reframe, and check that \
                    Location Services are on.
                    """
                )
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .sensoryFeedback(.selection, trigger: guide.preferences.showsDebug)
        .onChange(of: guide.preferences.showsDebug) { _, isOn in if !isOn { telemetry.diary?.file.deleteAll() } }
    }

    @ViewBuilder private var remindRow: some View {
        switch reminder.loudness {
        case .quiet:
            Button("Remind me the evening before") { Task { await reminder.ask() } }
                .accessibilityIdentifier("remind")
        case .off:
            Button("No reminder, because notifications are off") {
                if let settings = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(settings) }
            }
            .accessibilityHint("Opens Settings")
        case .seen, nil: EmptyView()
        }
    }

    private var about: LocalizedStringKey {
        version.end(after: .now) == nil
            ? "Reframe works on this iPhone alone. It has no account and sends nothing anywhere."
            : """
            Reframe works on this iPhone alone. It has no account and sends nothing anywhere. Install it again from \
            the computer before that day. Your settings and photos stay.
            """
    }

    private var products: some View {
        Section {
            Toggle("Product mode", isOn: $guide.preferences.isShootingProducts.animation())
                .accessibilityIdentifier("product-mode")
            if guide.preferences.isShootingProducts {
                Picker("Shape", selection: $guide.preferences.product.shape) {
                    Text("Square").tag(PhotoShape.square)
                    Text("Post").tag(PhotoShape.portrait)
                }
                Picker("Place", selection: $guide.preferences.product.placement) {
                    Text("Middle").tag(ProductStyle.Placement.centre)
                    Text("To one side").tag(ProductStyle.Placement.third)
                }
                Stepper(value: $guide.preferences.product.margin, in: ProductStyle.margins, step: 0.02) {
                    LabeledContent("Room around it") {
                        Text(guide.preferences.product.margin, format: .percent.precision(.fractionLength(0)))
                    }
                }
                Toggle("Reframe album", isOn: album)
            }
        } header: {
            Text("Products")
        } footer: {
            Text(
                guide.preferences.isShootingProducts
                    ? "Every product gets the same shape, room and look. The album needs access to your whole library."
                    : "For a shop: every photo with the same shape and room, and a word when the background is busy."
            )
        }
    }

    /// The switch only stays on when Photos agrees.
    private var album: Binding<Bool> {
        Binding {
            guide.preferences.usesTheAlbum
        } set: { isOn in
            guide.preferences.usesTheAlbum = isOn
            guard isOn else { return }
            Task {
                guard await !allowAlbum() else { return }
                guide.preferences.usesTheAlbum = false
                isAlbumRefused = true
            }
        }
    }

    private var measurements: some View {
        Section {
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                DebugReadout(snapshot: telemetry.snapshot())
            }
            ShareLink(item: LogFile(telemetry: telemetry, header: logHeader), preview: SharePreview("Reframe log")) {
                Label("Share the log", systemImage: "square.and.arrow.up")
            }
            .accessibilityIdentifier("share-log")
            if !diaries.isEmpty {
                ShareLink(items: diaries) {
                    Label("Share what the guidance saw", systemImage: "square.and.arrow.up")
                }
            }
        } header: {
            Text("Measurements")
        } footer: {
            Text(
                """
                Reframe keeps a short log of what it said and how fast it was. While these are on, it also writes \
                down where people and things were in the picture: boxes and numbers, without pictures and without the \
                place. Switching these off deletes that. All of it stays on this iPhone until you share it.
                """
            )
        }
        .onAppear(perform: findDiaries)
    }

    /// Looked up when the section appears, because the disk is no place to look while drawing.
    private func findDiaries() {
        diaries = telemetry.diary?.file.files ?? []
    }

    private var logHeader: String {
        "Reframe \(version.label), iOS \(ProcessInfo.processInfo.operatingSystemVersionString)"
    }
}

/// The numbers that say how well the app keeps up. Also shown over the picture while measuring.
struct DebugReadout: View {
    let snapshot: Telemetry.Snapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            row("Camera", "\(whole(snapshot.framesPerSecond)) fps")
            row("Analysis", "\(whole(snapshot.analysesPerSecond)) a second")
            row("Analysis time", "\(whole(snapshot.analysisMedian)) ms, slow \(whole(snapshot.analysisSlow)) ms")
            row("First picture", snapshot.firstPicture.map { "\(whole($0)) ms" } ?? "not yet")
            row("Shutter", snapshot.shutterLag.map { "\(whole($0)) ms" } ?? "not yet")
        }
        .font(.caption.monospacedDigit())
        .accessibilityIdentifier("measurements")
    }

    private func row(_ name: LocalizedStringKey, _ value: String) -> some View {
        HStack {
            Text(name)
            Spacer(minLength: 12)
            Text(verbatim: value)
        }
    }

    private func whole(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(0))) }
}

/// The log as a plain text file that any app can open.
private struct LogFile: Transferable {
    let telemetry: Telemetry
    let header: String

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .plainText) { Data($0.telemetry.report(header: $0.header).utf8) }
            .suggestedFileName("Reframe log.txt")
    }
}

/// The readout over the picture, when somebody has asked for it.
struct Measurements: View {
    let guide: GuideModel

    var body: some View {
        if guide.preferences.showsDebug {
            TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                DebugReadout(snapshot: guide.telemetry.snapshot())
            }
            .foregroundStyle(.white)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .padding(10)
            .background(.black.opacity(0.6), in: .rect(cornerRadius: 10))
            .fixedSize()
            .padding(16)
            .allowsHitTesting(false)
        }
    }
}
