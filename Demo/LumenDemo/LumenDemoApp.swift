import SwiftUI

@main
struct LumenDemoApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        #if os(macOS)
        // Opens at a size that fits a laptop screen; the pages scroll, so the
        // window can be resized freely.
        .defaultSize(width: 1100, height: 720)
        .windowResizability(.contentMinSize)
        #endif
    }
}
