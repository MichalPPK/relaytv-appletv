import AVFoundation
import SwiftUI

/** The iPhone and iPad app. */
@main
struct RelayMobileApp: App {
    @State private var model = AppModel()
    @State private var jar = TipJar()

    init() {
        // Sound plays even with the silent switch on, like any video app.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
    }

    var body: some Scene {
        WindowGroup {
            TouchRootView().environment(model).environment(jar)
        }
    }
}
