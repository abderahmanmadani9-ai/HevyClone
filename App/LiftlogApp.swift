import SwiftUI

@main
struct LiftlogApp: App {
    @State private var session = WorkoutSession(db: .shared)

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(session)
        }
    }
}
