import SwiftUI
import WebKit

/// The whole of the original app, running from files inside the iPhone app, joined to the iPhone by `Bridge`.
struct WebApp: UIViewRepresentable {
    static let scheme = "watchbox"
    func makeCoordinator() -> Bridge { Bridge() }

    func makeUIView(context: Context) -> WKWebView {
        let bridge = context.coordinator
        let config = WKWebViewConfiguration()
        config.setURLSchemeHandler(AppFiles(), forURLScheme: Self.scheme)
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        let page = config.userContentController
        page.addScriptMessageHandler(bridge, contentWorld: .page, name: "native")
        page.addUserScript(WKUserScript(source: bridge.startScript(), injectionTime: .atDocumentStart, forMainFrameOnly: true))
        if let file = Bundle.main.url(forResource: "bridge", withExtension: "js"), let js = try? String(contentsOf: file, encoding: .utf8) {
            page.addUserScript(WKUserScript(source: js, injectionTime: .atDocumentStart, forMainFrameOnly: false))
        }
        var start = "\(Self.scheme)://localhost/index.html"
        #if DEBUG
        if let test = TestRun.current {
            config.websiteDataStore = .nonPersistent()
            page.addUserScript(WKUserScript(source: test.script, injectionTime: .atDocumentStart, forMainFrameOnly: true))
            start += "#" + test.screen
        }
        #endif
        let web = WKWebView(frame: .zero, configuration: config)
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.allowsBackForwardNavigationGestures = true
        web.isOpaque = false
        web.backgroundColor = UIColor(named: "LaunchBackground")
        web.uiDelegate = bridge
        web.navigationDelegate = bridge
        #if DEBUG
        web.isInspectable = true
        #endif
        bridge.web = web
        web.load(URLRequest(url: URL(string: start)!))
        return web
    }
    func updateUIView(_ web: WKWebView, context: Context) {}
}

/// Serves the app's own files, and nothing else, to the page.
final class AppFiles: NSObject, WKURLSchemeHandler {
    private static let types = ["html": "text/html; charset=utf-8", "js": "text/javascript; charset=utf-8", "css": "text/css; charset=utf-8", "png": "image/png", "svg": "image/svg+xml"]

    func webView(_ webView: WKWebView, start task: any WKURLSchemeTask) {
        guard let url = task.request.url, let root = Bundle.main.resourceURL?.standardizedFileURL else { return }
        let file = root.appending(path: url.path()).standardizedFileURL
        guard file.path().hasPrefix(root.path()), let type = Self.types[file.pathExtension], let data = try? Data(contentsOf: file) else {
            task.didFailWithError(URLError(.fileDoesNotExist))
            return
        }
        let head = ["Content-Type": type, "Content-Length": "\(data.count)", "Cache-Control": "no-store"]
        task.didReceive(HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: head)!)
        task.didReceive(data)
        task.didFinish()
    }
    func webView(_ webView: WKWebView, stop task: any WKURLSchemeTask) {}
}

#if DEBUG
/// Throwaway data for a test run: nothing it does is kept, and the person's own collection isn't touched.
struct TestRun {
    var data: String, screen: String
    static var current: TestRun? {
        let e = ProcessInfo.processInfo.environment
        return e["TEST_DATA"].map { TestRun(data: $0, screen: e["TEST_SCREEN"] ?? "home") }
    }
    var script: String {
        "if (!localStorage.getItem('atomic-clock-data-v1')) localStorage.setItem('atomic-clock-data-v1', \(Bridge.quoted(data)));"
    }
}
#endif
