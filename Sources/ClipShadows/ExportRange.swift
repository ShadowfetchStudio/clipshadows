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

    func markSelectedClip() {
        guard let clip = selectedClip else { return }
        exportRange = clip.timelineStart..<clip.timelineEnd
    }

    func boundSelection() {
        guard let range = exportRange, range.upperBound > project.totalDuration else { return }
        exportRange = range.lowerBound < project.totalDuration ? range.lowerBound..<project.totalDuration : nil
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
