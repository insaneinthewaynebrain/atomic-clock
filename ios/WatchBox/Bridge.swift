import CoreLocation
import LocalAuthentication
import UIKit
import WebKit

/// Answers the page's requests for things only the iPhone can do. The page's half is `bridge.js`.
final class Bridge: NSObject {
    weak var web: WKWebView? { didSet { mic.web = web } }
    private let mic = Mic()
    private let clock = TrueTime()
    private let location = Location()
    private var sharing: [String: [URL]] = [:]
    private var printing: WKWebView?
    private var printReady: CheckedContinuation<Void, Never>?

    struct Failure: LocalizedError { var errorDescription: String?; init(_ s: String) { errorDescription = s } }

    static func quoted(_ s: String) -> String { String(data: try! JSONEncoder().encode(s), encoding: .utf8)! }

    // MARK: The spare copy of the collection

    private static let copyFile = URL.applicationSupportDirectory.appending(path: "collection-copy.json")
    private struct Copy: Codable { var key: String, data: String }

    private func saveCopy(key: String, data: String) throws {
        #if DEBUG
        if TestRun.current != nil { return }
        #endif
        guard !data.isEmpty else { return }
        try FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
        try JSONEncoder().encode(Copy(key: key, data: data)).write(to: Self.copyFile, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    /// Facts the page needs before its first line runs.
    func startScript() -> String {
        var copy = "null"
        var useCopy = true
        #if DEBUG
        useCopy = TestRun.current == nil
        #endif
        if useCopy, let d = try? Data(contentsOf: Self.copyFile), let c = try? JSONDecoder().decode(Copy.self, from: d) {
            copy = "{key: \(Self.quoted(c.key)), data: \(Self.quoted(c.data))}"
        }
        let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "this app"
        return "window.__native = {appName: \(Self.quoted(name)), alarmsOn: \(PhoneAlarms.shared.isOn), alarmsDenied: \(PhoneAlarms.shared.isDenied), copy: \(copy)};"
    }

    // MARK: Requests

    private func answer(_ name: String, _ a: [String: Any]) async throws -> Any? {
        func text(_ k: String) throws -> String { if let s = a[k] as? String { s } else { throw Failure("Missing \(k)") } }
        switch name {
        case "time":
            await clock.sync()
            guard case .exact(let within) = clock.state else { throw Failure("Apple’s time servers didn’t answer") }
            return ["ahead": clock.now.timeIntervalSince(.now) * 1000, "within": within * 1000]
        case "copy": try saveCopy(key: text("key"), data: text("data"))
        case "awake": UIApplication.shared.isIdleTimerDisabled = a["on"] as? Bool ?? false
        case "tap":
            if a["strong"] as? Bool == true { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
            else { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
        case "settings": if let u = URL(string: UIApplication.openSettingsURLString) { await UIApplication.shared.open(u) }
        case "faceid.available": return LAContext().canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        case "faceid.check": return try await LAContext().evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: "Unlock your Watch Box")
        case "location":
            let l = try await location.find()
            return ["lat": l.coordinate.latitude, "lon": l.coordinate.longitude, "accuracy": l.horizontalAccuracy]
        case "location.state": return location.state
        case "mic.start": return try await mic.start()
        case "mic.stop": mic.stop()
        case "mic.busy": return mic.onCall
        #if DEBUG
        case "mic.examine": return await mic.examine()
        #endif
        case "alarm.sync":
            let items = try JSONDecoder().decode([AlarmItem].self, from: JSONSerialization.data(withJSONObject: a["items"] ?? []))
            // Locking the phone straight after setting an alarm mustn't cut this short.
            let task = UIApplication.shared.beginBackgroundTask()
            defer { UIApplication.shared.endBackgroundTask(task) }
            return await PhoneAlarms.shared.sync(items).forPage
        case "alarm.quiet": PhoneAlarms.shared.quiet()
        case "alarm.test": return await PhoneAlarms.shared.test(tone: try text("tone"))
        case "share.start":
            let id = UUID().uuidString
            try FileManager.default.createDirectory(at: folder(id), withIntermediateDirectories: true)
            sharing[id] = []
            return id
        case "share.add":
            let id = try text("id")
            guard var files = sharing[id], let data = Data(base64Encoded: try text("data")) else { throw Failure("That file couldn’t be prepared") }
            let file = folder(id).appending(path: try text("file").replacing("/", with: "-"))
            if files.contains(file) {
                let h = try FileHandle(forWritingTo: file)
                defer { try? h.close() }
                try h.seekToEnd()
                try h.write(contentsOf: data)
            } else { try data.write(to: file); files.append(file); sharing[id] = files }
        case "share.show":
            let id = try text("id")
            guard let files = sharing.removeValue(forKey: id), !files.isEmpty else { throw Failure("Nothing to share") }
            defer { try? FileManager.default.removeItem(at: folder(id)) }
            return await share(files)
        case "print": try await printPage(text("html"), title: a["title"] as? String ?? "")
        default: throw Failure("Unknown request \(name)")
        }
        return nil
    }

    private func folder(_ id: String) -> URL { .temporaryDirectory.appending(path: "share-\(id)") }

    private var top: UIViewController? {
        var c = web?.window?.rootViewController
        while let next = c?.presentedViewController { c = next }
        return c
    }

    private func share(_ files: [URL]) async -> Bool {
        guard let top else { return false }
        return await withCheckedContinuation { done in
            let sheet = UIActivityViewController(activityItems: files, applicationActivities: nil)
            sheet.completionWithItemsHandler = { _, finished, _, _ in done.resume(returning: finished) }
            sheet.popoverPresentationController?.sourceView = web
            top.present(sheet, animated: true)
        }
    }

    private func printPage(_ html: String, title: String) async throws {
        let page = WKWebView(frame: CGRect(x: 0, y: 0, width: 595, height: 842))
        page.navigationDelegate = self
        printing = page
        defer { printing = nil }
        await withCheckedContinuation { printReady = $0; page.loadHTMLString(html, baseURL: nil) }
        let job = UIPrintInteractionController.shared
        let info = UIPrintInfo(dictionary: nil)
        info.jobName = title
        job.printInfo = info
        job.printFormatter = page.viewPrintFormatter()
        await withCheckedContinuation { done in
            if !job.present(animated: true, completionHandler: { _, _, _ in done.resume() }) { done.resume() }
        }
    }
}

extension Bridge: WKScriptMessageHandlerWithReply {
    func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage, replyHandler: @escaping @MainActor @Sendable (Any?, String?) -> Void) {
        guard message.frameInfo.securityOrigin.protocol == WebApp.scheme || !message.frameInfo.isMainFrame,
              let body = message.body as? [String: Any], let name = body["name"] as? String else { replyHandler(nil, "Bad request"); return }
        // A page inside the page (the insurance preview) may print, and nothing else.
        guard message.frameInfo.isMainFrame || name == "print" else { replyHandler(nil, "Not allowed"); return }
        let args = body["args"] as? [String: Any] ?? [:]
        Task {
            do { replyHandler(try await answer(name, args), nil) }
            catch { replyHandler(nil, error.localizedDescription) }
        }
    }
}

extension Bridge: WKUIDelegate, WKNavigationDelegate {
    func webView(_ webView: WKWebView, decideMediaCapturePermissionsFor origin: WKSecurityOrigin, initiatedBy frame: WKFrameInfo, type: WKMediaCaptureType) async -> WKPermissionDecision {
        origin.protocol == WebApp.scheme ? .grant : .deny // the iPhone still asks the person itself, once
    }
    /// Tilting the phone moves the light in the 3D box.
    func webView(_ webView: WKWebView, requestDeviceOrientationAndMotionPermissionFor origin: WKSecurityOrigin, initiatedByFrame frame: WKFrameInfo, decisionHandler: @escaping @MainActor @Sendable (WKPermissionDecision) -> Void) {
        decisionHandler(origin.protocol == WebApp.scheme ? .grant : .deny)
    }
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let u = action.request.url, ["https", "http"].contains(u.scheme) { UIApplication.shared.open(u) }
        return nil
    }
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard webView === web, action.targetFrame?.isMainFrame == true, let u = action.request.url, u.scheme != WebApp.scheme else { return .allow }
        await UIApplication.shared.open(u)
        return .cancel
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if webView === printing { printReady?.resume(); printReady = nil }
        #if DEBUG
        // Answers a question about the running page on the console: TEST_PROBE holds the JavaScript.
        if webView === web, let js = ProcessInfo.processInfo.environment["TEST_PROBE"] {
            Task {
                do { print("PROBE", try await webView.callAsyncJavaScript(js, contentWorld: .page) ?? "nothing") } catch { print("PROBE failed", error) }
            }
        }
        #endif
    }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { if webView === web { mic.stop(); webView.reload() } }

    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?, initiatedByFrame frame: WKFrameInfo) async -> String? {
        guard let top else { return nil }
        return await withCheckedContinuation { done in
            let a = UIAlertController(title: prompt, message: nil, preferredStyle: .alert)
            a.addTextField { $0.text = defaultText; $0.autocapitalizationType = .sentences }
            a.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in done.resume(returning: nil) })
            a.addAction(UIAlertAction(title: "OK", style: .default) { _ in done.resume(returning: a.textFields?.first?.text) })
            top.present(a, animated: true)
        }
    }
}

/// Where the phone is, asked for once when it's needed.
final class Location: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var waiting: [CheckedContinuation<CLLocation, any Error>] = []

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }
    var state: String {
        switch manager.authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse: "granted"
        case .notDetermined: "prompt"
        default: "denied"
        }
    }
    func find() async throws -> CLLocation {
        if state == "denied" { throw Bridge.Failure("Location permission was declined") }
        return try await withCheckedThrowingContinuation {
            waiting.append($0)
            if state == "prompt" { manager.requestWhenInUseAuthorization() } else { manager.requestLocation() }
        }
    }
    private func finish(_ r: Result<CLLocation, any Error>) {
        let all = waiting
        waiting = []
        for w in all { w.resume(with: r) }
    }
    nonisolated func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        MainActor.assumeIsolated {
            guard !waiting.isEmpty else { return }
            if state == "granted" { manager.requestLocation() }
            else if state == "denied" { finish(.failure(Bridge.Failure("Location permission was declined"))) }
        }
    }
    nonisolated func locationManager(_ m: CLLocationManager, didUpdateLocations found: [CLLocation]) {
        MainActor.assumeIsolated { if let l = found.last { finish(.success(l)) } }
    }
    nonisolated func locationManager(_ m: CLLocationManager, didFailWithError error: any Error) {
        MainActor.assumeIsolated { finish(.failure(Bridge.Failure("Could not get your location"))) }
    }
}
