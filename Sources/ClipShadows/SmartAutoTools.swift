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

    nonisolated static func detectActiveRanges(
        in url: URL,
        sourceStart: Double,
        sourceEnd: Double,
        thresholdDb: Double = -36.0,
        minSilenceDuration: Double = 0.55,
        padSeconds: Double = 0.08
    ) async throws -> [(Double, Double)] {
        let asset = AVURLAsset(url: url)
        guard let audioTrack = try await asset.loadTracks(withMediaType: .audio).first else {
            return [(sourceStart, sourceEnd)]
        }

        let reader = try AVAssetReader(asset: asset)
        reader.timeRange = CMTimeRange(
            start: CMTime(seconds: sourceStart, preferredTimescale: 600),
            duration: CMTime(seconds: max(0.2, sourceEnd - sourceStart), preferredTimescale: 600)
        )
        let output = AVAssetReaderTrackOutput(track: audioTrack, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: 16_000,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsNonInterleaved: false
        ])
        reader.add(output)
        reader.startReading()

        var samples: [Float] = []
        while let sb = output.copyNextSampleBuffer(), let block = CMSampleBufferGetDataBuffer(sb) {
            let len = CMBlockBufferGetDataLength(block)
            var data = Data(count: len)
            data.withUnsafeMutableBytes { ptr in
                if let base = ptr.baseAddress {
                    CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: len, destination: base)
                }
            }
            data.withUnsafeBytes { raw in
                let floats = raw.bindMemory(to: Float.self)
                samples.append(contentsOf: floats)
            }
        }

        let sr = 16_000.0
        let win = Int(sr * 0.05) // 50ms windows
        guard samples.count > win else { return [(sourceStart, sourceEnd)] }
        let thresh = Float(pow(10.0, thresholdDb / 20.0))

        var isSpeech: [Bool] = []
        var offset = 0
        while offset + win <= samples.count {
            var sumSq: Float = 0
            for j in offset..<(offset + win) {
                let v = samples[j]
                sumSq += v * v
            }
            let rms = sqrt(sumSq / Float(win))
            isSpeech.append(rms >= thresh)
            offset += win
        }

        // Convert boolean speech frames into merged active intervals
        var rawRanges: [(Double, Double)] = []
        var inSeg = false
        var segStart = 0.0
        for (idx, active) in isSpeech.enumerated() {
            let t = sourceStart + Double(idx) * 0.05
            if active && !inSeg {
                inSeg = true
                segStart = max(sourceStart, t - padSeconds)
            } else if !active && inSeg {
                inSeg = false
                rawRanges.append((segStart, min(sourceEnd, t + padSeconds)))
            }
        }
        if inSeg {
            rawRanges.append((segStart, sourceEnd))
        }
        guard !rawRanges.isEmpty else { return [(sourceStart, sourceEnd)] }

        // Merge intervals separated by less than minSilenceDuration
        var merged: [(Double, Double)] = [rawRanges[0]]
        for r in rawRanges.dropFirst() {
            if r.0 - merged[merged.count - 1].1 < minSilenceDuration {
                merged[merged.count - 1].1 = max(merged[merged.count - 1].1, r.1)
            } else {
                merged.append(r)
            }
        }
        return merged.filter { ($0.1 - $0.0) >= 0.25 }
    }
}
