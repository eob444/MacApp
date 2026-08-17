import SwiftUI

@main
struct MacTimerAppApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                .frame(minWidth: 420, minHeight: 620)
                .frame(idealWidth: 480, idealHeight: 680)
        }
        .windowStyle(.titleBar)
        // Note: .windowResizability and .defaultSize require macOS 13+
        // We avoid them so the app runs on Monterey 12
    }
}
