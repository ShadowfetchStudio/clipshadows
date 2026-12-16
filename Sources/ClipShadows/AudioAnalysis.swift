import CoreImage
import AVFoundation
import Foundation
import ImageIO
import Synchronization

struct AudioSpan: Equatable, Sendable {
    var start: Double
    var end: Double
    var duration: Double { end - start }
}

struct SilenceReview: Identifiable {
    let clip: TimelineClip
    let ranges: [AudioSpan]
    var id: UUID { clip.id }
    var removed: Double { max(0, (clip.sourceDuration - ranges.reduce(0) { $0 + $1.duration }) / clip.speed) }
}

struct AudioAnalysis {
    let peaks: [Float]
    let ranges: [AudioSpan]

    /// Decode in small buffers and retain at most 4,096 peaks, plus the active spans.
    /// The pause threshold is applied before padding so the displayed value is exact.
    /// Cancelling, or two minutes without a buffer (`stallLimit`), stops the reader.
    static func scan(_ url: URL, start: Double, end: Double, threshold: Double = -36,
                     minimumPause: Double = 0.55, pad: Double = 0.08, waveformOnly: Bool = false,
                     stallLimit: Duration = .seconds(120)) async throws -> Self {
        let asset = AVURLAsset(url: url)
        guard end > start, let track = try await asset.loadTracks(withMediaType: .audio).first else {
            throw EditorError("Choose a clip with an audio track.")
        }
        let reader = try AVAssetReader(asset: asset)
        reader.timeRange = CMTimeRange(start: CompositionBuilder.time(start), end: CompositionBuilder.time(end))
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 16_000, AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true, AVLinearPCMIsNonInterleaved: false
        ])
        guard reader.canAdd(output) else { throw EditorError("Cannot read this audio format.") }
        reader.add(output)
        let reads = SampleReads("audio")
        guard await reads.start(reader) else { throw reader.error ?? EditorError("Cannot read audio.") }
        defer { if reader.status == .reading { reader.cancelReading() } }

        let sampleRate = 16_000.0
        let window = 320 // 20 ms
        let powerThreshold = Float(pow(10, threshold / 10))
        let bins = max(1, min(4096, Int(ceil((end - start) * 50))))
        var peaks = [Float](repeating: 0, count: bins)
        var ranges: [AudioSpan] = []
        var processed = 0
        var count = 0
        var power: Float = 0
        var peak: Float = 0

        func finishWindow() {
            guard count > 0 else { return }
            let t = Double(processed - count) / sampleRate
            let bin = min(bins - 1, max(0, Int(t / (end - start) * Double(bins))))
            peaks[bin] = max(peak, peaks[bin])
            if !waveformOnly && power / Float(count) >= powerThreshold {
                let span = AudioSpan(start: start + t, end: min(end, start + Double(processed) / sampleRate))
                if let last = ranges.last, span.start - last.end < minimumPause - 0.000001 {
                    ranges[ranges.count - 1].end = span.end
                } else {
                    ranges.append(span)
                }
            }
            power = 0
            peak = 0
            count = 0
        }
        // Reads run on their own queue (see SampleReads). Cancel and the watchdog release a blocked read.
        let watch = ReaderWatch(reader: reader, limit: stallLimit)
        defer { watch.stop() }
        try await withTaskCancellationHandler {
            while let sample = await reads.next(output) {
                try Task.checkCancellation()
                watch.progressed()
                guard let block = sample.dataBuffer else { continue }
                let size = CMBlockBufferGetDataLength(block)
                var values = [Float](repeating: 0, count: size / MemoryLayout<Float>.size)
                guard size > 0, size % MemoryLayout<Float>.size == 0 else { continue }
                let status = values.withUnsafeMutableBytes {
                    CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: size, destination: $0.baseAddress!)
                }
                guard status == kCMBlockBufferNoErr else { throw EditorError("Cannot decode the audio samples.") }
                for value in values {
                    peak = max(peak, abs(value))
                    power += value * value
                    count += 1
                    processed += 1
                    if count == window { finishWindow() }
                }
            }
        } onCancel: {
            watch.release()
        }
        try Task.checkCancellation()
        if watch.happened { throw EditorError("Reading this audio stopped responding.") }
        finishWindow()
        guard reader.status == .completed else { throw reader.error ?? EditorError("Audio analysis was interrupted.") }
        if ranges.isEmpty { return Self(peaks: peaks, ranges: [.init(start: start, end: end)]) }
        var padded: [AudioSpan] = []
        for var span in ranges {
            span.start = span.start - start < minimumPause ? start : max(start, span.start - pad)
            span.end = end - span.end < minimumPause ? end : min(end, span.end + pad)
            if let last = padded.last, last.end >= span.start {
                padded[padded.count - 1].end = max(last.end, span.end)
            } else if span.end > span.start {
                padded.append(span)
            }
        }
        return Self(peaks: peaks, ranges: padded)
    }
}

actor MediaPreviews {
    static let shared = MediaPreviews()
    static let maxConcurrentScans = 4
    private struct InFlightScan {
        let id: UUID
        let task: Task<[Float], Error>
        var waiters: Int
    }
    private let images = NSCache<NSString, CGImage>()
    private var waveforms: [URL: [Float]] = [:]
    private var waveformOrder: [URL] = []
    private var scans: [URL: InFlightScan] = [:]
    private var activeScans = 0
    private var scanWaiters: [CheckedContinuation<Void, Never>] = []
    private(set) var peakConcurrentScans = 0

    init() {
        images.totalCostLimit = 32 * 1024 * 1024
    }

    func resetMetrics() {
        peakConcurrentScans = activeScans
    }

    private func acquireScanSlot() async {
        if activeScans < Self.maxConcurrentScans {
            activeScans += 1
            peakConcurrentScans = max(peakConcurrentScans, activeScans)
            return
        }
        await withCheckedContinuation { continuation in
            scanWaiters.append(continuation)
        }
    }

    private func releaseScanSlot() {
        if !scanWaiters.isEmpty {
            let next = scanWaiters.removeFirst()
            next.resume()
        } else {
            activeScans = max(0, activeScans - 1)
        }
    }

    private func finishScan(url: URL, id: UUID, peaks: [Float]?) {
        if scans[url]?.id == id { scans[url] = nil }
        if let peaks {
            if waveforms[url] == nil {
                waveformOrder.append(url)
                while waveformOrder.count > 128 {
                    let evicted = waveformOrder.removeFirst()
                    waveforms.removeValue(forKey: evicted)
                }
            }
            waveforms[url] = peaks
        }
    }

    private func leaveScan(url: URL, id: UUID) {
        guard var entry = scans[url], entry.id == id else { return }
        entry.waiters -= 1
        if entry.waiters <= 0 {
            scans[url] = nil
            entry.task.cancel()
        } else {
            scans[url] = entry
        }
    }

    func thumbnail(for media: MediaAsset, url: URL, at time: Double = 0, look: ColorLookPreset?) async throws -> CGImage {
        guard let look, look != .neutral else { return try await thumbnail(for: media, url: url, at: time) }
        let key = "\(url.absoluteString)-\(Int(time * 10))-\(look.rawValue)" as NSString
        if let cached = images.object(forKey: key) { return cached }
        let plain = try await thumbnail(for: media, url: url, at: time)
        let source = CIImage(cgImage: plain)
        let graded = ColorPipeline.applyGrade(to: source, grade: look.grade, canvasSize: source.extent.size)
        guard let image = ColorPipeline.sharedCIContext.createCGImage(graded, from: source.extent) else {
            throw EditorError("Cannot grade the thumbnail.")
        }
        images.setObject(image, forKey: key, cost: image.bytesPerRow * image.height)
        return image
    }

    func thumbnail(for media: MediaAsset, url: URL, at time: Double = 0) async throws -> CGImage {
        let key = "\(url.absoluteString)-\(Int(time * 10))" as NSString
        if let cached = images.object(forKey: key) { return cached }
        let image: CGImage
        if media.kind == .image {
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceThumbnailMaxPixelSize: 320
                  ] as CFDictionary) else { throw EditorError("Cannot make an image thumbnail.") }
            image = cg
        } else {
            let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: 320, height: 320)
            generator.requestedTimeToleranceBefore = .zero
            generator.requestedTimeToleranceAfter = CMTime(seconds: 0.15, preferredTimescale: 600)
            image = try await generator.image(at: CompositionBuilder.time(time)).image
        }
        images.setObject(image, forKey: key, cost: image.bytesPerRow * image.height)
        return image
    }

    func waveform(for media: MediaAsset, url: URL) async throws -> [Float] {
        if let peaks = waveforms[url] { return peaks }
        let entry: InFlightScan
        if var existing = scans[url] {
            existing.waiters += 1
            scans[url] = existing
            entry = existing
        } else {
            let id = UUID()
            let duration = media.duration
            let task = Task(priority: .utility) { [weak self] () async throws -> [Float] in
                guard let self else { throw CancellationError() }
                await self.acquireScanSlot()
                let peaks: [Float]
                do {
                    try Task.checkCancellation()
                    peaks = try await AudioAnalysis.scan(url, start: 0, end: duration, waveformOnly: true).peaks
                } catch {
                    await self.releaseScanSlot()
                    await self.finishScan(url: url, id: id, peaks: nil)
                    throw error
                }
                await self.releaseScanSlot()
                await self.finishScan(url: url, id: id, peaks: peaks)
                return peaks
            }
            let created = InFlightScan(id: id, task: task, waiters: 1)
            scans[url] = created
            entry = created
        }
        let left = Mutex(false)
        let id = entry.id
        let leave: @Sendable () -> Void = { [weak self] in
            guard left.withLock({ was in defer { was = true }; return !was }) else { return }
            Task { await self?.leaveScan(url: url, id: id) }
        }
        return try await withTaskCancellationHandler {
            let peaks = try await entry.task.value
            leave()
            try Task.checkCancellation()
            return peaks
        } onCancel: {
            leave()
        }
    }
}
