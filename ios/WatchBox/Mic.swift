import AVFoundation
import WebKit

/// The microphone as Apple means it for measuring: no noise removal, no automatic volume, every sample numbered.
/// The page gets the raw sound in small pieces and does the sums. Nothing is stored.
final class Mic {
    weak var web: WKWebView?
    private let engine = AVAudioEngine()
    private var open = false
    private var watching: [any NSObjectProtocol] = []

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
        if session.isInputGainSettable { try? session.setInputGain(1) }
        let format = engine.inputNode.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw Bridge.Failure("The microphone is busy") }
        engine.inputNode.installTap(onBus: 0, bufferSize: 2048, format: format, block: Self.tap { [weak self] at, sound in self?.send(at, sound) })
        engine.prepare()
        do { try engine.start() } catch { quieten(); throw error }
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
