import AVFoundation
import CoreImage
import Foundation

struct BuiltTimeline {
    let composition: AVMutableComposition
    let videoComposition: AVVideoComposition
    let audioMix: AVAudioMix
}

enum CompositionBuilder {
    static let timescale: CMTimeScale = 60_000
    static func time(_ value: Double) -> CMTime { CMTime(seconds: value, preferredTimescale: timescale) }

    static func build(project: ClipProject, resolveURL: @Sendable (UUID) -> URL?,
                      renderSizeOverride: CGSize? = nil, window: Range<Double>? = nil,
                      burnCaptions: Bool = true) async throws -> BuiltTimeline {
        guard project.totalDuration > 0 else { throw EditorError("Add a clip or a caption first.") }
        let composition = AVMutableComposition()
        let assets = Dictionary(uniqueKeysWithValues: project.mediaPool.map { ($0.id, $0) })
        var files: [UUID: URL] = [:]
        var sources: [UUID: AVURLAsset] = [:]
        var pictures: [UUID: (track: AVAssetTrack, range: CMTimeRange, transform: CGAffineTransform)] = [:]
        var sounds: [UUID: (track: AVAssetTrack, range: CMTimeRange)] = [:]
        var stills: [UUID: CIImage] = [:]
        var inputs: [AVMutableAudioMixInputParameters] = []
        var layers: [VisualLayer] = []
        var backgroundID: CMPersistentTrackID?

        func addTrack(_ type: AVMediaType) throws -> AVMutableCompositionTrack {
            guard let track = composition.addMutableTrack(withMediaType: type, preferredTrackID: kCMPersistentTrackID_Invalid)
            else { throw EditorError("Cannot allocate a composition track.") }
            return track
        }

        for lane in TrackKind.allCases {
            let clips = project.clips.filter { $0.track == lane }.sorted { $0.timelineStart < $1.timelineStart }
            var videoTracks: [Int: AVMutableCompositionTrack] = [:]
            var audioTrack: AVMutableCompositionTrack?
            var audioParameters: AVMutableAudioMixInputParameters?
            for (i, clip) in clips.enumerated() {
                try Task.checkCancellation()
                var tail = 0.0
                if i + 1 < clips.count {
                    let next = clips[i + 1]
                    if next.transitionIn == .crossDissolve, abs(next.timelineStart - clip.timelineEnd) < 0.0001 {
                        tail = min(next.timelineDuration, next.transitionDuration)
                    }
                }

                // Keep source timestamps and the outgoing side of a dissolve.
                if let window, time(clip.timelineStart) >= time(window.upperBound)
                    || time(clip.timelineEnd + tail) <= time(window.lowerBound) { continue }
                guard let media = assets[clip.mediaId] else {
                    throw EditorError("No media entry for “\(clip.name)”.")
                }
                let url: URL
                if let cached = files[media.id] {
                    url = cached
                } else {
                    guard let file = resolveURL(media.id), FileManager.default.isReadableFile(atPath: file.path) else {
                        throw EditorError("“\(clip.name)” is offline. Relink it in the media library.")
                    }
                    files[media.id] = file
                    url = file
                }
                let start = time(clip.timelineStart)
                let end = time(clip.timelineEnd)
                let range = CMTimeRange(start: time(clip.sourceStart), end: time(clip.sourceEnd))
                if media.kind == .image {
                    guard let image = stills[media.id] ?? CIImage(contentsOf: url, options: [.applyOrientationProperty: true]) else {
                        throw EditorError("Cannot open the image “\(clip.name)”.")
                    }
                    stills[media.id] = image
                    layers.append(VisualLayer(clip: clip, source: .still(image), end: clip.timelineEnd + tail))
                    continue
                }
                let asset = sources[media.id] ?? AVURLAsset(url: url)
                sources[media.id] = asset
                if lane.isVideo {
                    if pictures[media.id] == nil, let track = try await asset.loadTracks(withMediaType: .video).first {
                        let (range, transform, segments) = try await track.load(.timeRange, .preferredTransform, .segments)
                        pictures[media.id] = (track, pictureRange(range, segments: segments), transform)
                    }
                    guard let (source, sourceRange, transform) = pictures[media.id] else {
                        throw EditorError("The video track in “\(clip.name)” is unavailable.")
                    }
                    // Alternating tracks let the previous shot remain visible under a dissolve.
                    let slot = i % 2
                    let output = try videoTracks[slot] ?? addTrack(.video)
                    videoTracks[slot] = output
                    let actual = range.intersection(sourceRange)
                    guard !actual.isEmpty else { throw EditorError("“\(clip.name)” has no frames in this range.") }
                    // Keep recorded timing when the picture covers less of the clip than its sound,
                    // as in many camera files. Hold the nearest frame instead of stretching the picture.
                    let held = min(actual.duration, time(1 / max(media.fps, 1)))
                    let tolerance = time(0.001)
                    var at = start + time((actual.start - range.start).seconds / clip.speed)
                    if at - start < tolerance { at = start }
                    var length = min(time(actual.duration.seconds / clip.speed), end - at)
                    if end - (at + length) < tolerance { length = end - at }
                    if at > start {
                        try output.insertTimeRange(CMTimeRange(start: actual.start, duration: held), of: source, at: start)
                        output.scaleTimeRange(CMTimeRange(start: start, duration: held), toDuration: at - start)
                    }
                    try output.insertTimeRange(actual, of: source, at: at)
                    if actual.duration != length {
                        output.scaleTimeRange(CMTimeRange(start: at, duration: actual.duration), toDuration: length)
                    }
                    if at + length < end {
                        try output.insertTimeRange(CMTimeRange(start: actual.end - held, duration: held), of: source, at: at + length)
                        output.scaleTimeRange(CMTimeRange(start: at + length, duration: held), toDuration: end - at - length)
                    }
                    if tail > 0 {
                        // Use the outgoing handle where possible. Hold the last frame for an exhausted source.
                        let wanted = time(tail * clip.speed)
                        let available = sourceRange.end - actual.end
                        let handle: CMTimeRange
                        if available >= wanted {
                            handle = CMTimeRange(start: actual.end, duration: wanted)
                        } else {
                            let frame = min(actual.duration, time(1 / max(media.fps, 1)))
                            handle = CMTimeRange(start: actual.end - frame, duration: frame)
                        }
                        try output.insertTimeRange(handle, of: source, at: end)
                        output.scaleTimeRange(CMTimeRange(start: end, duration: handle.duration),
                                              toDuration: time(clip.timelineEnd + tail) - end)
                    }
                    layers.append(VisualLayer(clip: clip, source: .movie(output.trackID, transform), end: clip.timelineEnd + tail))
                }
                if !clip.muted, clip.volume > 0, media.hasAudio {
                    if sounds[media.id] == nil, let track = try await asset.loadTracks(withMediaType: .audio).first {
                        sounds[media.id] = (track, try await track.load(.timeRange))
                    }
                    guard let (source, sourceRange) = sounds[media.id] else {
                        throw EditorError("The audio track in “\(clip.name)” is unavailable.")
                    }
                    let actual = range.intersection(sourceRange)
                    if actual.isEmpty { continue }
                    if audioTrack == nil {
                        let track = try addTrack(.audio)
                        audioTrack = track
                        let params = AVMutableAudioMixInputParameters(track: track)
                        audioParameters = params
                        inputs.append(params)
                    }
                    if let track = audioTrack, let params = audioParameters {
                        let at = start + time((actual.start - range.start).seconds / clip.speed)
                        let length = min(time(actual.duration.seconds / clip.speed), end - at)
                        try track.insertTimeRange(actual, of: source, at: at)
                        if actual.duration != length {
                            track.scaleTimeRange(CMTimeRange(start: at, duration: actual.duration), toDuration: length)
                        }
                        envelope(params, clip: clip, at: at, duration: length)
                    }
                }
            }
        }
        let timelineEnd = time(project.totalDuration)
        // A timed source is needed for title-only frames, uncovered gaps and stills.
        var covered = 0.0
        for layer in layers.sorted(by: { $0.clip.timelineStart < $1.clip.timelineStart }) {
            if case .movie = layer.source, layer.clip.timelineStart <= covered + 0.00001 {
                covered = max(covered, layer.end)
            }
        }
        if time(covered) < timelineEnd {
            let file = try await BackgroundMovie.shared.url()
            let asset = AVURLAsset(url: file)
            guard let source = try await asset.loadTracks(withMediaType: .video).first else {
                throw EditorError("Cannot prepare the background.")
            }
            let track = try addTrack(.video)
            let range = try await source.load(.timeRange)
            try track.insertTimeRange(range, of: source, at: .zero)
            track.scaleTimeRange(CMTimeRange(start: .zero, duration: range.duration), toDuration: timelineEnd)
            backgroundID = track.trackID
        }

        let video = AVMutableVideoComposition()
        video.colorPrimaries = AVVideoColorPrimaries_ITU_R_709_2
        video.colorTransferFunction = AVVideoTransferFunction_ITU_R_709_2
        video.colorYCbCrMatrix = AVVideoYCbCrMatrix_ITU_R_709_2
        video.renderSize = renderSizeOverride ?? project.canvas.size
        video.frameDuration = CMTime(value: 1, timescale: Int32(project.fps.rawValue))
        video.customVideoCompositorClass = VideoCompositor.self
        video.instructions = instructions(project: project, layers: layers, backgroundID: backgroundID,
                                          window: window, burnCaptions: burnCaptions)
        let mix = AVMutableAudioMix()
        mix.inputParameters = inputs
        return BuiltTimeline(composition: composition, videoComposition: video, audioMix: mix)
    }

    /// The span of a picture track that has frames. A recorder that starts sound first writes an
    /// empty edit at the head of the picture track, and `timeRange` still starts at zero. Inserting
    /// that empty edit leaves the compositor without a frame, so hold the first real frame instead.
    static func pictureRange(_ range: CMTimeRange, segments: [AVAssetTrackSegment]) -> CMTimeRange {
        let filled = segments.filter { !$0.isEmpty }.map(\.timeMapping.target)
        guard let first = filled.map(\.start).min(), let last = filled.map(\.end).max() else { return range }
        let media = range.intersection(CMTimeRange(start: first, end: last))
        return media.isEmpty ? range : media
    }

    /// Sweep the edit events once. At a cut the outgoing frame and cue are removed before adding the next.
    static func instructions(project: ClipProject, layers: [VisualLayer], backgroundID: CMPersistentTrackID?,
                             window: Range<Double>? = nil, burnCaptions: Bool = true) -> [FrameInstruction] {
        let end = time(project.totalDuration).value
        var boundaries: Set<Int64> = [0, end]
        var layerStarts: [Int64: [VisualLayer]] = [:]
        var cueStarts: [Int64: [CaptionCue]] = [:]
        for layer in layers {
            let start = time(layer.clip.timelineStart).value
            layerStarts[start, default: []].append(layer)
            boundaries.insert(start)
            boundaries.insert(time(layer.end).value)
        }
        for cue in burnCaptions ? project.captions : [] {
            if let window, time(cue.startTime) >= time(window.upperBound)
                || time(cue.endTime) <= time(window.lowerBound) { continue }
            let start = time(cue.startTime).value
            cueStarts[start, default: []].append(cue)
            boundaries.insert(start)
            boundaries.insert(time(cue.endTime).value)
        }
        var active: [VisualLayer] = []
        var cues: [CaptionCue] = []
        let ticks = boundaries.sorted()
        return zip(ticks, ticks.dropFirst()).compactMap { start, stop in
            guard start >= 0, start < end, stop > start else { return nil }
            active += layerStarts[start] ?? []
            active.removeAll { time($0.end).value <= start }
            cues += cueStarts[start] ?? []
            cues.removeAll { time($0.endTime).value <= start }
            let range = CMTimeRange(start: CMTime(value: start, timescale: timescale),
                                    end: CMTime(value: min(stop, end), timescale: timescale))
            return FrameInstruction(range: range, layers: active, captions: cues, master: project.masterGrade, backgroundID: backgroundID)
        }
    }

    private static func envelope(_ params: AVMutableAudioMixInputParameters, clip: TimelineClip, at start: CMTime, duration: CMTime) {
        let volume = Float(max(0, min(1, clip.volume)))
        let fadeIn = min(clip.fadeIn, duration.seconds * 0.5)
        let fadeOut = min(clip.fadeOut, duration.seconds * 0.5)
        if fadeIn > 0 {
            params.setVolumeRamp(fromStartVolume: 0, toEndVolume: volume,
                                 timeRange: CMTimeRange(start: start, duration: time(fadeIn)))
        } else {
            params.setVolume(volume, at: start)
        }
        if fadeOut > 0 {
            params.setVolumeRamp(fromStartVolume: volume, toEndVolume: 0,
                                 timeRange: CMTimeRange(start: start + duration - time(fadeOut), duration: time(fadeOut)))
        }
    }
}
