import AVFoundation
import Speech

/// Listens to the microphone and turns speech into live text, on the device when the
/// phone supports it. Stops by itself after a short pause once something has been said.
@MainActor
@Observable
final class SpeechListener {
    enum Status: Equatable {
        case idle
        case listening
        case blocked(String)      // permission off or recogniser unavailable
    }

    private(set) var status: Status = .idle
    private(set) var transcript = ""
    /// Microphone loudness, 0…1, for the bars.
    private(set) var level: Float = 0

    var isListening: Bool { status == .listening }

    private let engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var pauseTimer: Task<Void, Never>?
    private let recognizer = SFSpeechRecognizer(locale: .current) ?? SFSpeechRecognizer(locale: Locale(identifier: "en-US"))

    /// Seconds of quiet after speech before it stops, and before giving up if nothing is said.
    private let pauseAfterSpeech: Double = 1.8
    private let waitForSpeech: Double = 8

    func start() async {
        guard status != .listening else { return }
        transcript = ""

        guard await Self.askForSpeech() else {
            status = .blocked("Speech recognition is off for Magna. Turn it on in Settings → Privacy & Security → Speech Recognition.")
            return
        }
        guard await AVAudioApplication.requestRecordPermission() else {
            status = .blocked("The microphone is off for Magna. Turn it on in Settings → Privacy & Security → Microphone.")
            return
        }
        guard let recognizer, recognizer.isAvailable else {
            status = .blocked("Speech recognition isn't available right now. Check your connection and try again.")
            return
        }

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)

            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            request.addsPunctuation = true
            if recognizer.supportsOnDeviceRecognition { request.requiresOnDeviceRecognition = true }
            self.request = request

            let input = engine.inputNode
            input.removeTap(onBus: 0)
            input.installTap(onBus: 0, bufferSize: 1024, format: input.outputFormat(forBus: 0),
                             block: Self.tap(feeding: request) { [weak self] level in
                                 Task { @MainActor in self?.level = level }
                             })
            engine.prepare()
            try engine.start()
            status = .listening
            Haptics.tap()

            task = recognizer.recognitionTask(with: request, resultHandler: Self.handler { [weak self] text, isFinal, failed in
                Task { @MainActor in self?.heard(text, isFinal: isFinal, failed: failed) }
            })
            armPause(after: waitForSpeech)
        } catch {
            stop()
            status = .blocked("Couldn't start the microphone. Try again in a moment.")
        }
    }

    /// Stops listening; a last, final result may still arrive and update the transcript.
    func stop() {
        pauseTimer?.cancel()
        pauseTimer = nil
        if engine.isRunning { engine.stop() }
        engine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        task?.finish()
        request = nil
        task = nil
        level = 0
        if status == .listening {
            status = .idle
            Haptics.tap()
        }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }


    func clearBlock() {
        if case .blocked = status { status = .idle }
    }

    private func heard(_ text: String?, isFinal: Bool, failed: Bool) {
        if let text, !text.isEmpty {
            transcript = text
            if status == .listening { armPause(after: pauseAfterSpeech) }
        }
        if isFinal || failed { stop() }
    }

    private func armPause(after seconds: Double) {
        pauseTimer?.cancel()
        pauseTimer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            self?.stop()
        }
    }

    // These run on the audio and speech threads, so they're built outside the main actor.

    private nonisolated static func askForSpeech() async -> Bool {
        await withCheckedContinuation { done in
            SFSpeechRecognizer.requestAuthorization { done.resume(returning: $0 == .authorized) }
        }
    }

    private nonisolated static func tap(feeding request: SFSpeechAudioBufferRecognitionRequest,
                                        level: @escaping @Sendable (Float) -> Void) -> AVAudioNodeTapBlock {
        { buffer, _ in
            request.append(buffer)
            guard let samples = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return }
            var sum: Float = 0
            for i in 0..<Int(buffer.frameLength) { sum += samples[i] * samples[i] }
            let rms = (sum / Float(buffer.frameLength)).squareRoot()
            // Roughly -50 dB … -10 dB mapped to 0 … 1.
            let db = 20 * log10(max(rms, 0.000_01))
            level(min(1, max(0, (db + 50) / 40)))
        }
    }

    private nonisolated static func handler(_ report: @escaping @Sendable (String?, Bool, Bool) -> Void)
        -> (SFSpeechRecognitionResult?, Error?) -> Void {
        { result, error in
            report(result?.bestTranscription.formattedString, result?.isFinal ?? false, error != nil)
        }
    }
}
