import AVFoundation
import Observation
import Speech

/// Listens to the camera's mic and moves the prompter to the words you've said.
/// Recognition runs on-device when the phone supports it, so it has no time limit and needs no network.
@MainActor
@Observable
final class VoiceFollower {
    enum State: Equatable { case off, listening, denied, unavailable }

    private(set) var state: State = .off
    /// Mic buffers from the camera's audio queue go here.
    nonisolated let audio = AudioSink()

    @ObservationIgnored private weak var engine: PrompterEngine?
    @ObservationIgnored private var matcher = ScriptMatcher(script: "")
    @ObservationIgnored private let recognizer = SFSpeechRecognizer()
    @ObservationIgnored private var request: SFSpeechAudioBufferRecognitionRequest?
    @ObservationIgnored private var task: SFSpeechRecognitionTask?
    @ObservationIgnored private var processed = 0

    func start(script: String, engine: PrompterEngine) async {
        self.engine = engine
        matcher = ScriptMatcher(script: script)
        let auth = await withCheckedContinuation { c in SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0) } }
        guard auth == .authorized else { state = .denied; return }
        guard let recognizer, recognizer.isAvailable else { state = .unavailable; return }
        state = .listening
        beginRequest()
    }

    func stop() {
        state = .off
        task?.cancel()
        task = nil
        request = nil
        audio.use(nil)
        engine?.offScript = false
    }

    private func beginRequest() {
        guard state == .listening, let recognizer else { return }
        let req = SFSpeechAudioBufferRecognitionRequest()
        req.shouldReportPartialResults = true
        req.taskHint = .dictation
        if recognizer.supportsOnDeviceRecognition { req.requiresOnDeviceRecognition = true }
        processed = 0
        request = req
        audio.use(req)
        // recognizer.queue defaults to the main queue.
        task = recognizer.recognitionTask(with: req) { [weak self] result, error in
            MainActor.assumeIsolated { self?.handle(result, error, from: req) }
        }
    }

    private func handle(_ result: SFSpeechRecognitionResult?, _ error: Error?, from req: SFSpeechAudioBufferRecognitionRequest) {
        guard state == .listening, req === request else { return }
        if let result {
            // Partial results repeat the whole transcript so far; only the words past `processed` are new.
            let words = result.bestTranscription.segments.map(\.substring)
            if words.count > processed {
                words[processed...].forEach(hear)
                processed = words.count
            }
        }
        // A request ends after a long silence or an error; start a new one so listening never stops.
        if error != nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.beginRequest() }
        } else if result?.isFinal == true {
            beginRequest()
        }
    }

    private func hear(_ word: String) {
        // Paused (volume button or tap): ignore talk to the crew, keep your place.
        guard let engine, engine.isRunning, let cursor = engine.spokenWord else { return }
        if let next = matcher.hear(word, cursor: cursor) { engine.spokenWord = next }
        engine.offScript = matcher.isOffScript
    }
}

/// Hands mic buffers from the camera's audio queue to whichever recognition request is current.
final class AudioSink: @unchecked Sendable {
    private let lock = NSLock()
    private var request: SFSpeechAudioBufferRecognitionRequest?

    func use(_ new: SFSpeechAudioBufferRecognitionRequest?) {
        lock.withLock {
            request?.endAudio()
            request = new
        }
    }

    func append(_ buffer: CMSampleBuffer) {
        lock.withLock { request?.appendAudioSampleBuffer(buffer) }
    }
}
