import SwiftUI

/// S15: shown right after saving a workout.
struct WorkoutSummaryView: View {
    let workoutId: String
    @Environment(WorkoutSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var summary: WorkoutSummary?

    var body: some View {
        NavigationStack {
            ScrollView {
                if let summary {
                    VStack(alignment: .leading, spacing: Layout.cardGap) {
                        VStack(spacing: Space.xs) {
                            Image(systemName: summary.records.isEmpty ? "checkmark.seal.fill" : "trophy.fill")
                                .font(.system(size: Layout.emptyIcon * 1.4))
                                .foregroundStyle(summary.records.isEmpty ? Palette.accent : Palette.record)
                                .accessibilityHidden(true)
                            Text(summary.ordinal == 1 ? String(localized: "Your first workout is in") : String(localized: "Workout number \(summary.ordinal)"))
                                .font(TypeScale.xl)
                                .foregroundStyle(Palette.text)
                                .multilineTextAlignment(.center)
                            Text(summary.title)
                                .font(TypeScale.base)
                                .foregroundStyle(Palette.textMuted)
                            if summary.streakWeeks > 0 {
                                Label("\(summary.streakWeeks) week\(summary.streakWeeks == 1 ? "" : "s") in a row",
                                      systemImage: "flame.fill")
                                    .font(TypeScale.label)
                                    .foregroundStyle(Palette.warning)
                                    .padding(.top, Space.xxs)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, Space.md)

                        HStack(spacing: Space.sm) {
                            StatTile(value: Format.workoutLength(summary.durationSeconds), label: "Duration", boxed: true)
                            StatTile(value: Format.volume(summary.volumeKg, unit: session.settings.weightUnit), label: "Volume", boxed: true)
                            StatTile(value: "\(summary.setCount)", label: "Sets", boxed: true)
                        }

                        if !summary.records.isEmpty {
                            VStack(alignment: .leading, spacing: Space.sm) {
                                SectionHeader(title: "New records")
                                ForEach(Array(summary.records.enumerated()), id: \.offset) { _, r in
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(r.exercise).font(TypeScale.base).foregroundStyle(Palette.text)
                                            Text(r.kind == .repMax ? String(localized: "Best \(r.reps)-rep weight") : r.kind.title)
                                                .font(TypeScale.xs).foregroundStyle(Palette.textMuted)
                                        }
                                        Spacer()
                                        Text(format(r)).font(TypeScale.numeric).foregroundStyle(Palette.record)
                                    }
                                    .accessibilityElement(children: .combine)
                                }
                            }
                            .card()
                        }

                        if !summary.muscles.isEmpty {
                            VStack(alignment: .leading, spacing: Space.sm) {
                                SectionHeader(title: "Muscles worked")
                                MuscleHeatmap(values: Dictionary(uniqueKeysWithValues: summary.muscles.map { ($0.muscle, $0.sets) }))
                                    .frame(height: 240)
                                let top = summary.muscles.first?.sets ?? 1
                                ForEach(summary.muscles.prefix(6), id: \.muscle) { m in
                                    HStack {
                                        Text(m.muscle.displayName).font(TypeScale.sm).foregroundStyle(Palette.text)
                                            .frame(width: 100, alignment: .leading)
                                        GeometryReader { geo in
                                            RoundedRectangle(cornerRadius: Radius.sm)
                                                .fill(Palette.accent)
                                                .frame(width: max(4, geo.size.width * m.sets / top))
                                        }
                                        .frame(height: 10)
                                        Text(Format.number(m.sets, maxDecimals: 1)).font(TypeScale.xs).foregroundStyle(Palette.textMuted)
                                            .frame(width: 32, alignment: .trailing)
                                    }
                                    .accessibilityElement(children: .combine)
                                    .accessibilityLabel("\(m.muscle.displayName), \(Format.number(m.sets, maxDecimals: 1)) sets")
                                }
                                Text("Sets per muscle; secondary muscles count half.")
                                    .font(TypeScale.xs).foregroundStyle(Palette.textMuted)
                            }
                            .card()
                        }
                    }
                    .padding(Layout.screenMargin)
                }
            }
            .screenBackground()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.bold() }
            }
            .onAppear { summary = try? session.db.workoutSummary(id: workoutId) }
        }
    }

    private func format(_ r: WorkoutSummary.RecordLine) -> String {
        let s = session.settings
        switch r.kind {
        case .best1RM, .heaviestWeight, .repMax: return Format.weight(r.value, unit: s.weightUnit)
        case .bestSetVolume, .bestSessionVolume: return Format.volume(r.value, unit: s.weightUnit)
        case .mostReps, .mostSessionReps: return "\(Int(r.value)) reps"
        case .longestDuration: return Format.duration(Int(r.value))
        case .longestDistance: return "\(Format.number(s.distanceUnit.fromMetres(r.value))) \(s.distanceUnit.label)"
        }
    }
}
