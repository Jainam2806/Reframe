import CoreTransferable
import ReframeCore
import SwiftUI
import UniformTypeIdentifiers

/// The few choices that do not belong next to the shutter.
struct SettingsView: View {
    @Bindable var guide: GuideModel
    let version: AppVersion
    let telemetry: Telemetry

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Guidance", isOn: $guide.preferences.showsGuidance)
                    Toggle("Level", isOn: $guide.preferences.showsLevel)
                    Picker("Grid", selection: $guide.preferences.grid) {
                        Text("Thirds").tag(GridStyle.thirds)
                        Text("Golden ratio").tag(GridStyle.golden)
                        Text("Centre").tag(GridStyle.centre)
                        Text("Off").tag(GridStyle.off)
                    }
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
                    LabeledContent("Version", value: version.label)
                        .contentShape(.rect)
                        .onLongPressGesture { guide.preferences.showsDebug.toggle() }
                        .accessibilityElement(children: .combine)
                        .accessibilityAction(named: "Show measurements") { guide.preferences.showsDebug.toggle() }
                        .accessibilityIdentifier("version")
                } footer: {
                    Text("Reframe works on this iPhone alone. It has no account and sends nothing anywhere.")
                }
                if guide.preferences.showsDebug {
                    measurements
                }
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
    }

    private var measurements: some View {
        Section("Measurements") {
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                DebugReadout(snapshot: telemetry.snapshot())
            }
            ShareLink(item: LogFile(text: telemetry.report(header: logHeader)), preview: SharePreview("Reframe log")) {
                Label("Share the log", systemImage: "square.and.arrow.up")
            }
            .accessibilityIdentifier("share-log")
        }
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
    let text: String

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .plainText) { Data($0.text.utf8) }
            .suggestedFileName("Reframe log.txt")
    }
}
