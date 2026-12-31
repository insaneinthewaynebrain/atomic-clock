import AVFoundation
import CallKit
import WebKit

/// The microphone as Apple means it for measuring: no noise removal, no automatic volume, every sample numbered.
/// The page gets the raw sound in small pieces and does the sums. Nothing is stored.
final class Mic {
    weak var web: WKWebView?
    private let engine = AVAudioEngine()
    private var open = false
    private var watching: [any NSObjectProtocol] = []
    private let calls = CXCallObserver()

    /// A call (FaceTime and most calling apps included) keeps the microphone: other apps are given silence.
    var onCall: Bool { calls.calls.contains { !$0.hasEnded } }

    /// Starts listening and returns how many samples there are in a second, and which microphone is in use.
    func start() async throws -> [String: Any] {
        guard await AVAudioApplication.requestRecordPermission() else { throw Bridge.Failure("denied") }
        stop()
        try listen()
        open = true
        watch()
        let input = AVAudioSession.sharedInstance().currentRoute.inputs.first?.portName ?? "Microphone"
        return ["rate": engine.inputNode.outputFormat(forBus: 0).sampleRate, "name": input]
    }

    func stop() {
        guard open else { return }
        open = false
        watching.forEach(NotificationCenter.default.removeObserver)
        watching = []
        quieten()
        // Hands the speaker back, at its normal volume, to the clock's beeps.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: .mixWithOthers)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func quieten() {
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
    }

    private func listen() throws {
        let session = AVAudioSession.sharedInstance()
        // Mixing means a sound elsewhere in the app can't silence the microphone.
        try session.setCategory(.playAndRecord, mode: .measurement, options: [.mixWithOthers, .defaultToSpeaker])
        try? session.setPreferredSampleRate(48000)
        try session.setActive(true)
        try? Self.use("Bottom", in: session)     // the edge the watch is held against
        if session.isInputGainSettable { try? session.setInputGain(1) }
        let format = engine.inputNode.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw Bridge.Failure("The microphone is busy") }
        engine.inputNode.installTap(onBus: 0, bufferSize: 2048, format: format, block: Self.tap { [weak self] at, sound in self?.send(at, sound) })
        engine.prepare()
        do { try engine.start() } catch { quieten(); throw error }
    }

    /// Chooses one of the phone's own microphones by name. Does nothing when earphones are plugged in.
    private static func use(_ name: String, in session: AVAudioSession) throws {
        guard let phone = session.currentRoute.inputs.first(where: { $0.portType == .builtInMic }),
              let one = phone.dataSources?.first(where: { $0.dataSourceName == name }) else { return }
        if one.supportedPolarPatterns?.contains(.omnidirectional) == true { try one.setPreferredPolarPattern(.omnidirectional) }
        try phone.setPreferredDataSource(one)
    }

    /// The tap runs on the sound system's own thread, so it only copies, then hands over.
    private nonisolated static func tap(_ heard: @escaping @MainActor @Sendable (Int64, String) -> Void) -> AVAudioNodeTapBlock {
        { buffer, time in
            guard let sound = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return }
            let text = Data(bytes: sound, count: Int(buffer.frameLength) * MemoryLayout<Float>.size).base64EncodedString()
            let at = time.sampleTime
            DispatchQueue.main.async { heard(at, text) }
        }
    }

    private func send(_ at: Int64, _ sound: String) {
        guard open else { return }
        web?.evaluateJavaScript("window.NativeApp?.heard?.(\(at), '\(sound)')")
    }

    /// Plugging in earphones, or a call ending, stops the engine: start it again.
    private func watch() {
        let restart: @MainActor () -> Void = { [weak self] in
            guard let self, open else { return }
            quieten()
            do { try listen() } catch { web?.evaluateJavaScript("window.NativeApp?.heard?.(-1, '')") }
        }
        let center = NotificationCenter.default
        watching = [
            center.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { _ in MainActor.assumeIsolated { restart() } },
            center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { note in
                let ended = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.ended.rawValue
                if ended { MainActor.assumeIsolated { restart() } }
            },
        ]
    }
}

#if DEBUG
/// Tries the microphone each way iPhone offers and reports how loud it was. For finding faults on a real phone.
extension Mic {
    private nonisolated final class Loudness: @unchecked Sendable {
        private let lock = NSLock()
        private var peak: Float = 0, count = 0
        func add(_ p: Float) { lock.withLock { peak = max(peak, p); count += 1 } }
        var text: String { lock.withLock { "\(count) pieces, loudest \(peak > 0 ? "\(Int(20 * log10(peak))) dB" : "nothing")" } }
    }
    private nonisolated static func meter(_ l: Loudness) -> AVAudioNodeTapBlock {
        { buffer, _ in
            guard let d = buffer.floatChannelData?[0] else { return }
            var p: Float = 0
            for i in 0..<Int(buffer.frameLength) { p = max(p, abs(d[i])) }
            l.add(p)
        }
    }
    func examine() async -> [String: Any] {
        stop()
        let s = AVAudioSession.sharedInstance()
        var out: [String: Any] = [
            "allowed": AVAudioApplication.shared.recordPermission == .granted, "muted": AVAudioApplication.shared.isInputMuted,
            "calls": calls.calls.count, "onCall": onCall, "otherAudio": s.isOtherAudioPlaying, "silenceHint": s.secondaryAudioShouldBeSilencedHint,
            "inputs": (s.availableInputs ?? []).map { "\($0.portName): \(($0.dataSources ?? []).map(\.dataSourceName).joined(separator: ","))" },
        ]
        let ways: [(String, AVAudioSession.Category, AVAudioSession.Mode, AVAudioSession.CategoryOptions)] = [
            ("both+measurement+mix", .playAndRecord, .measurement, [.mixWithOthers, .defaultToSpeaker]),
            ("both+measurement", .playAndRecord, .measurement, [.defaultToSpeaker]),
            ("record+measurement", .record, .measurement, []),
            ("record+default", .record, .default, []),
            ("both+default", .playAndRecord, .default, [.defaultToSpeaker]),
        ]
        for (name, category, mode, options) in ways {
            do {
                try? s.setActive(false)
                try s.setCategory(category, mode: mode, options: options)
                try s.setActive(true)
                let e = AVAudioEngine(), l = Loudness()
                e.inputNode.installTap(onBus: 0, bufferSize: 2048, format: e.inputNode.outputFormat(forBus: 0), block: Self.meter(l))
                e.prepare()
                try e.start()
                try? await Task.sleep(for: .seconds(1.3))
                e.stop()
                e.inputNode.removeTap(onBus: 0)
                out[name] = l.text + ", from \(s.currentRoute.inputs.first.map { "\($0.portName)/\($0.selectedDataSource?.dataSourceName ?? "-")" } ?? "no input")"
            } catch { out[name] = "failed: \(error.localizedDescription)" }
        }
        for name in ["Bottom", "Front", "Back"] {
            do {
                try? s.setActive(false)
                try s.setCategory(.playAndRecord, mode: .measurement, options: [.mixWithOthers, .defaultToSpeaker])
                try s.setActive(true)
                try Self.use(name, in: s)
                let file = URL.temporaryDirectory.appending(path: "check.caf")
                defer { try? FileManager.default.removeItem(at: file) }
                // Apple's plain recorder, the simplest route there is. The sound is deleted straight away.
                let r = try AVAudioRecorder(url: file, settings: [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 48000, AVNumberOfChannelsKey: 1])
                r.isMeteringEnabled = true
                let began = r.record()
                try? await Task.sleep(for: .seconds(1.5))
                r.updateMeters()
                out["recorder " + name] = "started \(began), loudest \(Int(r.peakPower(forChannel: 0))) dB, using \(s.currentRoute.inputs.first?.selectedDataSource?.dataSourceName ?? "-")"
                r.stop()
            } catch { out["recorder " + name] = "failed: \(error.localizedDescription)" }
        }
        try? s.setCategory(.playback, options: .mixWithOthers)
        return out
    }
}
#endif
