import AVFoundation
import Foundation
import Speech

// MARK: - CapCut Pro Smart AI Tools (Auto-Captions & Silence Jump-Cut Remover)

enum SmartAutoTools {
    static func generateAutoCaptions(
        from audioOrVideoURL: URL,
        timelineOffset: Double,
        sourceStart: Double,
        sourceEnd: Double,
        style: CaptionStyle,
        wordsPerCue: Int = 4
    ) async throws -> [CaptionCue] {
        let status = await withCheckedContinuation { cont in
            SFSpeechRecognizer.requestAuthorization { cont.resume(returning: $0) }
        }
        guard status == .authorized else {
            throw NSError(domain: "ClipShadows", code: 30, userInfo: [NSLocalizedDescriptionKey: "Enable Speech Recognition in System Settings > Privacy & Security for Auto-Captions."])
        }
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US")), recognizer.isAvailable, recognizer.supportsOnDeviceRecognition else {
            throw NSError(domain: "ClipShadows", code: 31, userInfo: [NSLocalizedDescriptionKey: "On-device Speech Recognizer is unavailable."])
        }

        // Extract mono audio slice to a temp M4A/WAV for clean recognition
        let tempAudio = FileManager.default.temporaryDirectory.appendingPathComponent("cs-cap-\(UUID().uuidString).m4a")
        defer { try? FileManager.default.removeItem(at: tempAudio) }

        let asset = AVURLAsset(url: audioOrVideoURL)
        guard let exporter = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else {
            throw NSError(domain: "ClipShadows", code: 32, userInfo: [NSLocalizedDescriptionKey: "Could not extract audio track for auto-captions."])
        }
        exporter.timeRange = CMTimeRange(
            start: CMTime(seconds: sourceStart, preferredTimescale: 600),
            duration: CMTime(seconds: max(0.2, sourceEnd - sourceStart), preferredTimescale: 600)
        )
        try await exporter.export(to: tempAudio, as: .m4a)

        let req = SFSpeechURLRecognitionRequest(url: tempAudio)
        req.shouldReportPartialResults = true
        req.addsPunctuation = true
        req.requiresOnDeviceRecognition = true

        let segments: [(text: String, start: Double, dur: Double)] = try await withCheckedThrowingContinuation { cont in
            var resumed = false
            var allSegs: [(text: String, start: Double, dur: Double)] = []
            var currentSegs: [(text: String, start: Double, dur: Double)] = []
            var lastStart: TimeInterval = -1

            recognizer.recognitionTask(with: req) { result, error in
                guard !resumed else { return }
                if let error {
                    resumed = true
                    if !allSegs.isEmpty || !currentSegs.isEmpty {
                        cont.resume(returning: allSegs + currentSegs)
                    } else {
                        cont.resume(throwing: error)
                    }
                    return
                }
                if let result {
                    let segs = result.bestTranscription.segments.map { ($0.substring, $0.timestamp, max(0.08, $0.duration)) }
                    let firstTs = segs.first?.1 ?? -1
                    if !currentSegs.isEmpty, lastStart > 0, firstTs == 0 {
                        allSegs.append(contentsOf: currentSegs)
                        lastStart = -1
                    }
                    if !segs.isEmpty {
                        currentSegs = segs
                        if firstTs > 0 { lastStart = firstTs }
                    }
                    if result.isFinal {
                        resumed = true
                        cont.resume(returning: allSegs + currentSegs)
                    }
                }
            }
        }

        // Group word-level timestamps into punchy CapCut-style caption cards
        var cues: [CaptionCue] = []
        var i = 0
        let groupSize = max(2, min(7, wordsPerCue))
        while i < segments.count {
            let endIdx = min(segments.count, i + groupSize)
            let slice = segments[i..<endIdx]
            let text = slice.map(\.text).joined(separator: " ")
            let start = timelineOffset + (slice.first?.start ?? 0)
            let last = slice.last!
            let end = max(start + 0.35, timelineOffset + last.start + last.dur)
            cues.append(CaptionCue(id: UUID(), text: text, startTime: start, endTime: end, style: style))
            i = endIdx
        }
        return cues
    }
}
