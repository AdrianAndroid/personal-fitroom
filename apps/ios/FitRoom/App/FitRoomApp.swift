import SwiftUI

@main
struct FitRoomApp: App {
    @State private var model = StudioViewModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView(model: model)
                .onChange(of: scenePhase) { _, phase in
                    if phase != .active {
                        model.flush()
                    }
                }
        }
    }
}
