import SwiftUI

/** The Mac app. One window, with the sections and playlist actions also in the menu bar. */
@main
struct RelayMacApp: App {
    @NSApplicationDelegateAdaptor(MacDelegate.self) private var delegate
    @State private var model = AppModel()
    @State private var jar = TipJar()

    var body: some Scene {
        Window("PRX RelayTV", id: "main") {
            TouchRootView().environment(model).environment(jar)
                .frame(minWidth: 960, minHeight: 600)
        }
        .defaultSize(width: 1280, height: 800)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandGroup(after: .sidebar) {
                Divider()
                ForEach(AppSection.allCases) { s in
                    Button(s.title) { model.settings.lastTab = s.rawValue }
                        .keyboardShortcut(s.key, modifiers: .command)
                        .disabled(model.nowPlaying != nil)
                }
                Divider()
                Button("Reload Playlists") { Task { await model.reloadChannels() } }.keyboardShortcut("r", modifiers: .command)
            }
            CommandGroup(replacing: .help) {
                Link("PRX RelayTV Help", destination: URL(string: AppInfo.supportAddress)!)
            }
        }
    }
}

final class MacDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
