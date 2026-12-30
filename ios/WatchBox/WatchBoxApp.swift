import SwiftUI

@main struct WatchBoxApp: App {
    var body: some Scene {
        WindowGroup {
            WebApp().ignoresSafeArea().background(Color("LaunchBackground").ignoresSafeArea()).preferredColorScheme(.dark)
        }
    }
}
