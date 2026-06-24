import Foundation
import AVFoundation
import Speech

@MainActor
final class SpeechTaskInputController: ObservableObject {
    @Published private(set) var transcript = ""
    @Published private(set) var finalizedTranscript = ""
    @Published private(set) var isRecording = false
    @Published var errorMessage: String?

    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "zh_CN"))
    private let audioEngine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var tapInstalled = false
    private var silenceTask: Task<Void, Never>?
    private var lastTranscriptForSilence = ""
    private var recordingStartedAt: Date?

    func requestAuthorization() async -> Bool {
        await Self.requestSpeechAuthorization()
    }

    nonisolated private static func requestSpeechAuthorization() async -> Bool {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                DispatchQueue.main.async {
                    continuation.resume(returning: status == .authorized)
                }
            }
        }
    }

    nonisolated private static func requestMicrophoneAuthorization() async -> Bool {
        await withCheckedContinuation { continuation in
            AVCaptureDevice.requestAccess(for: .audio) { granted in
                DispatchQueue.main.async {
                    continuation.resume(returning: granted)
                }
            }
        }
    }

    func start() async {
        guard !isRecording else { return }
        guard await requestAuthorization() else {
            errorMessage = "需要开启语音识别权限"
            return
        }
        guard await Self.requestMicrophoneAuthorization() else {
            errorMessage = "需要开启麦克风权限"
            return
        }
        guard let recognizer, recognizer.isAvailable else {
            errorMessage = "当前语音识别服务不可用"
            return
        }

        transcript = ""
        finalizedTranscript = ""
        lastTranscriptForSilence = ""
        recordingStartedAt = nil
        errorMessage = nil

        do {
            try configureAudio(recognizer: recognizer)
            isRecording = true
            recordingStartedAt = Date()
        } catch {
            errorMessage = error.localizedDescription
            stop()
        }
    }

    func stop(finalize: Bool = false) {
        silenceTask?.cancel()
        silenceTask = nil

        let finalText = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        if audioEngine.isRunning {
            audioEngine.stop()
        }
        if tapInstalled {
            audioEngine.inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
        request?.endAudio()
        recognitionTask?.cancel()
        recognitionTask = nil
        request = nil
        isRecording = false
        recordingStartedAt = nil

        if finalize, !finalText.isEmpty {
            finalizedTranscript = finalText
        }
    }

    private func configureAudio(recognizer: SFSpeechRecognizer) throws {
        recognitionTask?.cancel()
        recognitionTask = nil
        if tapInstalled {
            audioEngine.inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }

        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.record, mode: .measurement, options: .duckOthers)
        try session.setActive(true, options: .notifyOthersOnDeactivation)
        #endif

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        self.request = request

        let inputNode = audioEngine.inputNode
        let format = inputNode.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            throw SpeechInputError.microphoneUnavailable
        }

        inputNode.installTap(
            onBus: 0,
            bufferSize: 1024,
            format: format,
            block: Self.makeAudioTap(request: request)
        )
        tapInstalled = true

        audioEngine.prepare()
        try audioEngine.start()

        recognitionTask = Self.startRecognition(recognizer: recognizer, request: request) { [weak self] transcript, shouldStop in
            Task { @MainActor in
                if let transcript {
                    self?.handleTranscriptUpdate(transcript)
                }
                if shouldStop {
                    guard self?.canStopAfterRecognizerError == true else { return }
                    self?.stop(finalize: false)
                }
            }
        }
    }

    private var canStopAfterRecognizerError: Bool {
        guard let recordingStartedAt else { return true }
        return Date().timeIntervalSince(recordingStartedAt) > 1.5
    }

    private func handleTranscriptUpdate(_ newTranscript: String) {
        transcript = newTranscript

        let trimmed = newTranscript.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        lastTranscriptForSilence = trimmed
        silenceTask?.cancel()
        silenceTask = Task { [weak self, trimmed] in
            try? await Task.sleep(for: .seconds(2))
            await MainActor.run {
                guard let self,
                      self.isRecording,
                      self.lastTranscriptForSilence == trimmed else {
                    return
                }
                self.stop(finalize: true)
            }
        }
    }

    nonisolated private static func startRecognition(
        recognizer: SFSpeechRecognizer,
        request: SFSpeechAudioBufferRecognitionRequest,
        onUpdate: @escaping @Sendable (String?, Bool) -> Void
    ) -> SFSpeechRecognitionTask {
        recognizer.recognitionTask(with: request) { result, error in
            let transcript = result?.bestTranscription.formattedString
            let shouldStop = error != nil
            onUpdate(transcript, shouldStop)
        }
    }

    nonisolated private static func makeAudioTap(
        request: SFSpeechAudioBufferRecognitionRequest
    ) -> AVAudioNodeTapBlock {
        { [weak request] buffer, _ in
            request?.append(buffer)
        }
    }
}

private enum SpeechInputError: LocalizedError {
    case microphoneUnavailable

    var errorDescription: String? {
        switch self {
        case .microphoneUnavailable:
            "当前没有可用的麦克风输入"
        }
    }
}
