import AVFoundation
import Foundation

extension EditorStore {
    func installPlayerObserver() {
        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 30), queue: .main) { [weak self] time in
            MainActor.assumeIsolated {
                guard let self, self.isPlaying, time.seconds.isFinite else { return }
                self.playhead = max(0, min(time.seconds, self.project.totalDuration))
            }
        }
        playbackEnd = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime, object: nil, queue: .main
        ) { [weak self] note in
            let item = note.object as? AVPlayerItem
            MainActor.assumeIsolated {
                guard let self, item === self.player.currentItem else { return }
                self.isPlaying = false
                self.playhead = self.project.totalDuration
            }
        }
    }

    func pause() {
        player.pause()
        isPlaying = false
    }

    func togglePlay() {
        if isPlaying { pause(); return }
        guard player.currentItem != nil else { return }
        if playhead >= project.totalDuration - project.frameDuration / 2 { seek(to: 0) }
        player.play()
        isPlaying = true
    }

    func seek(to seconds: Double) {
        guard seconds.isFinite else { return }
        playhead = min(max(0, seconds), project.totalDuration)
        player.seek(to: CMTime(seconds: playhead, preferredTimescale: 60_000),
                    toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func stepFrame(delta: Int) {
        pause()
        seek(to: project.frame(playhead + Double(delta) * project.frameDuration))
    }

    func schedulePreviewRebuild() {
        guard previewEnabled else { return }
        rebuildTask?.cancel()
        previewGeneration += 1
        let generation = previewGeneration
        guard project.totalDuration > 0 else {
            pause()
            player.replaceCurrentItem(with: nil)
            isBuildingPreview = false
            return
        }
        isBuildingPreview = true
        rebuildTask = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(110)) } catch { return }
            await self?.rebuildPreview(generation: generation)
        }
    }

    private func rebuildPreview(generation: Int) async {
        defer { if generation == previewGeneration { isBuildingPreview = false } }
        let snapshot = project
        let full = snapshot.canvas.size
        let scale = min(1.0, CGFloat(previewWidth) / max(full.width, full.height))
        let size = CGSize(width: (full.width * scale / 2).rounded() * 2,
                          height: (full.height * scale / 2).rounded() * 2)
        do {
            let built = try await CompositionBuilder.build(project: snapshot, resolveURL: resolver(for: snapshot),
                                                           renderSizeOverride: size)
            guard generation == previewGeneration, !Task.isCancelled else { return }
            let item = AVPlayerItem(asset: built.composition)
            item.videoComposition = built.videoComposition
            item.audioMix = built.audioMix
            playerObservation = item.observe(\.status, options: [.new]) { [weak self] item, _ in
                guard item.status == .failed else { return }
                let detail = item.error?.localizedDescription ?? "Unable to play this timeline."
                Task { @MainActor in
                    guard let self, self.previewGeneration == generation else { return }
                    self.pause()
                    self.errorBanner = "Preview failed. \(detail)"
                }
            }
            let resumeTime = playhead
            player.replaceCurrentItem(with: item)
            let time = CMTime(seconds: min(resumeTime, built.composition.duration.seconds), preferredTimescale: 60_000)
            let completed = await player.seek(to: time, toleranceBefore: .zero, toleranceAfter: .zero)
            guard generation == previewGeneration, !Task.isCancelled else { return }
            if completed, isPlaying { player.play() }
        } catch {
            guard generation == previewGeneration, !Task.isCancelled else { return }
            pause()
            player.replaceCurrentItem(with: nil)
            errorBanner = "Preview unavailable. \(error.localizedDescription)"
        }
    }
}
