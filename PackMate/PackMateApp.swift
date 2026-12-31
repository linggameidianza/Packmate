import SwiftUI

@main struct PackMateApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .defaultSize(width: 1120, height: 780)
        .commands {
            HelpCommands()
        }

        Window("Disk Image Formats", id: FormatGuideView.windowID) {
            FormatGuideView()
        }
        .defaultSize(width: 600, height: 720)
        .windowResizability(.contentMinSize)
    }
}
