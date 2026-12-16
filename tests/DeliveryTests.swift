import AVFoundation
import CoreImage
import Foundation
import Testing
@testable import ClipShadows

@Suite(.hangGuard)
struct DeliveryTests {
    /// The full sample is intentionally part of release verification. A debug run
    /// checks a short excerpt unless a developer requests the delivered files.
    @Test func reopenRenderedSampleAndDecodeEveryFrame() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let output = ProcessInfo.processInfo.environment["CLIPSHADOWS_PROOF_DIR"]
        let library = try ProjectLibrary(root: fixture.root)
        let source = try await SampleProject.make(in: library.media)
        let urls = Dictionary(uniqueKeysWithValues: source.mediaPool.map { ($0.id, library.media.appending(path: $0.relativePath)) })
        #if DEBUG
        let range: Range<Double>? = output == nil ? 3.75..<4.75 : nil
        #else
        let range: Range<Double>? = nil
        #endif
        let expected = range.map { $0.upperBound - $0.lowerBound } ?? source.totalDuration
        let file = fixture.root.appending(path: "Alpine Light.mp4")
        try await HardwareExporter.export(project: source, resolveURL: { urls[$0] }, codec: .h264,
                                          canvas: source.canvas, fps: source.fps, destinationURL: file, range: range) { _, _ in }
        let movie = AVURLAsset(url: file)
        let duration = try await movie.load(.duration)
        #expect(abs(duration.seconds - expected) < 0.005)
        let videoTracks = try await movie.loadTracks(withMediaType: .video)
        let video = try #require(videoTracks.first)
        #expect(try await video.load(.naturalSize) == CGSize(width: 1920, height: 1080))
        #expect(try await video.load(.nominalFrameRate) == 24)
        let reader = try AVAssetReader(asset: movie)
        let frames = AVAssetReaderTrackOutput(track: video, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ])
        frames.alwaysCopiesSampleData = false
        reader.add(frames)
        guard reader.startReading() else { throw reader.error ?? EditorError("Cannot read sample.") }
        var count = 0
        let reads = SampleReads("delivery")
        while let frame = await reads.next(frames) {
            try #require(frame.imageBuffer != nil)
            let t = frame.presentationTimeStamp.seconds
            #expect(abs(t - Double(count) / 24.0) < 0.0005)
            count += 1
        }
        #expect(reader.status == .completed)
        #expect(count == Int(expected * 24))
        let mix = try await AudioAnalysis.scan(file, start: 0, end: expected, waveformOnly: true)
        #expect((mix.peaks.max() ?? 0) > 0.03)
        #expect(mix.peaks.filter { $0 > 0.005 }.count > mix.peaks.count / 2)
        let cues = source.captions(in: range)
        for format in SubtitleFile.Format.allCases {
            let url = file.deletingPathExtension().appendingPathExtension(format.rawValue)
            try HardwareExporter.exportSubtitles(cues, as: format, to: url)
            let text = try String(contentsOf: url, encoding: .utf8)
            let parsed = try SubtitleFile.parse(text)
            #expect(parsed.map(\.text) == cues.map(\.text))
            for (a, b) in zip(parsed, cues) {
                #expect(abs(a.startTime - b.startTime) < 0.001)
                #expect(abs(a.endTime - b.endTime) < 0.001)
            }
        }
        guard let output, !output.isEmpty else { return }
        let poster = file.deletingPathExtension().appendingPathExtension("png")
        let generator = AVAssetImageGenerator(asset: movie)
        generator.maximumSize = CGSize(width: 1280, height: 720)
        generator.requestedTimeToleranceAfter = .zero
        generator.requestedTimeToleranceBefore = .zero
        let frame = try await generator.image(at: CMTime(value: 30, timescale: 24))
        let colorSpace = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        try ColorPipeline.sharedCIContext.writePNGRepresentation(of: CIImage(cgImage: frame.image), to: poster,
                                                                 format: .RGBA8, colorSpace: colorSpace)
        let folder = URL(fileURLWithPath: output, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let package = folder.appending(path: "Alpine Light.clipshadows", directoryHint: .isDirectory)
        try await ProjectPackage.write(source, from: library, to: package)
        let copy = try await ProjectPackage.read(package, into: library)
        #expect(copy.project.clips == source.clips)
        for ext in ["mp4", "srt", "vtt", "png"] {
            let url = file.deletingPathExtension().appendingPathExtension(ext)
            try FileManager.default.copyItem(at: url, to: folder.appending(path: url.lastPathComponent))
        }
    }
}
