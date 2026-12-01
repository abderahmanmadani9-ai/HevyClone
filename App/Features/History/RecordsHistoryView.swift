import SwiftUI

/// History › Personal records: every weight, 1RM, volume and reps record, newest first.
struct RecordsHistoryView: View {
    @Environment(WorkoutSession.self) private var session
    @State private var lines: [RecordHistoryLine] = []

    var body: some View {
        List {
            if lines.isEmpty {
                EmptyState(symbol: "trophy", title: "No records yet",
                           message: "Records start from your second session of an exercise: the first one is the baseline.")
                    .listRowBackground(Color.clear)
            }
            ForEach(lines) { line in
                NavigationLink {
                    ExerciseDetailView(templateId: line.templateId)
                } label: {
                    HStack(spacing: Space.sm) {
                        Image(systemName: "trophy.fill")
                            .foregroundStyle(Palette.record)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(line.exercise).font(TypeScale.base).foregroundStyle(Palette.text)
                            Text("\(line.kind.title) · \(line.date.formatted(date: .abbreviated, time: .omitted))")
                                .font(TypeScale.xs).foregroundStyle(Palette.textMuted)
                        }
                        Spacer()
                        Text(format(line)).font(TypeScale.numeric).foregroundStyle(Palette.record)
                    }
                    .accessibilityElement(children: .combine)
                }
                .listRowBackground(Palette.surface)
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle("Personal records")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { lines = (try? session.db.recordHistory()) ?? [] }
    }

    private func format(_ line: RecordHistoryLine) -> String {
        let unit = session.settings.weightUnit
        switch line.kind {
        case .bestSetVolume, .bestSessionVolume: return Format.volume(line.value, unit: unit)
        case .mostReps, .mostSessionReps: return "\(Int(line.value)) reps"
        case .longestDuration: return Format.duration(Int(line.value))
        case .longestDistance: return Format.number(line.value, maxDecimals: 0) + " m"
        case .best1RM, .heaviestWeight, .repMax: return Format.weight(line.value, unit: unit)
        }
    }
}
