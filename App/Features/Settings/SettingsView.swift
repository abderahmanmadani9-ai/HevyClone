import SwiftUI

/// S22 (first part): units and the workout settings the slice uses.
struct SettingsView: View {
    @Environment(WorkoutSession.self) private var session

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
            }
            .listRowBackground(Palette.surface)

            Section {
                Picker("Default rest timer", selection: restBinding) {
                    ForEach(Self.restChoices, id: \.self) { s in
                        Text(s == 0 ? "Off" : Format.duration(s)).tag(s)
                    }
                }
                Toggle("Count warm-up sets in stats", isOn: binding(\.includeWarmupsInStats))
                Toggle("Keep the screen on during a workout", isOn: binding(\.keepAwake))
            } header: {
                Text("Workout")
            } footer: {
                Text("The default rest timer applies to exercises whose rest you haven't set by hand.")
            }
            .listRowBackground(Palette.surface)
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .tint(Palette.accent)
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func binding<T>(_ keyPath: WritableKeyPath<AppSettings, T>) -> Binding<T> {
        Binding(
            get: { session.settings[keyPath: keyPath] },
            set: { value in
                var s = session.settings
                s[keyPath: keyPath] = value
                session.updateSettings(s)
            })
    }

    private var restBinding: Binding<Int> {
        Binding(
            get: { session.settings.defaultRestSeconds ?? 0 },
            set: { value in
                var s = session.settings
                s.defaultRestSeconds = value == 0 ? nil : value
                session.updateSettings(s)
            })
    }
}
