import SwiftUI

@main
struct ForgeApp: App {
    @State private var session = WorkoutSession(db: .shared)

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(session)
        }
    }
}
