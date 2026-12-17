import AVFoundation
import Foundation
import Synchronization

/// Validate and finish a sibling file before replacing an approved destination.
/// A batch export never replaces an existing item.
struct ExportDestination {
    let final: URL
    let staging: URL
    let existing: URLResourceValues?
    private let folder: FolderIdentity
    /// Test seam. Runs after the last check and immediately before publication.
    var disableSwap = false
    var beforePublication: (@Sendable () throws -> Void)?
    /// Test seam. Runs after the exchange and before a file that is not the earlier export is put back.
    var beforeRestore: (@Sendable () throws -> Void)?
    /// Set when the staging name holds a file that ClipShadows did not write, so cleanup must keep it.
    private let retained = Retained()

    private final class Retained: Sendable {
        let value = Mutex(false)
    }

    private struct FolderIdentity: Equatable {
        let device: dev_t
        let inode: ino_t

        init(containing url: URL) throws {
            var info = stat()
            guard stat(url.deletingLastPathComponent().path, &info) == 0,
                  info.st_mode & S_IFMT == S_IFDIR else {
                throw EditorError("Reconnect the export folder or choose another destination.")
            }
            device = info.st_dev
            inode = info.st_ino
        }
    }

    private static func metadata(at url: URL) throws -> URLResourceValues {
        // File URLs cache metadata between reads. Always re-query at commit time.
        var current = url
        current.removeAllCachedResourceValues()
        let data = try current.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey,
                                                         .contentModificationDateKey, .fileSizeKey, .fileResourceIdentifierKey])
        guard data.isRegularFile == true, data.isSymbolicLink != true else {
            throw EditorError("Choose a regular file as the export destination.")
        }
        return data
    }

    init(url: URL, replace: Bool) throws {
        final = url
        folder = try FolderIdentity(containing: url)
        let fm = FileManager.default
        if fm.fileExists(atPath: url.path) {
            guard replace else { throw EditorError("A file named “\(url.lastPathComponent)” already exists.") }
            existing = try Self.metadata(at: url)
        } else {
            existing = nil
        }
        let suffix = url.pathExtension.lowercased()
        let ext = ["mov", "mp4", "srt", "vtt"].contains(suffix) ? ".\(suffix)" : ""
        staging = url.deletingLastPathComponent().appendingPathComponent(".clipshadows-\(UUID())\(ext)")
    }

    func commitMovie(expectedSize: CGSize, duration: Double, frameRate: Int, requiresAudio: Bool) async throws {
        try Task.checkCancellation()
        let snapshot = try Self.metadata(at: staging)
        let asset = AVURLAsset(url: staging)
        let tracks = try await asset.loadTracks(withMediaType: .video)
        let renderedLength = try await asset.load(.duration)
        guard let track = tracks.first, try await track.load(.naturalSize) == expectedSize,
              abs(renderedLength.seconds - duration) <= 1.0 / Double(frameRate) + 0.01 else {
            throw EditorError("The rendered movie has an unexpected size or duration.")
        }
        if requiresAudio, try await asset.loadTracks(withMediaType: .audio).isEmpty {
            throw EditorError("The movie is missing its audio mix.")
        }
        let range = try await track.load(.timeRange)
        guard abs(range.duration.seconds - duration) <= 1.0 / Double(frameRate) + 0.01 else {
            throw EditorError("The video track ended at an unexpected time.")
        }
        let tolerance = CMTime(value: 1, timescale: CMTimeScale(frameRate))
        let last = CMTimeMaximum(range.start, range.end - CMTimeMultiplyByFloat64(tolerance, multiplier: 0.5))
        let generator = AVAssetImageGenerator(asset: asset)
        generator.requestedTimeToleranceBefore = tolerance
        generator.requestedTimeToleranceAfter = .zero
        do {
            _ = try await generator.image(at: last)
        } catch {
            try Task.checkCancellation()
            throw EditorError("The last video frame could not be read. Your previous export is unchanged.")
        }
        try commit(verified: snapshot)
    }

    func commitSubtitles(expected: Data) throws {
        try Task.checkCancellation()
        let snapshot = try Self.metadata(at: staging)
        guard ["srt", "vtt"].contains(final.pathExtension.lowercased()),
              !expected.isEmpty, snapshot.fileSize == expected.count else {
            throw EditorError("Check the subtitle file and its extension before saving.")
        }
        let handle = try FileHandle(forReadingFrom: staging)
        defer { try? handle.close() }
        guard try handle.read(upToCount: expected.count + 1) == expected else {
            throw EditorError("The subtitle file changed during export. Export again.")
        }
        try commit(verified: snapshot)
    }

    func commit(verified: URLResourceValues? = nil) throws {
        try Task.checkCancellation()
        let fm = FileManager.default
        // Recheck the temporary output after validation, immediately before publication.
        // Neither a finished movie nor a serialized caption file can be empty.
        let staged = try Self.metadata(at: staging)
        guard let size = staged.fileSize, size > 0 else {
            throw EditorError("The export is empty. Try exporting again.")
        }
        if let verified {
            guard staged.fileSize == verified.fileSize,
                  staged.contentModificationDate == verified.contentModificationDate,
                  staged.fileResourceIdentifier?.isEqual(verified.fileResourceIdentifier) == true else {
                throw EditorError("The export changed during validation. Export again.")
            }
        } else {
            throw EditorError("Check the export before saving it.")
        }
        guard try FolderIdentity(containing: final) == folder else {
            throw EditorError("The destination folder changed. Reconnect the original folder and export again.")
        }
        var volume = final.deletingLastPathComponent()
        volume.removeAllCachedResourceValues()
        let renaming = try volume.resourceValues(forKeys: [.volumeSupportsSwapRenamingKey,
                                                           .volumeSupportsExclusiveRenamingKey])
        if let existing {
            guard Self.same(try Self.metadata(at: final), existing) else {
                throw EditorError("The destination changed during export. Choose another file.")
            }
            guard !disableSwap, renaming.volumeSupportsSwapRenaming == true else {
                throw EditorError("This volume cannot safely replace an existing export. Choose a new file name.")
            }
            try adoptAttributes()
            try beforePublication?()
            try swapWithDestination()
            // The staging name now holds whatever was published over. Only the verified
            // earlier export may be replaced. Anything else goes straight back.
            if let replaced = try? Self.metadata(at: staging), Self.same(replaced, existing) { return }
            do {
                try beforeRestore?()
                try swapWithDestination()
            } catch {
                throw keepDisplacedFile()
            }
            throw EditorError("The destination changed during export. Choose another file.")
        } else {
            try beforePublication?()
            guard renaming.volumeSupportsExclusiveRenaming == true else {
                try fm.moveItem(at: staging, to: final)
                return
            }
            guard renamex_np(staging.path, final.path, UInt32(RENAME_EXCL)) == 0 else {
                let code = errno
                if code == EEXIST {
                    throw EditorError("Another file named “\(final.lastPathComponent)” appeared during export. "
                                      + "Choose another name and export again.")
                }
                throw Self.renameError(code, at: final)
            }
        }
    }

    /// The new export now holds the destination name and the staging name holds the file it displaced.
    /// Neither may be deleted. Give the displaced file a visible name, or keep it where it is.
    private func keepDisplacedFile() -> EditorError {
        retained.value.withLock { $0 = true }
        let name = final.deletingPathExtension().lastPathComponent + " (previous)"
        let kept = Self.available(final.deletingLastPathComponent().appendingPathComponent(name)
            .appendingPathExtension(final.pathExtension))
        if renamex_np(staging.path, kept.path, UInt32(RENAME_EXCL)) == 0 {
            return EditorError("Another file took “\(final.lastPathComponent)” while saving. The new export is there now "
                               + "and the other file was kept as “\(kept.lastPathComponent)”.")
        }
        return EditorError("The destination changed while saving and could not be restored. Reconnect the drive. "
                           + "The new export is “\(final.lastPathComponent)” and the file it replaced is the hidden "
                           + "file “\(staging.lastPathComponent)” in the same folder.")
    }

    /// Removes the staging item after export unless it holds a file ClipShadows must keep.
    func cleanupAction(ledger: StagingLedger?) -> @Sendable () -> Void {
        let retained = retained
        return StagingLedger.cleanupAction(for: staging, ledger: ledger) { retained.value.withLock { $0 } }
    }

    private static func same(_ now: URLResourceValues, _ expected: URLResourceValues) -> Bool {
        now.fileSize == expected.fileSize && now.contentModificationDate == expected.contentModificationDate
            && now.fileResourceIdentifier?.isEqual(expected.fileResourceIdentifier) == true
    }

    private static func renameError(_ code: Int32, at url: URL) -> CocoaError {
        CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: url.path,
                                                 NSUnderlyingErrorKey: POSIXError(POSIXErrorCode(rawValue: code) ?? .EIO)])
    }

    /// Exchange the staged export and the destination in one step.
    private func swapWithDestination() throws {
        guard renamex_np(staging.path, final.path, UInt32(RENAME_SWAP)) == 0 else {
            throw Self.renameError(errno, at: final)
        }
    }

    /// `replaceItemAt` keeps the earlier file's permissions, creation date, tags and other
    /// extended attributes. Copy them to the staged export before the swap so it does too.
    private func adoptAttributes() throws {
        guard copyfile(final.path, staging.path, nil, copyfile_flags_t(COPYFILE_ACL | COPYFILE_XATTR)) == 0 else {
            throw Self.renameError(errno, at: staging)
        }
        let earlier = try FileManager.default.attributesOfItem(atPath: final.path)
        let kept = [FileAttributeKey.posixPermissions, .creationDate].reduce(into: [FileAttributeKey: Any]()) {
            $0[$1] = earlier[$1]
        }
        try FileManager.default.setAttributes(kept, ofItemAtPath: staging.path)
    }

    static func available(_ url: URL) -> URL {
        var result = url
        var number = 2
        let fm = FileManager.default
        let ext = url.pathExtension.isEmpty ? "" : ".\(url.pathExtension)"
        var name = url.deletingPathExtension().lastPathComponent
        // A dangling symlink still occupies a filename, even though fileExists follows it.
        while fm.fileExists(atPath: result.path) || (try? fm.destinationOfSymbolicLink(atPath: result.path)) != nil {
            let suffix = " \(number)\(ext)"
            while !name.isEmpty, name.utf8.count + suffix.utf8.count > 255 { name.removeLast() }
            result = url.deletingLastPathComponent().appendingPathComponent(name + suffix)
            number += 1
        }
        return result
    }
}

enum HardwareExporter {
    static func targetBitrate(canvas: CanvasPreset, fps: FrameRatePreset) -> Int {
        let pixels = canvas.size.width * canvas.size.height
        let is4K = pixels >= 3840 * 2000
        return is4K ? (fps == .fps60 ? 55_000_000 : 38_000_000) : (fps == .fps60 ? 22_000_000 : 14_000_000)
    }

    nonisolated static func export(
        project: ClipProject,
        resolveURL: @escaping @Sendable (UUID) -> URL?,
        codec: ExportCodecPreset,
        canvas: CanvasPreset,
        fps: FrameRatePreset,
        destinationURL: URL,
        replace: Bool = false,
        burnCaptions: Bool = true,
        range: Range<Double>? = nil,
        ledger: StagingLedger? = nil,
        includeSilentAudio: Bool? = nil,
        stallLimit: Duration = .seconds(120),
        onProgress: @escaping @Sendable (Double, String) -> Void
    ) async throws {
        do {
            try await render(project: project, resolveURL: resolveURL, codec: codec, canvas: canvas, fps: fps,
                             destinationURL: destinationURL, replace: replace, burnCaptions: burnCaptions, range: range,
                             ledger: ledger, includeSilentAudio: includeSilentAudio, stallLimit: stallLimit,
                             onProgress: onProgress)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw ExportFailure.explain(error, destination: destinationURL)
        }
    }

    private nonisolated static func render(
        project: ClipProject, resolveURL: @escaping @Sendable (UUID) -> URL?, codec: ExportCodecPreset,
        canvas: CanvasPreset, fps: FrameRatePreset, destinationURL: URL, replace: Bool, burnCaptions: Bool,
        range: Range<Double>?, ledger: StagingLedger?, includeSilentAudio: Bool?, stallLimit: Duration,
        onProgress: @escaping @Sendable (Double, String) -> Void
    ) async throws {
        try Task.checkCancellation()
        var range = range
        if let marked = range {
            guard marked.lowerBound >= 0, marked.upperBound <= project.totalDuration + 0.00001,
                  !marked.isEmpty else { throw EditorError("Choose an export range inside the project.") }
            // Marks follow the project rate. Deliver whole frames of the export rate.
            guard let snapped = ExportRange.snap(marked, fps: fps.rawValue, duration: project.totalDuration) else {
                throw EditorError("This export range is too short.")
            }
            range = snapped
        }
        let destination = try ExportDestination(url: destinationURL, replace: replace)
        let cleanup = destination.cleanupAction(ledger: ledger)
        defer { cleanup() }
        onProgress(0.02, "Preparing timeline…")
        var exportProject = project
        exportProject.canvas = canvas
        exportProject.fps = fps
        let built = try await CompositionBuilder.build(project: exportProject, resolveURL: resolveURL,
            renderSizeOverride: canvas.size, window: range, burnCaptions: burnCaptions)

        try Task.checkCancellation()
        let duration = try await built.composition.load(.duration)
        let start = range.map { CompositionBuilder.time($0.lowerBound) } ?? .zero
        let end = range.map { min(duration, CompositionBuilder.time($0.upperBound)) } ?? duration
        let totalDur = (end - start).seconds
        guard totalDur > 0 else { throw EditorError("This export range is too short.") }
        try ExportFailure.checkSpace(at: destination.staging.deletingLastPathComponent(),
                                     needs: ExportFailure.estimatedBytes(codec: codec, canvas: canvas, fps: fps, seconds: totalDur))
        let fileType: AVFileType = (codec == .proRes422HQ) ? .mov : .mp4
        let writer = try AVAssetWriter(outputURL: destination.staging, fileType: fileType)
        let reader = try AVAssetReader(asset: built.composition)
        reader.timeRange = CMTimeRange(start: start, end: end)

        // Video output from Metal-graded AVVideoComposition
        let videoReadSettings: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ]
        let videoOutput = AVAssetReaderVideoCompositionOutput(
            videoTracks: try await built.composition.loadTracks(withMediaType: .video),
            videoSettings: videoReadSettings
        )
        videoOutput.videoComposition = built.videoComposition
        videoOutput.alwaysCopiesSampleData = false
        guard reader.canAdd(videoOutput) else { throw EditorError("Cannot configure the video reader.") }
        reader.add(videoOutput)

        let targetBitrate = Self.targetBitrate(canvas: canvas, fps: fps)

        var videoWriteSettings: [String: Any] = [
            AVVideoWidthKey: Int(canvas.size.width),
            AVVideoColorPropertiesKey: VideoColor.properties,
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
        guard writer.canAdd(videoInput) else { throw EditorError("Cannot configure the video writer.") }
        writer.add(videoInput)

        // Audio mix output. A marked range may fall entirely outside every sound, for example
        // after the music ends. Such a movie has no audio track rather than failing validation.
        let window = CMTimeRange(start: start, end: end)
        var audioTracks: [AVAssetTrack] = []
        for track in try await built.composition.loadTracks(withMediaType: .audio) {
            let segments = try await track.load(.segments)
            if segments.contains(where: { !$0.isEmpty && !$0.timeMapping.target.intersection(window).isEmpty }) {
                audioTracks.append(track)
            }
        }
        // Blocking reads run on their own queue. See SampleReads for why never on a cooperative thread.
        let reads = SampleReads("export")
        var nextAudio: (() async throws -> CMSampleBuffer?)?
        var audioInput: AVAssetWriterInput?
        let wantsAudio = !audioTracks.isEmpty || (includeSilentAudio ?? codec.expectsAudio)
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
            guard reader.canAdd(aOut) else { throw EditorError("Cannot configure the audio reader.") }
            reader.add(aOut)
            nextAudio = { await reads.next(aOut) }
        } else if wantsAudio {
            // Delivery formats expect a stereo track. A picture-only movie or excerpt carries silence.
            var silence = try SilenceSource(from: start, to: end)
            nextAudio = { try silence.next() }
        }
        if wantsAudio {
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
            guard writer.canAdd(aIn) else { throw EditorError("Cannot configure the audio writer.") }
            writer.add(aIn)
            audioInput = aIn
        }

        defer {
            if reader.status == .reading { reader.cancelReading() }
            if writer.status == .writing { writer.cancelWriting() }
        }
        guard await reads.start(reader) else { throw reader.error ?? EditorError("Cannot read this timeline.") }
        guard writer.startWriting() else { throw writer.error ?? EditorError("Cannot start the encoder.") }
        writer.startSession(atSourceTime: start)

        // One task owns both streams and waits for each read before asking for the next, so an
        // AVAssetReaderOutput or AVAssetWriterInput is never used from two places at once.
        // copyNextSampleBuffer can block with no timeout. Cancel and the stall watchdog cancel
        // the reader from outside, which releases it, and the loop then explains why it stopped.
        var finishedVideo = false
        var finishedAudio = audioInput == nil
        var frames = 0
        var lastProgress = 0.0
        let stall = ReaderWatch(reader: reader, limit: stallLimit)
        defer { stall.stop() }
        let stalled = EditorError("The encoder stopped responding. Try another format.")
        try await withTaskCancellationHandler {
            while !finishedVideo || !finishedAudio {
                try Task.checkCancellation()
                if stall.happened { throw stalled }
                guard writer.status == .writing, reader.status != .failed, reader.status != .cancelled else {
                    throw writer.error ?? reader.error ?? EditorError("Encoding stopped unexpectedly.")
                }
                var advanced = false
                if !finishedVideo && videoInput.isReadyForMoreMediaData {
                    if let sample = await reads.next(videoOutput) {
                        guard videoInput.append(sample) else { throw writer.error ?? EditorError("A video frame could not be written.") }
                        frames += 1
                        let p = min(0.98, 0.05 + 0.93 * (sample.presentationTimeStamp - start).seconds / totalDur)
                        if p - lastProgress >= 0.005 {
                            lastProgress = p
                            onProgress(p, "Encoding \(canvas.shortLabel)")
                        }
                    } else {
                        finishedVideo = true
                        videoInput.markAsFinished()
                    }
                    advanced = true
                }
                if !finishedAudio, let nextAudio, let audioInput, audioInput.isReadyForMoreMediaData {
                    if let sample = try await nextAudio() {
                        guard audioInput.append(sample) else { throw writer.error ?? EditorError("An audio sample could not be written.") }
                    } else {
                        finishedAudio = true
                        audioInput.markAsFinished()
                    }
                    advanced = true
                }
                if advanced {
                    stall.progressed()
                } else {
                    try await Task.sleep(for: .milliseconds(2))
                }
            }
        } onCancel: {
            stall.release()
        }
        try Task.checkCancellation()
        if stall.happened { throw stalled }
        guard reader.status == .completed, frames > 0 else {
            throw reader.error ?? EditorError("The timeline did not produce a complete video.")
        }
        try Task.checkCancellation()
        onProgress(0.99, "Finishing movie…")
        try Task.checkCancellation()
        writer.endSession(atSourceTime: end)
        await writer.finishWriting()
        guard writer.status == .completed else {
            throw writer.error ?? EditorError("Cannot finish writing the movie.")
        }

        onProgress(0.995, "Checking movie…")
        try Task.checkCancellation()
        try await destination.commitMovie(expectedSize: canvas.size, duration: totalDur,
                                          frameRate: fps.rawValue, requiresAudio: audioInput != nil)
        onProgress(1.0, "Movie saved")
    }

    nonisolated static func exportSubtitles(_ captions: [CaptionCue], as format: SubtitleFile.Format = .srt,
                                            to url: URL, replace: Bool = false, ledger: StagingLedger? = nil,
                                            prepare: (inout ExportDestination) -> Void = { _ in }) throws {
        var destination = try ExportDestination(url: url, replace: replace)
        prepare(&destination) // Test seam.
        let cleanup = destination.cleanupAction(ledger: ledger)
        defer { cleanup() }
        let text = try SubtitleFile.serialize(captions, as: format)
        let data = Data(text.utf8)
        try data.write(to: destination.staging, options: .withoutOverwriting)
        try destination.commitSubtitles(expected: data)
    }
}

/// Silent 48 kHz 16-bit stereo PCM in tenth-of-a-second buffers, timed from `start` to `end`.
struct SilenceSource {
    static let rate: Int32 = 48_000
    private let format: CMAudioFormatDescription
    private let start: CMTime
    private let total: Int64
    private var written: Int64 = 0

    init(from start: CMTime, to end: CMTime) throws {
        var description = AudioStreamBasicDescription(
            mSampleRate: Double(Self.rate), mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kLinearPCMFormatFlagIsSignedInteger | kLinearPCMFormatFlagIsPacked,
            mBytesPerPacket: 4, mFramesPerPacket: 1, mBytesPerFrame: 4, mChannelsPerFrame: 2,
            mBitsPerChannel: 16, mReserved: 0)
        var format: CMAudioFormatDescription?
        guard CMAudioFormatDescriptionCreate(allocator: kCFAllocatorDefault, asbd: &description, layoutSize: 0, layout: nil,
                                             magicCookieSize: 0, magicCookie: nil, extensions: nil,
                                             formatDescriptionOut: &format) == noErr, let format else {
            throw EditorError("Cannot prepare a silent audio track.")
        }
        self.format = format
        self.start = start
        total = max(0, Int64(((end - start).seconds * Double(Self.rate)).rounded()))
    }

    mutating func next() throws -> CMSampleBuffer? {
        let count = min(Int64(Self.rate / 10), total - written)
        guard count > 0 else { return nil }
        let bytes = Int(count) * 4
        var block: CMBlockBuffer?
        guard CMBlockBufferCreateWithMemoryBlock(allocator: kCFAllocatorDefault, memoryBlock: nil, blockLength: bytes,
                                                 blockAllocator: kCFAllocatorDefault, customBlockSource: nil,
                                                 offsetToData: 0, dataLength: bytes, flags: kCMBlockBufferAssureMemoryNowFlag,
                                                 blockBufferOut: &block) == noErr, let block,
              CMBlockBufferFillDataBytes(with: 0, blockBuffer: block, offsetIntoDestination: 0, dataLength: bytes) == noErr else {
            throw EditorError("Cannot prepare a silent audio track.")
        }
        var sample: CMSampleBuffer?
        let time = start + CMTime(value: written, timescale: Self.rate)
        guard CMAudioSampleBufferCreateReadyWithPacketDescriptions(allocator: kCFAllocatorDefault, dataBuffer: block,
                                                                   formatDescription: format, sampleCount: CMItemCount(count),
                                                                   presentationTimeStamp: time, packetDescriptions: nil,
                                                                   sampleBufferOut: &sample) == noErr, let sample else {
            throw EditorError("Cannot prepare a silent audio track.")
        }
        written += count
        return sample
    }
}

/// Plain-language explanations for the failures people can act on.
enum ExportFailure {
    static func isOutOfSpace(_ error: Error) -> Bool {
        chain(error).contains { e in
            (e.domain == NSCocoaErrorDomain && e.code == NSFileWriteOutOfSpaceError)
                || (e.domain == NSPOSIXErrorDomain && (e.code == Int(ENOSPC) || e.code == Int(EDQUOT)))
                || (e.domain == AVFoundationErrorDomain && e.code == AVError.Code.diskFull.rawValue)
        }
    }

    static func isNoPermission(_ error: Error) -> Bool {
        chain(error).contains { e in
            (e.domain == NSCocoaErrorDomain && e.code == NSFileWriteNoPermissionError)
                || (e.domain == NSPOSIXErrorDomain && (e.code == Int(EACCES) || e.code == Int(EPERM)))
        }
    }

    private static func chain(_ error: Error) -> [NSError] {
        var result: [NSError] = []
        var next: NSError? = error as NSError
        while let current = next, result.count < 8 {
            result.append(current)
            next = current.userInfo[NSUnderlyingErrorKey] as? NSError
        }
        return result
    }

    static func volumeName(for url: URL) -> String {
        var probe = url
        while !FileManager.default.fileExists(atPath: probe.path), probe.pathComponents.count > 1 {
            probe = probe.deletingLastPathComponent()
        }
        return (try? probe.resourceValues(forKeys: [.volumeLocalizedNameKey]).volumeLocalizedName) ?? "the disk"
    }

    static func explain(_ error: Error, destination: URL) -> EditorError {
        let folder = destination.deletingLastPathComponent()
        if isOutOfSpace(error) {
            return EditorError("There isn’t enough free space on “\(volumeName(for: folder))”. Free up space or choose another location, then export again. No partial file was left behind.")
        }
        if !FileManager.default.fileExists(atPath: folder.path) {
            return EditorError("The folder “\(folder.lastPathComponent)” is no longer available. It may have been moved, renamed or disconnected. Choose another location and export again.")
        }
        if isNoPermission(error) {
            return EditorError("ClipShadows can’t write to “\(folder.lastPathComponent)”. Choose a folder you can change, such as Movies.")
        }
        if let error = error as? EditorError { return error }
        return EditorError("The movie couldn’t be finished. \(error.localizedDescription)")
    }

    /// Average delivery size with a 10 percent container margin. ProRes 422 HQ uses Apple's
    /// published target of about 220 Mb/s for 1080p at 30 fps, scaled by pixels and frame rate.
    static func estimatedBytes(codec: ExportCodecPreset, canvas: CanvasPreset, fps: FrameRatePreset, seconds: Double) -> Int64 {
        let pixels = canvas.size.width * canvas.size.height
        let target = Double(HardwareExporter.targetBitrate(canvas: canvas, fps: fps))
        let video: Double
        switch codec {
        case .h264: video = target
        case .hevc: video = target * 0.72
        case .proRes422HQ: video = 220_000_000 * Double(pixels) / (1920 * 1080) * Double(fps.rawValue) / 30
        }
        let audio = codec == .proRes422HQ ? 2_304_000.0 : 256_000
        return Int64((video + audio) / 8 * max(0, seconds) * 1.1)
    }

    static func available(at folder: URL) -> Int64? {
        let values = try? folder.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey])
        if let important = values?.volumeAvailableCapacityForImportantUsage, important > 0 { return important }
        return values?.volumeAvailableCapacity.map(Int64.init)
    }

    /// Tests turn the estimate off to reach a disk that fills up during encoding.
    @TaskLocal static var skipsSpaceCheck = false

    /// Fail before encoding when the volume clearly cannot hold the movie.
    static func checkSpace(at folder: URL, needs bytes: Int64, available: Int64? = nil) throws {
        guard !skipsSpaceCheck || available != nil else { return }
        guard let free = available ?? Self.available(at: folder), free < bytes else { return }
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        throw EditorError("This movie needs about \(formatter.string(fromByteCount: bytes)), but “\(volumeName(for: folder))” has \(formatter.string(fromByteCount: free)) free. Free up space or choose another location.")
    }
}
