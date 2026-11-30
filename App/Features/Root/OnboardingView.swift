import SwiftUI

/// S01: units and week start, once, on first launch.
struct OnboardingView: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var weight: WeightUnit = .kg
    @State private var distance: DistanceUnit = .km
    @State private var weekStart = 2

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: Space.xs) {
                        Image(systemName: "hammer.fill")
                            .font(.system(size: Layout.emptyIcon))
                            .foregroundStyle(Palette.accentText)
                            .accessibilityHidden(true)
                        Text("Welcome to Forge")
                            .font(TypeScale.xl)
                        Text("Your workouts stay on this iPhone. Pick your units; you can change them later in Settings.")
                            .font(TypeScale.sm)
                            .foregroundStyle(Palette.textMuted)
                    }
                    .padding(.vertical, Space.xs)
                }
                Section("Units") {
                    Picker("Weight", selection: $weight) {
                        Text("Kilograms").tag(WeightUnit.kg)
                        Text("Pounds").tag(WeightUnit.lbs)
                    }
                    .pickerStyle(.segmented)
                    Picker("Distance", selection: $distance) {
                        Text("Kilometres").tag(DistanceUnit.km)
                        Text("Miles").tag(DistanceUnit.mi)
                    }
                    .pickerStyle(.segmented)
                    Picker("Week starts on", selection: $weekStart) {
                        Text("Monday").tag(2)
                        Text("Sunday").tag(1)
                    }
                    .pickerStyle(.segmented)
                }
                Section {
                    Button("Start training") { save() }
                        .buttonStyle(.app(.primary, size: .lg, fullWidth: true))
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                }
            }
            .tint(Palette.accent)
            .onAppear {
                weight = session.settings.weightUnit
                distance = session.settings.distanceUnit
                weekStart = session.settings.firstDayOfWeek
            }
        }
        .interactiveDismissDisabled()
    }

    private func save() {
        var s = session.settings
        s.weightUnit = weight
        s.distanceUnit = distance
        s.firstDayOfWeek = weekStart
        s.onboardedAt = Date()
        session.updateSettings(s)
        dismiss()
    }
}
