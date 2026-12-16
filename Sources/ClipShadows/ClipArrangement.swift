import Foundation

extension ClipProject {
    static let maximumDuration = 31 * 24 * 3600.0

    func neighbor(of clip: TimelineClip, forward: Bool) -> TimelineClip? {
        let candidates = clips.lazy.filter { $0.track == clip.track && $0.id != clip.id }
        if forward {
            return candidates.filter { $0.timelineStart > clip.timelineStart }.min { $0.timelineStart < $1.timelineStart }
        }
        return candidates.filter { $0.timelineStart < clip.timelineStart }.max { $0.timelineStart < $1.timelineStart }
    }

    /// The earliest and latest start on each track. A clip can move earlier when it starts after
    /// the earliest and later when it starts before the latest, as `neighbor(of:)` would find,
    /// without scanning the timeline once per clip.
    static func startBounds(of clips: [TimelineClip]) -> [TrackKind: ClosedRange<Double>] {
        var bounds: [TrackKind: ClosedRange<Double>] = [:]
        for clip in clips {
            let start = clip.timelineStart
            bounds[clip.track] = bounds[clip.track].map { min($0.lowerBound, start)...max($0.upperBound, start) } ?? start...start
        }
        return bounds
    }

    /// Exchange adjacent shots while preserving their combined span, including the gap.
    mutating func swapPositions(_ first: TimelineClip, _ second: TimelineClip) {
        let (left, right) = first.timelineStart < second.timelineStart ? (first, second) : (second, first)
        guard left.track == right.track, neighbor(of: left, forward: true)?.id == right.id,
              let i = clipIndex(left.id), let j = clipIndex(right.id) else { return }
        clips[i].timelineStart = right.timelineEnd - left.timelineDuration
        clips[j].timelineStart = left.timelineStart
        remapCaptions(from: left, to: [clips[i]])
        remapCaptions(from: right, to: [clips[j]])
    }

    func availableAudioTrack(for clip: TimelineClip) -> TrackKind? {
        [TrackKind.audioVoice, .audioMusic].first { lane in
            !clips.contains {
                $0.track == lane && $0.timelineStart < clip.timelineEnd - 0.000001 && $0.timelineEnd > clip.timelineStart + 0.000001
            }
        }
    }
}

extension EditorStore {
    func setPhotoDuration(_ id: UUID, seconds: Double) {
        guard seconds.isFinite, seconds > 0, let index = project.clipIndex(id) else { return }
        var clip = project.clips[index]
        guard project.mediaPool.contains(where: { $0.id == clip.mediaId && $0.kind == .image }) else { return }
        let last = project.clips.lazy.filter { $0.track == clip.track }.map(\.timelineEnd).max() ?? clip.timelineEnd
        let duration = max(project.frameDuration, project.frame(seconds))
        guard duration <= ClipProject.maximumDuration - last + clip.timelineDuration else {
            errorBanner = "This duration would exceed the project limit of 31 days."
            return
        }
        clip.sourceEnd = clip.sourceStart + duration * clip.speed
        edit("Change Photo Duration", merge: "duration-\(id)") { $0.updateClip(clip) }
    }

    func canReorder(forward: Bool) -> Bool {
        guard let selectedClip else { return false }
        return project.neighbor(of: selectedClip, forward: forward) != nil
    }

    func reorderSelected(forward: Bool) {
        guard let clip = selectedClip, let neighbor = project.neighbor(of: clip, forward: forward) else { return }
        let offset = playhead >= clip.timelineStart && playhead < clip.timelineEnd ? playhead - clip.timelineStart : 0
        pause()
        edit(forward ? "Move Clip Later" : "Move Clip Earlier") { $0.swapPositions(clip, neighbor) }
        if let selectedClip { seek(to: selectedClip.timelineStart + offset) }
    }

    var canDetachAudio: Bool { selectedClip?.track.isVideo == true && selectedClip?.muted == false && selectedHasAudio }

    func detachAudio() {
        guard canDetachAudio, let clip = selectedClip, let index = project.clipIndex(clip.id) else { return }
        guard let lane = project.availableAudioTrack(for: clip) else {
            errorBanner = "Both audio tracks are occupied here. Make space on Voice or Music before detaching."
            return
        }
        var audio = TimelineClip(id: UUID(), mediaId: clip.mediaId, name: clip.name, track: lane,
                                 timelineStart: clip.timelineStart, sourceStart: clip.sourceStart, sourceEnd: clip.sourceEnd)
        audio.speed = clip.speed
        audio.volume = clip.volume
        audio.fadeIn = clip.fadeIn
        audio.fadeOut = clip.fadeOut
        edit("Detach Audio") { draft in
            draft.clips[index].muted = true
            draft.clips.append(audio)
            for i in draft.captions.indices where draft.captions[i].linkedClipID == clip.id {
                draft.captions[i].linkedClipID = audio.id
            }
            selectClip(audio.id)
        }
        page = .edit
        statusBanner = "Audio moved to \(lane.title). The video is muted."
    }
}
