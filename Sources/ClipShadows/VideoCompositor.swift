import AVFoundation
import CoreImage
import Foundation
import Synchronization

enum VideoColor {
    static let space = CGColorSpace(name: CGColorSpace.itur_709)
    static var properties: [String: String] {
        [AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
         AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
         AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2]
    }
}

struct VisualLayer: Sendable {
    enum Source: Sendable {
        case movie(CMPersistentTrackID, CGAffineTransform)
        case still(CIImage)
    }
    let clip: TimelineClip
    let source: Source
    let end: Double

    func draw(at time: Double, in size: CGSize, over base: CIImage,
              frame: (CMPersistentTrackID) -> CIImage?) throws -> CIImage {
        let input: CIImage
        switch source {
        case .movie(let id, let orientation):
            guard let image = frame(id) else { throw EditorError("No video frame for “\(clip.name)”.") }
            // Track transforms use a top-left origin. Convert their linear part to Core Image's y-up space.
            input = image.transformed(by: CGAffineTransform(a: orientation.a, b: -orientation.b,
                                                            c: -orientation.c, d: orientation.d, tx: 0, ty: 0))
        case .still(let image): input = image
        }
        let fraction = progress(at: time)
        let fade = clip.transitionIn == .fadeToBlack ? fraction : 1
        let zoom = clip.transitionIn == .zoomPunch ? 1 + (1 - fraction) * 0.22 : 1
        return ColorPipeline.composeFrame(source: input, canvasSize: size, transform: clip.transform(at: time),
                                          clipGrade: clip.grade, masterGrade: .init(),
                                          transitionAlpha: fade, transitionZoom: zoom, over: base)
    }

    func progress(at time: Double) -> Double {
        let duration = min(clip.timelineDuration, clip.transitionDuration)
        guard duration > 0 else { return 1 }
        return min(1, max(0, (time - clip.timelineStart) / duration))
    }
}

/// Immutable for AVFoundation's lifetime. A separate instruction at each change avoids
/// scanning every clip and caption on every frame.
final class FrameInstruction: NSObject, AVVideoCompositionInstructionProtocol, @unchecked Sendable {
    let timeRange: CMTimeRange
    let enablePostProcessing = false
    let containsTweening = true
    let passthroughTrackID = kCMPersistentTrackID_Invalid
    let requiredSourceTrackIDs: [NSValue]?
    let layers: [VisualLayer]
    let captions: [CaptionCue]
    let master: ColorGrade

    init(range: CMTimeRange, layers: [VisualLayer], captions: [CaptionCue], master: ColorGrade,
         backgroundID: CMPersistentTrackID?) {
        self.timeRange = range
        self.layers = layers
        self.master = master
        self.captions = captions
        var ids = layers.compactMap { layer -> NSNumber? in
            if case let .movie(id, _) = layer.source { return NSNumber(value: id) }
            return nil
        }
        if let backgroundID { ids.append(NSNumber(value: backgroundID)) }
        requiredSourceTrackIDs = ids
    }

    func composedImage(at time: Double, size: CGSize, overlay: CIImage?,
                       frame: (CMPersistentTrackID) -> CIImage?) throws -> CIImage {
        let rect = CGRect(origin: .zero, size: size)
        var base = CIImage(color: .black).cropped(to: rect)
        for track in [TrackKind.videoMain, .videoOverlay] {
            let active = layers.filter { $0.clip.track == track }
            guard let current = active.last else { continue }
            let next = try current.draw(at: time, in: size, over: base, frame: frame)
            if current.clip.transitionIn == .crossDissolve && current.progress(at: time) < 1 {
                var previous = base
                if active.count > 1 {
                    previous = try active[0].draw(at: time, in: size, over: base, frame: frame)
                }
                base = previous.applyingFilter("CIDissolveTransition", parameters: [
                    "inputTargetImage": next, kCIInputTimeKey: current.progress(at: time)
                ])
            } else {
                base = next
            }
        }
        if !master.bypass && !master.isDefault {
            base = ColorPipeline.applyGrade(to: base, grade: master, canvasSize: size)
        }
        return (overlay?.composited(over: base) ?? base).cropped(to: rect)
    }
}

/// AVFoundation owns these instances. Frames use a private serial queue. Only the cancellation
/// generation crosses queues, and is protected by the lock. The overlay cache holds one bitmap.
final class VideoCompositor: NSObject, AVVideoCompositing, @unchecked Sendable {
    private let queue = DispatchQueue(label: "studio.clipshadows.frames", qos: .userInitiated)
    private let lock = NSLock()
    private var generation = 0
    private var cached: (size: CGSize, cues: [CaptionCue], image: CIImage?)?

    var sourcePixelBufferAttributes: [String: any Sendable]? {
        [kCVPixelBufferPixelFormatTypeKey as String: [kCVPixelFormatType_32BGRA],
         kCVPixelBufferMetalCompatibilityKey as String: true]
    }

    var requiredPixelBufferAttributesForRenderContext: [String: any Sendable] {
        [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
         kCVPixelBufferMetalCompatibilityKey as String: true]
    }

    func renderContextChanged(_ newRenderContext: AVVideoCompositionRenderContext) {}

    /// Tests register a caption here to reproduce a reader that never delivers a frame: requests
    /// for frames showing it are held until the reader cancels them. Nothing else is affected.
    static let heldCaptions = Mutex<Set<UUID>>([])
    private var held: [AVAsynchronousVideoCompositionRequest] = []

    func cancelAllPendingVideoCompositionRequests() {
        let release = lock.withLock {
            generation &+= 1
            defer { held = [] }
            return held
        }
        release.forEach { $0.finishCancelledRequest() }
    }

    func startRequest(_ request: AVAsynchronousVideoCompositionRequest) {
        if let spec = request.videoCompositionInstruction as? FrameInstruction, !spec.captions.isEmpty,
           Self.heldCaptions.withLock({ held in spec.captions.contains { held.contains($0.id) } }) {
            lock.withLock { held.append(request) }
            return
        }
        let token = lock.withLock { generation }
        queue.async { [self] in
            autoreleasepool {
                guard lock.withLock({ token == generation }) else { request.finishCancelledRequest(); return }
                do {
                    guard let spec = request.videoCompositionInstruction as? FrameInstruction,
                          let buffer = request.renderContext.newPixelBuffer() else {
                        throw EditorError("Cannot allocate a composited frame.")
                    }
                    let size = request.renderContext.size
                    if cached?.size != size || cached?.cues != spec.captions {
                        let bitmap = spec.captions.isEmpty ? nil : CaptionRenderer.renderOverlay(cues: spec.captions, canvasSize: size)
                        cached = (size, spec.captions, bitmap)
                    }
                    let image = try spec.composedImage(at: request.compositionTime.seconds, size: size, overlay: cached?.image) { id in
                        request.sourceFrame(byTrackID: id).map { CIImage(cvPixelBuffer: $0) }
                    }
                    ColorPipeline.sharedCIContext.render(image, to: buffer, bounds: CGRect(origin: .zero, size: size),
                                                        colorSpace: VideoColor.space)
                    request.finish(withComposedVideoFrame: buffer)
                } catch { request.finish(with: error) }
            }
        }
    }
}
