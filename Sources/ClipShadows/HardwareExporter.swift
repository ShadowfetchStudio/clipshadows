import AVFoundation
import Foundation

// MARK: - 4K / Social Hardware Exporter (VideoToolbox)

enum HardwareExporter {
    nonisolated static func export(
        project: ClipProject,
        resolveURL: @escaping @Sendable (UUID) -> URL?,
        codec: ExportCodecPreset,
        canvas: CanvasPreset,
        fps: FrameRatePreset,
        destinationURL: URL,
        onProgress: @escaping @Sendable (Double, String) -> Void
    ) async throws {
        onProgress(0.02, "Building 4K timeline composition…")
        var exportProject = project
        exportProject.canvas = canvas
        exportProject.fps = fps
        let built = try await CompositionBuilder.build(project: exportProject, resolveURL: resolveURL, renderSizeOverride: canvas.size)

        let totalDur = max(built.composition.duration.seconds, 0.1)
        let fm = FileManager.default
        if fm.fileExists(atPath: destinationURL.path) {
            try fm.removeItem(at: destinationURL)
        }

        let fileType: AVFileType = (codec == .proRes422HQ) ? .mov : .mp4
        let writer = try AVAssetWriter(outputURL: destinationURL, fileType: fileType)
        let reader = try AVAssetReader(asset: built.composition)

        // Video output from Metal-graded AVVideoComposition
        let videoReadSettings: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ]
        let videoOutput = AVAssetReaderVideoCompositionOutput(
            videoTracks: built.composition.tracks(withMediaType: .video),
            videoSettings: videoReadSettings
        )
        videoOutput.videoComposition = built.videoComposition
        videoOutput.alwaysCopiesSampleData = false
        if reader.canAdd(videoOutput) { reader.add(videoOutput) }

        let pixels = canvas.size.width * canvas.size.height
        let is4K = pixels >= 3840 * 2000
        let targetBitrate = is4K ? (fps == .fps60 ? 55_000_000 : 38_000_000) : (fps == .fps60 ? 22_000_000 : 14_000_000)

        var videoWriteSettings: [String: Any] = [
            AVVideoWidthKey: Int(canvas.size.width),
            AVVideoHeightKey: Int(canvas.size.height)
        ]
        switch codec {
        case .h264:
            videoWriteSettings[AVVideoCodecKey] = AVVideoCodecType.h264
            videoWriteSettings[AVVideoCompressionPropertiesKey] = [
                AVVideoAverageBitRateKey: targetBitrate,
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
                AVVideoExpectedSourceFrameRateKey: fps.rawValue
            ]
        case .hevc:
            videoWriteSettings[AVVideoCodecKey] = AVVideoCodecType.hevc
            videoWriteSettings[AVVideoCompressionPropertiesKey] = [
                AVVideoAverageBitRateKey: Int(Double(targetBitrate) * 0.72),
                AVVideoExpectedSourceFrameRateKey: fps.rawValue
            ]
        case .proRes422HQ:
            videoWriteSettings[AVVideoCodecKey] = AVVideoCodecType.proRes422HQ
        }

        let videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: videoWriteSettings)
        videoInput.expectsMediaDataInRealTime = false
        if writer.canAdd(videoInput) { writer.add(videoInput) }

        // Audio mix output
        let audioTracks = built.composition.tracks(withMediaType: .audio)
        var audioOutput: AVAssetReaderAudioMixOutput?
        var audioInput: AVAssetWriterInput?
        if !audioTracks.isEmpty {
            let aOut = AVAssetReaderAudioMixOutput(audioTracks: audioTracks, audioSettings: [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVSampleRateKey: 48_000,
                AVNumberOfChannelsKey: 2,
                AVLinearPCMBitDepthKey: 16,
                AVLinearPCMIsFloatKey: false,
                AVLinearPCMIsBigEndianKey: false,
                AVLinearPCMIsNonInterleaved: false
            ])
            aOut.audioMix = built.audioMix
            aOut.alwaysCopiesSampleData = false
            if reader.canAdd(aOut) { reader.add(aOut) }
            audioOutput = aOut

            let audioWriteSettings: [String: Any] = (codec == .proRes422HQ)
                ? [
                    AVFormatIDKey: kAudioFormatLinearPCM,
                    AVSampleRateKey: 48_000,
                    AVNumberOfChannelsKey: 2,
                    AVLinearPCMBitDepthKey: 24,
                    AVLinearPCMIsFloatKey: false,
                    AVLinearPCMIsBigEndianKey: false,
                    AVLinearPCMIsNonInterleaved: false
                ]
                : [
                    AVFormatIDKey: kAudioFormatMPEG4AAC,
                    AVSampleRateKey: 48_000,
                    AVNumberOfChannelsKey: 2,
                    AVEncoderBitRateKey: 256_000
                ]
            let aIn = AVAssetWriterInput(mediaType: .audio, outputSettings: audioWriteSettings)
            aIn.expectsMediaDataInRealTime = false
            if writer.canAdd(aIn) { writer.add(aIn) }
            audioInput = aIn
        }

        guard reader.startReading() else {
            throw reader.error ?? NSError(domain: "ClipShadows", code: 20, userInfo: [NSLocalizedDescriptionKey: "Failed to start composition reader."])
        }
        guard writer.startWriting() else {
            throw writer.error ?? NSError(domain: "ClipShadows", code: 21, userInfo: [NSLocalizedDescriptionKey: "Failed to start hardware encoder."])
        }
        writer.startSession(atSourceTime: .zero)
        onProgress(0.05, "Encoding \(canvas.shortLabel) \(fps.label) via VideoToolbox…")

        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let group = DispatchGroup()

            group.enter()
            let vQueue = DispatchQueue(label: "clipshadows.export.video")
            videoInput.requestMediaDataWhenReady(on: vQueue) {
                while videoInput.isReadyForMoreMediaData {
                    if let sample = videoOutput.copyNextSampleBuffer() {
                        let pts = CMSampleBufferGetPresentationTimeStamp(sample).seconds
                        if pts.isFinite {
                            let pct = max(0.05, min(0.98, pts / totalDur))
                            onProgress(pct, "Encoding \(canvas.shortLabel) · \(Int(pct * 100))%")
                        }
                        videoInput.append(sample)
                    } else {
                        videoInput.markAsFinished()
                        group.leave()
                        break
                    }
                }
            }

            if let audioInput, let audioOutput {
                group.enter()
                let aQueue = DispatchQueue(label: "clipshadows.export.audio")
                audioInput.requestMediaDataWhenReady(on: aQueue) {
                    while audioInput.isReadyForMoreMediaData {
                        if let sample = audioOutput.copyNextSampleBuffer() {
                            audioInput.append(sample)
                        } else {
                            audioInput.markAsFinished()
                            group.leave()
                            break
                        }
                    }
                }
            }

            group.notify(queue: DispatchQueue.global(qos: .userInitiated)) {
                continuation.resume()
            }
        }

        await writer.finishWriting()
        if writer.status == .failed {
            throw writer.error ?? NSError(domain: "ClipShadows", code: 22, userInfo: [NSLocalizedDescriptionKey: "Hardware export failed."])
        }
        onProgress(1.0, "Export complete!")
    }

    nonisolated static func exportSRT(captions: [CaptionCue], to url: URL) throws {
        let sorted = captions.sorted { $0.startTime < $1.startTime }
        var lines: [String] = []
        for (idx, cue) in sorted.enumerated() {
            lines.append("\(idx + 1)")
            lines.append("\(srtTime(cue.startTime)) --> \(srtTime(cue.endTime))")
            lines.append(cue.text)
            lines.append("")
        }
        try lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
    }

    nonisolated private static func srtTime(_ seconds: Double) -> String {
        let clamped = max(0, seconds)
        let ms = Int((clamped * 1000).rounded()) % 1000
        let totalS = Int(clamped)
        let s = totalS % 60
        let m = (totalS / 60) % 60
        let h = totalS / 3600
        return String(format: "%02d:%02d:%02d,%03d", h, m, s, ms)
    }
}
