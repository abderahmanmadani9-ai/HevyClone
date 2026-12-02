import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// S22: units, appearance, workout behaviour and data export.
struct SettingsView: View {
    @Environment(WorkoutSession.self) private var session
    @State private var exportURL: ExportFile?
    @State private var exportError: String?
    @State private var importing = false
    @State private var importResult: String?
    @State private var confirmReset = false
    @State private var resetResult: String?

    struct ExportFile: Identifiable { let id = UUID(); let url: URL }

    private static let restChoices: [Int] = [0, 30, 45, 60, 75, 90, 120, 150, 180, 240, 300]

    var body: some View {
        Form {
            Section("Units") {
                Picker("Weight", selection: binding(\.weightUnit)) {
                    Text("Kilograms").tag(WeightUnit.kg)
                    Text("Pounds").tag(WeightUnit.lbs)
                }
                Picker("Distance", selection: binding(\.distanceUnit)) {
                    Text("Kilometres").tag(DistanceUnit.km)
                    Text("Miles").tag(DistanceUnit.mi)
                }
                Picker("Week starts on", selection: binding(\.firstDayOfWeek)) {
                    Text("Monday").tag(2)
                    Text("Sunday").tag(1)
                    Text("Saturday").tag(7)
                }
            }
            .listRowBackground(Palette.surface)

            Section("Language") {
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                } label: {
                    Label("Change the language in iOS Settings", systemImage: "globe")
                }
            }
            .listRowBackground(Palette.surface)

            Section {
                Picker("Default rest timer", selection: restBinding) {
                    ForEach(Self.restChoices, id: \.self) { s in
                        Text(s == 0 ? "Off" : Format.duration(s)).tag(s)
                    }
                }
                Toggle("Sound when rest ends", isOn: Binding(
                    get: { session.settings.soundVolume != .off },
                    set: { on in update { $0.soundVolume = on ? .normal : .off } }))
                Picker("Previous values", selection: binding(\.previousValuesSource)) {
                    Text("Last time, any workout").tag(PreviousValuesSource.any)
                    Text("Last time in this routine").tag(PreviousValuesSource.sameRoutine)
                }
            } header: {
                Text("Rest and previous values")
            } footer: {
                Text("The default rest applies to exercises whose rest you haven't set by hand. The sound plays when the app is open; a notification alerts you when it's in the background.")
            }
            .listRowBackground(Palette.surface)

            Section {
                Toggle("RPE column", isOn: binding(\.rpeEnabled))
                Toggle("Warm-up calculator", isOn: binding(\.warmupCalculatorEnabled))
                Toggle("Plate calculator", isOn: binding(\.plateCalculatorEnabled))
                Toggle("Jump to the next exercise in a superset", isOn: binding(\.smartSupersetScroll))
                Toggle("Timer button on timed sets", isOn: binding(\.inlineTimer))
                Toggle("Celebrate new records live", isOn: binding(\.livePrEnabled))
                Toggle("Keep the screen on during a workout", isOn: binding(\.keepAwake))
                Toggle("Count warm-up sets in stats", isOn: binding(\.includeWarmupsInStats))
            } header: {
                Text("During a workout")
            } footer: {
                Text("RPE is how hard a set felt, from 6 to 10 (10 = nothing left). The calculators live in each exercise's ⋯ menu.")
            }
            .listRowBackground(Palette.surface)

            Section {
                Menu {
                    ForEach(CSVExportFormat.allCases, id: \.self) { format in
                        Button(format.title) {
                            do {
                                exportURL = ExportFile(url: try session.db.exportCSV(settings: session.settings, format: format))
                            } catch {
                                exportError = error.localizedDescription
                            }
                        }
                    }
                } label: {
                    Label("Export workouts (CSV)", systemImage: "square.and.arrow.up")
                }
                Button {
                    importing = true
                } label: {
                    Label("Import workouts (CSV)", systemImage: "square.and.arrow.down")
                }
                Button {
                    do {
                        let n = try session.db.createRoutinesFromHistory()
                        session.noteHistoryChanged()
                        importResult = n == 0
                            ? String(localized: "No new routine: no workout name comes back at least twice, or its routine already exists.")
                            : String(localized: "\(n) routines created from your history.")
                    } catch {
                        importResult = error.localizedDescription
                    }
                } label: {
                    Label("Create routines from my history", systemImage: "wand.and.stars")
                }
            } header: {
                Text("Your data")
            } footer: {
                Text("One line per set, for a spreadsheet or a backup. Everything is stored only on this iPhone, so export now and then. Export as Forge, Hevy-style or Strong-style CSV. Import reads Forge, Hevy and Strong exports; workouts already in the app are skipped, nothing is deleted. A workout name that comes back at least twice becomes a routine.")
            }
            .listRowBackground(Palette.surface)

            Section {
                Button(role: .destructive) {
                    confirmReset = true
                } label: {
                    Label("Reset the exercise library", systemImage: "arrow.counterclockwise")
                }
            } header: {
                Text("Exercise library")
            } footer: {
                Text("Puts the 40 ranked exercises back as shipped (names, muscles, input modes). Your workouts, custom exercises, notes and photos are kept.")
            }
            .listRowBackground(Palette.surface)
        }
        .scrollContentBackground(.hidden)
        .confirmationDialog("Reset the exercise library?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Reset", role: .destructive) {
                do {
                    try session.db.resetExerciseLibrary()
                    session.noteHistoryChanged()
                    resetResult = String(localized: "The library has its 40 ranked exercises again.")
                } catch {
                    resetResult = error.localizedDescription
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Built-in exercises your history no longer matches become custom exercises. Nothing you logged is deleted.")
        }
        .alert("Exercise library", isPresented: Binding(get: { resetResult != nil }, set: { if !$0 { resetResult = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(resetResult ?? "")
        }
        .screenBackground()
        .tint(Palette.accent)
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(isPresented: $importing, allowedContentTypes: [.commaSeparatedText, .plainText, .text, .data]) { result in
            do {
                let url = try result.get()
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                let data = try Data(contentsOf: url)
                guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
                    throw ImportError.unreadable
                }
                let s = try session.db.importCSV(text)
                session.noteHistoryChanged()
                importResult = String(localized: "Imported \(s.workoutsImported) workouts and \(s.setsImported) sets. Skipped \(s.workoutsSkipped) already in the app. New exercises: \(s.exercisesCreated).")
                    + (s.routinesCreated > 0 ? " " + String(localized: "New routines: \(s.routinesCreated).") : "")
            } catch {
                importResult = error.localizedDescription
            }
        }
        .alert("Import", isPresented: Binding(get: { importResult != nil }, set: { if !$0 { importResult = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(importResult ?? "")
        }
        .sheet(item: $exportURL) { file in
            ActivityView(items: [file.url])
        }
        .alert("Export failed", isPresented: Binding(get: { exportError != nil }, set: { if !$0 { exportError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(exportError ?? "")
        }
    }

    private func update(_ change: (inout AppSettings) -> Void) {
        var s = session.settings
        change(&s)
        session.updateSettings(s)
    }

    private func binding<T>(_ keyPath: WritableKeyPath<AppSettings, T>) -> Binding<T> {
        Binding(
            get: { session.settings[keyPath: keyPath] },
            set: { value in update { $0[keyPath: keyPath] = value } })
    }

    private var restBinding: Binding<Int> {
        Binding(
            get: { session.settings.defaultRestSeconds ?? 0 },
            set: { value in update { $0.defaultRestSeconds = value == 0 ? nil : value } })
    }
}

/// The iOS share sheet.
struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
