import Foundation

extension EditorStore {
    /// Marks are a transient export selection. They do not modify the edit or its undo history.
    func markIn() {
        let end = project.totalDuration
        guard end > 0 else { return }
        let start = min(max(0, end - project.frameDuration), project.frame(playhead))
        let previous = exportRange?.upperBound ?? end
        exportRange = start..<(previous > start ? previous : end)
    }

    func markOut() {
        guard project.totalDuration > 0 else { return }
        let end = min(project.totalDuration, max(project.frameDuration, project.frame(playhead)))
        let previous = exportRange?.lowerBound ?? 0
        exportRange = (previous < end ? previous : 0)..<end
    }

    /// X marks the clip under the playhead, chosen as Split chooses it. Only when the playhead
    /// is over no clip, as at the very end, does it use the selected clip.
    var clipRangeTarget: TimelineClip? {
        guard page != .captions else { return nil }
        return project.clipUnderPlayhead(at: playhead, selected: selectedClipId) ?? selectedClip
    }

    func markClip() {
        guard let clip = clipRangeTarget else { return }
        // Highlight the clip that was marked, as Split highlights the clip it creates.
        if clip.id != selectedClipId { selectClip(clip.id) }
        // A retimed clip can end between frames. Mark whole project frames.
        exportRange = ExportRange.snap(clip.timelineStart..<clip.timelineEnd, fps: project.fps.rawValue,
                                       duration: project.totalDuration)
    }

    func boundSelection() {
        guard let range = exportRange, range.upperBound > project.totalDuration else { return }
        adjustMarks(range.lowerBound < project.totalDuration ? range.lowerBound..<project.totalDuration : nil)
    }
}

extension ClipProject {
    /// Subtitles use the selected movie's time origin. Burned-in cues stay on the source timeline.
    func captions(in range: Range<Double>?) -> [CaptionCue] {
        guard let range else { return captions }
        return captions.compactMap { cue in
            let start = max(cue.startTime, range.lowerBound)
            let end = min(cue.endTime, range.upperBound)
            guard end > start else { return nil }
            var copy = cue
            copy.startTime = start - range.lowerBound
            copy.endTime = end - range.lowerBound
            return copy
        }
    }
}

/// Use the same frame boundaries for the export sheet, movie and accompanying subtitles.
struct ExportWindow {
    let range: Range<Double>?
    let duration: Double
    private let fps: FrameRatePreset
    let frameCount: Int
    let hasAudio: Bool
    let hasCaptions: Bool

    init(project: ClipProject, range marked: Range<Double>?, fps: FrameRatePreset) {
        self.fps = fps
        let end = project.totalDuration
        range = marked.flatMap { ExportRange.snap($0, fps: fps.rawValue, duration: end) }
        let window = range ?? 0..<end
        duration = window.upperBound - window.lowerBound
        // A partial last frame counts once. Ignore subtraction noise at frame boundaries.
        frameCount = max(0, Int(ceil(duration * Double(fps.rawValue) - 1e-8)))
        let audible = Set(project.mediaPool.filter(\.hasAudio).map(\.id))
        hasAudio = project.clips.contains { clip in
            !clip.muted && clip.volume > 0 && audible.contains(clip.mediaId)
                && clip.timelineStart < window.upperBound && clip.timelineEnd > window.lowerBound
        }
        hasCaptions = project.captions.contains {
            $0.startTime < window.upperBound && $0.endTime > window.lowerBound
        }
    }
    func estimatedBytes(codec: ExportCodecPreset, canvas: CanvasPreset, batch: Bool) -> Int64 {
        func bytes(_ format: ExportCodecPreset, _ size: CanvasPreset) -> Int64 {
            ExportFailure.estimatedBytes(codec: format, canvas: size, fps: fps, seconds: duration)
        }
        return batch ? bytes(.hevc, .uhd4K16x9) + bytes(.h264, .socialVertical9x16) : bytes(codec, canvas)
    }
}

enum ExportRange {
    /// Snap a marked range to whole frames of the export rate so a movie never begins or ends
    /// partway through a frame. Keeps at least one frame and stays inside the timeline. A
    /// timeline that itself ends mid-frame keeps that end, as a whole-project export does.
    static func snap(_ range: Range<Double>, fps: Int, duration: Double) -> Range<Double>? {
        guard fps > 0, duration > 0, duration.isFinite, range.lowerBound.isFinite, range.upperBound.isFinite,
              range.lowerBound < duration, range.upperBound > 0, !range.isEmpty else { return nil }
        let rate = Double(fps)
        let first = (max(0, range.lowerBound) * rate).rounded()
        let last = max(first + 1, (min(duration, range.upperBound) * rate).rounded())
        let upper = min(last / rate, duration)
        let lower = first / rate >= upper ? max(0, upper - 1 / rate) : first / rate
        return lower < upper ? lower ..< upper : nil
    }
}
