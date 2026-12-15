import AppKit
import AVFoundation
import UniformTypeIdentifiers

extension EditorStore {
    // MARK: - CapCut Pro Smart AI Tools

    func removeDeadAirOnSelectedClip(thresholdDb: Double = -36.0, minSilence: Double = 0.55) {
        guard let clip = selectedClip, let url = resolveMediaURL(for: clip.mediaId) else {
            errorBanner = "Select a video or audio clip first to remove dead air."
            return
        }
        isProcessingTool = true
        errorBanner = nil
        statusBanner = "Analyzing waveform for dead-air pauses…"

        let clipSnapshot = clip
        Task {
            do {
                let ranges = try await SmartAutoTools.detectActiveRanges(
                    in: url,
                    sourceStart: clipSnapshot.sourceStart,
                    sourceEnd: clipSnapshot.sourceEnd,
                    thresholdDb: thresholdDb,
                    minSilenceDuration: minSilence
                )
                await MainActor.run {
                    self.isProcessingTool = false
                    guard ranges.count > 1 || (ranges.count == 1 && (ranges[0].1 - ranges[0].0) < clipSnapshot.sourceDuration - 0.4) else {
                        self.statusBanner = "No long dead-air pauses detected in \"\(clipSnapshot.name)\"."
                        return
                    }
                    guard self.project.clips.contains(clipSnapshot) else {
                        self.errorBanner = "The clip changed during analysis. Try again."
                        return
                    }
                    self.edit("Remove Silence") { project in
                    let length = ranges.reduce(0.0) { $0 + ($1.1 - $1.0) / clipSnapshot.speed }
                    project.shiftFollowing(clipSnapshot, by: length - clipSnapshot.timelineDuration)
                    project.clips.removeAll { $0.id == clipSnapshot.id }
                    var cursor = clipSnapshot.timelineStart
                    var lastId: UUID?
                    for (rStart, rEnd) in ranges {
                        var piece = clipSnapshot
                        piece.id = UUID()
                        piece.timelineStart = cursor
                        piece.sourceStart = rStart
                        piece.sourceEnd = rEnd
                        piece.transitionIn = .cut
                        project.clips.append(piece)
                        cursor += piece.timelineDuration
                        lastId = piece.id
                    }
                    // Shift only the clips that followed the original, before inserting pieces.
                    self.selectedClipId = lastId
                    }
                    self.statusBanner = "Removed dead air: tightened into \(ranges.count) punchy jump-cut clips."
                }
            } catch {
                await MainActor.run {
                    self.isProcessingTool = false
                    self.errorBanner = "Silence detection failed: \(error.localizedDescription)"
                }
            }
        }
    }

    func generateAutoCaptions(style: CaptionStyle = .viralPop, wordsPerCue: Int = 4) {
        let targetClip = selectedClip ?? project.clips.first(where: { $0.track == .audioVoice || $0.track == .videoMain })
        guard let clip = targetClip, let url = resolveMediaURL(for: clip.mediaId) else {
            errorBanner = "Add a video or VoiceShadows audio clip to the timeline first."
            return
        }
        isProcessingTool = true
        errorBanner = nil
        statusBanner = "Generating word-synced CapCut captions on-device…"

        Task {
            do {
                let cues = try await SmartAutoTools.generateAutoCaptions(
                    from: url,
                    timelineOffset: clip.timelineStart,
                    sourceStart: clip.sourceStart,
                    sourceEnd: clip.sourceEnd,
                    style: style,
                    wordsPerCue: wordsPerCue
                )
                await MainActor.run {
                    self.isProcessingTool = false
                    guard self.project.clips.contains(clip) else { return }
                    self.edit("Transcribe Clip") { project in
                    project.captions.append(contentsOf: cues)
                    project.captions.sort { $0.startTime < $1.startTime }
                    self.selectedCaptionId = cues.first?.id
                    }
                    self.statusBanner = "Generated \(cues.count) synced caption cues on Track T1."
                }
            } catch {
                await MainActor.run {
                    self.isProcessingTool = false
                    self.errorBanner = error.localizedDescription
                }
            }
        }
    }
}
