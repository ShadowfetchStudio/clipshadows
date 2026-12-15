import Foundation

extension EditorStore {
    var selectedHasAudio: Bool {
        guard let selectedClip else { return false }
        return media(for: selectedClip.mediaId)?.hasAudio == true
    }

    func removeDeadAirOnSelectedClip(thresholdDb: Double = -36, minSilence: Double = 0.55) {
        guard !isProcessingTool, let clip = selectedClip, selectedHasAudio,
              let url = resolveMediaURL(for: clip.mediaId) else {
            errorBanner = "Select a clip with sound to find pauses."
            return
        }
        beginTool("Finding pauses…") {
            let analysis = try await AudioAnalysis.scan(url, start: clip.sourceStart, end: clip.sourceEnd,
                                                        threshold: thresholdDb, minimumPause: minSilence)
            try Task.checkCancellation()
            guard self.project.clips.contains(clip) else { throw EditorError("The clip changed. Analyze it again.") }
            let review = SilenceReview(clip: clip, ranges: analysis.ranges)
            if review.removed >= self.project.frameDuration, !review.ranges.isEmpty {
                self.silenceReview = review
            } else {
                self.statusBanner = "No long pauses found in \(clip.name)"
            }
        }
    }

    func applySilenceReview(_ review: SilenceReview) {
        silenceReview = nil
        let clip = review.clip
        guard let index = project.clips.firstIndex(of: clip), !review.ranges.isEmpty else {
            errorBanner = "The clip changed. Analyze it again."
            return
        }
        edit("Remove Silence") { project in
            project.shiftFollowing(clip, by: -review.removed)
            var cursor = clip.timelineStart
            var pieces: [TimelineClip] = []
            for (i, span) in review.ranges.enumerated() {
                var piece = clip
                piece.id = UUID()
                piece.timelineStart = cursor
                piece.sourceStart = span.start
                piece.sourceEnd = span.end
                if clip.endTransform != nil {
                    piece.transform = clip.transform(at: clip.timelineStart + (span.start - clip.sourceStart) / clip.speed)
                    piece.endTransform = clip.transform(at: clip.timelineStart + (span.end - clip.sourceStart) / clip.speed)
                }
                if i > 0 { piece.transitionIn = .cut; piece.fadeIn = 0 }
                if i < review.ranges.count - 1 { piece.fadeOut = 0 }
                pieces.append(piece)
                cursor += piece.timelineDuration
            }
            project.remapCaptions(from: clip, to: pieces)
            project.clips.replaceSubrange(index...index, with: pieces)
            selectClip(pieces.first?.id)
        }
        statusBanner = String(format: "Removed %.2f seconds of silence", review.removed)
    }

    func beginTool(_ label: String, operation: @escaping @MainActor () async throws -> Void) {
        guard !isProcessingTool else { return }
        errorBanner = nil
        toolStatus = label
        isProcessingTool = true
        toolTask = Task {
            defer { isProcessingTool = false; toolTask = nil; toolStatus = "" }
            do { try await operation() }
            catch is CancellationError { statusBanner = "Cancelled" }
            catch {
                errorBanner = error.localizedDescription
                errorRecovery = (error as? EditorError)?.recovery
            }
        }
    }

    func generateAutoCaptions(style: CaptionStyle = .cleanBox, wordsPerCue: Int = 4, locale: String = "en-US") {
        guard let clip = transcriptionClip, let url = resolveMediaURL(for: clip.mediaId) else {
            errorBanner = "Select a clip with sound to transcribe."
            return
        }
        beginTool("Transcribing on this Mac…") {
            let cues = try await SmartAutoTools.generateAutoCaptions(from: url, clip: clip, locale: locale,
                                                                     style: style, wordsPerCue: wordsPerCue)
            try Task.checkCancellation()
            guard self.project.clips.contains(clip) else { throw EditorError("The clip changed. Transcribe it again.") }
            guard !cues.isEmpty else { throw EditorError("No speech was detected.") }
            self.edit("Transcribe Clip") { project in
                project.captions.removeAll { $0.linkedClipID == clip.id }
                project.captions += cues
                project.captions.sort { $0.startTime < $1.startTime }
                self.selectCaption(cues.first?.id)
            }
            self.statusBanner = "Added \(cues.count) captions"
        }
    }
}
