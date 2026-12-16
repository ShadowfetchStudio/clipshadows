import AVFoundation
import CoreImage
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import ClipShadows

extension Fixture {
    func video(_ name: String, color: CIColor, frames: Int = 30,
               orientation: CGAffineTransform = .identity) async throws -> MediaAsset {
        let url = root.appending(path: name + ".mov")
        try await MovieFrames.write(to: url, size: CGSize(width: 320, height: 180), fps: 30,
                                    count: frames, transform: orientation) { _ in CIImage(color: color) }
        return MediaAsset(id: UUID(), name: name, relativePath: url.lastPathComponent, kind: .video,
                          duration: Double(frames) / 30, width: 320, height: 180, fps: 30, hasAudio: false, addedAt: .now)
    }

    func still(_ name: String, color: CIColor) throws -> MediaAsset {
        let url = root.appending(path: name + ".png")
        let image = CIImage(color: color).cropped(to: CGRect(x: 0, y: 0, width: 320, height: 180))
        try ColorPipeline.sharedCIContext.writePNGRepresentation(of: image, to: url, format: .RGBA8,
                                                               colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!)
        return MediaAsset(id: UUID(), name: name, relativePath: url.lastPathComponent, kind: .image,
                          duration: 2, width: 320, height: 180, fps: 0, hasAudio: false, addedAt: .now)
    }

    func tone(_ name: String, duration: Double = 2, silence: Range<Double>? = nil) throws -> MediaAsset {
        let file = root.appending(path: name + ".wav")
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 1))
        let writer = try AVAudioFile(forWriting: file, settings: format.settings)
        let count = Int(duration * format.sampleRate)
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: UInt32(count)))
        buffer.frameLength = UInt32(count)
        for i in 0..<count {
            let t = Double(i) / format.sampleRate
            buffer.floatChannelData![0][i] = silence?.contains(t) == true ? 0 : 0.45 * Float(sin(440 * 2 * .pi * t))
        }
        try writer.write(from: buffer)
        return MediaAsset(id: UUID(), name: name, relativePath: file.lastPathComponent, kind: .audio,
                          duration: duration, width: 0, height: 0, fps: 0, hasAudio: true, addedAt: .now)
    }

    /// A camera-style movie whose sound track can outlast its picture, encoded in one pass.
    /// `pictureStart` delays the first picture frame, as when a recorder starts sound first.
    func camera(_ name: String, frames: Int, soundSeconds: Double, pictureStart: Double = 0,
                color: @escaping @Sendable (Int) -> CIColor) async throws -> URL {
        let picture = root.appending(path: name + "-picture.mov")
        try await MovieFrames.write(to: picture, size: CGSize(width: 320, height: 180), fps: 30, count: frames) {
            CIImage(color: color($0))
        }
        let tone = try tone(name + "-sound", duration: soundSeconds)
        let url = root.appending(path: name + ".mov")
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        var inputs: [(AVAssetReaderTrackOutput, AVAssetWriterInput)] = []
        var readers: [AVAssetReader] = []
        for (file, type) in [(picture, AVMediaType.video), (root.appending(path: tone.relativePath), .audio)] {
            let asset = AVURLAsset(url: file)
            let track = try #require(try await asset.loadTracks(withMediaType: type).first)
            let reader = try AVAssetReader(asset: asset)
            let pcm: [String: Any] = [AVFormatIDKey: kAudioFormatLinearPCM, AVLinearPCMBitDepthKey: 16,
                                      AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false,
                                      AVLinearPCMIsNonInterleaved: false]
            let output = AVAssetReaderTrackOutput(track: track, outputSettings: type == .audio ? pcm : nil)
            reader.add(output)
            let hint = try await track.load(.formatDescriptions).first
            let input = AVAssetWriterInput(mediaType: type, outputSettings: type == .audio ? [
                AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 48000, AVNumberOfChannelsKey: 1
            ] : nil, sourceFormatHint: type == .video ? hint : nil)
            input.expectsMediaDataInRealTime = false
            writer.add(input)
            readers.append(reader)
            inputs.append((output, input))
        }
        for reader in readers { #expect(reader.startReading()) }
        #expect(writer.startWriting())
        writer.startSession(atSourceTime: .zero)
        // Feed both tracks as each becomes ready. The writer interleaves them, so filling the
        // picture first stops it after about two seconds while it waits for sound.
        var finished = Array(repeating: false, count: inputs.count)
        var lastProgress = ContinuousClock.now
        let reads = SampleReads("fixture")
        while finished.contains(false) {
            var progressed = false
            for (index, (output, input)) in inputs.enumerated() where !finished[index] {
                while input.isReadyForMoreMediaData {
                    progressed = true
                    guard var sample = await reads.next(output) else {
                        input.markAsFinished()
                        finished[index] = true
                        break
                    }
                    if input.mediaType == .video, pictureStart > 0 {
                        sample = try delayed(sample, by: CMTime(seconds: pictureStart, preferredTimescale: 600))
                    }
                    #expect(input.append(sample))
                }
            }
            if progressed { lastProgress = .now; continue }
            guard writer.status == .writing else { throw writer.error ?? EditorError("Fixture writer stopped.") }
            if ContinuousClock.now - lastProgress > .seconds(30) {
                writer.cancelWriting()
                throw EditorError("Fixture writer made no progress for 30 seconds.")
            }
            try await Task.sleep(for: .milliseconds(2))
        }
        await writer.finishWriting()
        if let error = writer.error { throw error }
        return url
    }

    private func delayed(_ sample: CMSampleBuffer, by offset: CMTime) throws -> CMSampleBuffer {
        var timing = try sample.sampleTimingInfos()
        for i in timing.indices {
            timing[i].presentationTimeStamp = timing[i].presentationTimeStamp + offset
            if timing[i].decodeTimeStamp.isValid { timing[i].decodeTimeStamp = timing[i].decodeTimeStamp + offset }
        }
        return try CMSampleBuffer(copying: sample, withNewTiming: timing)
    }

    func resolver(_ project: ClipProject) -> @Sendable (UUID) -> URL? {
        let urls = Dictionary(uniqueKeysWithValues: project.mediaPool.map { ($0.id, root.appending(path: $0.relativePath)) })
        return { urls[$0] }
    }

    func read(_ project: ClipProject, sample: Set<Int>, pixels: [CGPoint]) async throws -> [Int: [[UInt8]]] {
        let timeline = try await CompositionBuilder.build(project: project, resolveURL: resolver(project),
                                                          renderSizeOverride: CGSize(width: 320, height: 180))
        let reader = try AVAssetReader(asset: timeline.composition)
        let tracks = try await timeline.composition.loadTracks(withMediaType: .video)
        let output = AVAssetReaderVideoCompositionOutput(videoTracks: tracks, videoSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ])
        output.videoComposition = timeline.videoComposition
        reader.add(output)
        guard reader.startReading() else { throw reader.error ?? EditorError("Failed to read.") }
        var result: [Int: [[UInt8]]] = [:]
        var count = 0
        let reads = SampleReads("fixture-read")
        while let frame = await reads.next(output), let pixelBuffer = frame.imageBuffer {
            let index = Int((frame.presentationTimeStamp.seconds * Double(project.fps.rawValue)).rounded())
            count += 1
            if sample.contains(index) {
                let image = CIImage(cvPixelBuffer: pixelBuffer)
                result[index] = pixels.map { RenderTests.pixel(image, x: Int($0.x), y: Int($0.y)) }
            }
        }
        if let error = reader.error { throw error }
        #expect(reader.status == .completed)
        #expect(count == Int((project.totalDuration * Double(project.fps.rawValue)).rounded(.up)))
        #expect(Set(result.keys) == sample)
        return result
    }
}
