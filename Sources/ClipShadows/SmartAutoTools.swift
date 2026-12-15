import AVFoundation
import Foundation
import Speech

struct SpokenWord: Sendable {
    let text: String
    let start: Double
    let duration: Double
}

enum SmartAutoTools {
    /// Word timestamps are relative to the trimmed audio slice, measured at source speed.
    static func group(_ words: [SpokenWord], for clip: TimelineClip, style: CaptionStyle, wordsPerCue: Int) -> [CaptionCue] {
        let valid = words.filter { $0.start.isFinite && $0.start >= 0 && $0.start < clip.sourceDuration && !$0.text.isEmpty }
        let limit = min(12, max(1, wordsPerCue))
        var cues: [CaptionCue] = []
        var i = 0
        while i < valid.count {
            var end = i + 1
            while end < valid.count, end - i < limit {
                let previous = valid[end - 1]
                if valid[end].start - previous.start - previous.duration > 0.7 { break }
                if let last = previous.text.last, ".!?。！？".contains(last) { break }
                end += 1
            }
            let last = valid[end - 1]
            let start = clip.timelineStart + valid[i].start / clip.speed
            let next = end == valid.count ? clip.timelineEnd : clip.timelineStart + valid[end].start / clip.speed
            let out = min(next, clip.timelineEnd, max(start + 0.25, clip.timelineStart + (last.start + last.duration) / clip.speed))
            let text = valid[i..<end].map(\.text).joined(separator: " ")
            if out > start {
                cues.append(CaptionCue(id: UUID(), text: text, startTime: start, endTime: out, style: style, linkedClipID: clip.id))
            }
            i = end
        }
        return cues
    }

    @MainActor
    static func generateAutoCaptions(from url: URL, clip: TimelineClip, locale: String,
                                     style: CaptionStyle, wordsPerCue: Int) async throws -> [CaptionCue] {
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: locale)),
              recognizer.supportsOnDeviceRecognition else {
            throw EditorError("On-device transcription isn’t available for this language. Choose another language or import subtitles.")
        }
        let status = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
        }
        guard status == .authorized else {
            throw EditorError("ClipShadows needs permission to recognize speech on this Mac. Allow it in System Settings › Privacy & Security › Speech Recognition, then transcribe again.",
                              recovery: .openSpeechSettings)
        }
        guard recognizer.isAvailable else { throw EditorError("Speech recognition is currently unavailable.") }
        var words: [SpokenWord] = []
        var offset = 0.0
        // Keep each request comfortably below the recognizer's one-minute limit.
        while offset < clip.sourceDuration - 0.001 {
            try Task.checkCancellation()
            let duration = min(50.0, clip.sourceDuration - offset)
            let slice = FileManager.default.temporaryDirectory.appending(path: "clipshadows-\(UUID()).m4a")
            defer { try? FileManager.default.removeItem(at: slice) }
            try await extract(url, to: slice, start: clip.sourceStart + offset, duration: duration)
            try Task.checkCancellation()
            let segments = try await LocalSpeechRequest().transcribe(slice, using: recognizer)
            words += segments.map { SpokenWord(text: $0.text, start: $0.start + offset, duration: $0.duration) }
            offset += duration
        }
        return group(words, for: clip, style: style, wordsPerCue: wordsPerCue)
    }

    private static func extract(_ url: URL, to output: URL, start: Double, duration: Double) async throws {
        let asset = AVURLAsset(url: url)
        guard let exporter = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else {
            throw EditorError("Cannot prepare the selected audio for transcription.")
        }
        exporter.timeRange = CMTimeRange(start: CompositionBuilder.time(start), duration: CompositionBuilder.time(duration))
        try await exporter.export(to: output, as: .m4a)
    }
}

/// Serialize completion, timeout and cancellation on the main actor. A late Speech
/// callback cannot resume a continuation twice or insert text into a newer edit.
@MainActor
private final class LocalSpeechRequest {
    private var continuation: CheckedContinuation<[SpokenWord], Error>?
    private var task: SFSpeechRecognitionTask?
    private var timeout: Task<Void, Never>?

    func transcribe(_ file: URL, using recognizer: SFSpeechRecognizer) async throws -> [SpokenWord] {
        let request = SFSpeechURLRecognitionRequest(url: file)
        request.shouldReportPartialResults = false
        request.addsPunctuation = true
        request.requiresOnDeviceRecognition = true
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                self.continuation = continuation
                self.timeout = Task { [weak self] in
                    do { try await Task.sleep(for: .seconds(120)) } catch { return }
                    self?.finish(.failure(EditorError("Transcription timed out. Try a shorter clip.")))
                }
                self.task = recognizer.recognitionTask(with: request) { [weak self] result, error in
                    if let error {
                        Task { @MainActor in self?.finish(.failure(error)) }
                    } else if let result, result.isFinal {
                        let words = result.bestTranscription.segments.map {
                            SpokenWord(text: $0.substring, start: $0.timestamp, duration: max(0.08, $0.duration))
                        }
                        Task { @MainActor in self?.finish(.success(words)) }
                    }
                }
            }
        } onCancel: {
            Task { @MainActor in self.finish(.failure(CancellationError())) }
        }
    }

    private func finish(_ result: Result<[SpokenWord], Error>) {
        guard let continuation else { return }
        self.continuation = nil
        timeout?.cancel()
        timeout = nil
        task?.cancel()
        task = nil
        continuation.resume(with: result)
    }
}
