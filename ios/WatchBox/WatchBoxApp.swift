import SwiftUI

@main struct WatchBoxApp: App {
    var body: some Scene {
        WindowGroup {
            #if DEBUG
            if ProcessInfo.processInfo.environment["TEST_MIC"] != nil { MicCheck() } else { app }
            #else
            app
            #endif
        }
    }
    private var app: some View {
        WebApp().ignoresSafeArea().background(Color("LaunchBackground").ignoresSafeArea()).preferredColorScheme(.dark)
    }
}

#if DEBUG
/// The microphone on its own, without the web page, to tell whose fault a silent microphone is.
private struct MicCheck: View {
    @State private var mic = Mic()
    @State private var text = "Checking the microphone…"
    var body: some View {
        Text(text).padding().task {
            let r = await mic.examine()
            text = r.map { "\($0.key): \($0.value)" }.sorted().joined(separator: "\n")
            print("PROBE alone\n" + text)
        }
    }
}
#endif
