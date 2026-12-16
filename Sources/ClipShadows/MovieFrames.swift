import AVFoundation
import CoreImage
import Foundation

/// A short source of frames for timelines made only of stills, sound, or titles.
/// Also used for sample footage and deterministic, fully local render tests.
enum MovieFrames {
    static func write(to url: URL, size: CGSize, fps: Int, count: Int,
                      transform: CGAffineTransform = .identity, codec: AVVideoCodecType = .h264,
                      image: @Sendable (Int) -> CIImage) async throws {
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoColorPropertiesKey: VideoColor.properties,
            AVVideoCodecKey: codec, AVVideoWidthKey: Int(size.width), AVVideoHeightKey: Int(size.height)
        ])
        input.transform = transform
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: Int(size.width), kCVPixelBufferHeightKey as String: Int(size.height),
            kCVPixelBufferIOSurfacePropertiesKey as String: [:] as [String: String]
        ])
        guard writer.canAdd(input) else { throw EditorError("Cannot create a video track.") }
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? EditorError("Cannot start the video writer.") }
        defer { if writer.status == .writing { writer.cancelWriting() } }
        writer.startSession(atSourceTime: .zero)
        guard let pool = adaptor.pixelBufferPool else { throw EditorError("Cannot allocate video frames.") }
        for n in 0..<count {
            try Task.checkCancellation()
            while !input.isReadyForMoreMediaData {
                guard writer.status == .writing else { throw writer.error ?? EditorError("Frame writer stopped.") }
                try await Task.sleep(for: .milliseconds(2))
            }
            try autoreleasepool {
                var pixelBuffer: CVPixelBuffer?
                guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pixelBuffer) == kCVReturnSuccess,
                      let pixelBuffer else { throw EditorError("Cannot allocate a video frame.") }
                ColorPipeline.sharedCIContext.render(image(n), to: pixelBuffer,
                                                     bounds: CGRect(origin: .zero, size: size),
                                                     colorSpace: VideoColor.space)
                let pts = CMTime(value: Int64(n), timescale: Int32(fps))
                guard adaptor.append(pixelBuffer, withPresentationTime: pts) else {
                    throw writer.error ?? EditorError("Cannot encode the video frame.")
                }
            }
        }
        input.markAsFinished()
        writer.endSession(atSourceTime: CMTime(value: Int64(count), timescale: Int32(fps)))
        await writer.finishWriting()
        guard writer.status == .completed else { throw writer.error ?? EditorError("Cannot finish the video.") }
    }
}

actor BackgroundMovie {
    static let shared = BackgroundMovie()
    private var writing: (id: UUID, task: Task<URL, Error>)?

    func url() async throws -> URL {
        if let current = writing {
            let existing = try await current.task.value
            if FileManager.default.fileExists(atPath: existing.path) { return existing }
            if writing?.id == current.id { writing = nil }
        }
        if let current = writing {
            return try await current.task.value
        }
        let id = UUID()
        let task = Task {
            let url = FileManager.default.temporaryDirectory.appending(path: "clipshadows-\(UUID()).mov")
            try await MovieFrames.write(to: url, size: CGSize(width: 64, height: 64), fps: 2, count: 2, codec: .jpeg) { _ in
                CIImage(color: .black)
            }
            return url
        }
        writing = (id, task)
        do { return try await task.value }
        catch {
            if writing?.id == id { writing = nil }
            throw error
        }
    }
}
