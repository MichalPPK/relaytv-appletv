import SwiftUI

/** The Apple TV app. */
@main
struct RelayTVApp: App {
    @State private var model = AppModel()
    @State private var jar = TipJar()

    var body: some Scene {
        WindowGroup {
            RootView().environment(model).environment(jar)
        }
    }
}
