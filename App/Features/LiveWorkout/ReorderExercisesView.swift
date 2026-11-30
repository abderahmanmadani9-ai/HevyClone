import SwiftUI

/// S09: drag exercises into a new order. Nothing moves until Done.
struct ReorderExercisesView: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var items: [WorkoutExerciseBundle] = []

    var body: some View {
        NavigationStack {
            List {
                ForEach(items) { e in
                    HStack {
                        if let g = e.item.supersetGroup {
                            RoundedRectangle(cornerRadius: 2)
                                .fill(Palette.superset[g % Palette.superset.count])
                                .frame(width: Layout.stripeWidth, height: 24)
                        }
                        Text(e.template.title).font(TypeScale.base)
                        Spacer()
                        Text("\(e.sets.count) sets").font(TypeScale.sm).foregroundStyle(Palette.textMuted)
                    }
                }
                .onMove { from, to in items.move(fromOffsets: from, toOffset: to) }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Reorder exercises")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        session.reorderExercises(items.map(\.id))
                        dismiss()
                    }
                    .bold()
                }
            }
            .onAppear { items = session.bundle?.exercises ?? [] }
        }
    }
}
