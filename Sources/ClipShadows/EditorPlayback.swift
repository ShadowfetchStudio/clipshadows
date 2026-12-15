import AVFoundation
import Foundation

/// Keep both registrations alive exactly as long as the editor that installed them.
final class PlaybackObservers {
    let player: AVPlayer
    weak var seekingItem: AVPlayerItem?
    var clock: Any?
    var end: NSObjectProtocol?

    init(player: AVPlayer) { self.player = player }

    deinit {
        if let clock { player.removeTimeObserver(clock) }
        if let end { NotificationCenter.default.removeObserver(end) }
    }
}

extension EditorStore {
    var canPlayPreview: Bool {
        guard hasTimeline else { return false }
        guard previewEnabled else { return true }
        guard let item = player.currentItem else { return false }
        return item.status != .failed
    }

    private func installPlayerObserver() {
        let observers = PlaybackObservers(player: player)
        observers.clock = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 30), queue: .main) { [weak self] time in
            MainActor.assumeIsolated {
                // Replacement briefly publishes time zero before the saved position is restored.
                guard let self, self.isPlaying, self.reverseTask == nil,
                      self.playbackObservers?.seekingItem == nil, time.seconds.isFinite else { return }
                self.playhead = max(0, min(time.seconds, self.project.totalDuration))
                if self.shuttleRate < 0, time.seconds <= 0.0001 { self.pause() }
            }
        }
        observers.end = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime, object: nil, queue: .main
        ) { [weak self] note in
            let item = note.object as? AVPlayerItem
            MainActor.assumeIsolated {
                guard let self, let item, item === self.player.currentItem, self.isPlaying else { return }
                let boundary = self.shuttleRate < 0 ? 0 : self.project.totalDuration
                self.pause()
                self.playhead = boundary
            }
        }
        playbackObservers = observers
    }

    func pause() {
        reverseTask?.cancel()
        reverseTask = nil
        playbackObservers?.player.pause()
        isPlaying = false
        shuttleRate = 0
    }

    func togglePlay() {
        if isPlaying { pause(); return }
        guard canPlayPreview else { return }
        if playhead >= project.totalDuration - project.frameDuration / 2 { seek(to: 0) }
        play(rate: 1)
    }

    /// The next J/K/L speed. Each press in the same direction doubles the speed up to 8×,
    /// and a press in the other direction starts again at 1×.
    nonisolated static func shuttle(from rate: Double, forward: Bool) -> Double {
        if forward { return rate > 0 ? min(rate * 2, 8) : 1 }
        return rate < 0 ? max(rate * 2, -8) : -1
    }

    /// L plays forward and J backward, faster with each press. K stops.
    func shuttle(forward: Bool) {
        guard canPlayPreview else { return }
        let rate = Self.shuttle(from: shuttleRate, forward: forward)
        if rate > 0, playhead >= project.totalDuration - project.frameDuration / 2 { seek(to: 0) }
        if rate < 0, playhead <= 0 { return }
        play(rate: rate)
    }

    private func play(rate: Double) {
        reverseTask?.cancel()
        reverseTask = nil
        shuttleRate = rate
        isPlaying = true
        guard previewEnabled, let item = player.currentItem else { return }
        if rate > 0 || (rate == -1 ? item.canPlayReverse : item.canPlayFastReverse) {
            player.rate = Float(rate)
            return
        }
        // Without reverse decoding, step backward through whole frames at the requested speed.
        player.pause()
        let step = project.frameDuration
        reverseTask = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(step)) } catch { return }
                guard !Task.isCancelled, let self, self.isPlaying, self.shuttleRate < 0 else { return }
                guard self.canPlayPreview else { self.pause(); return }
                let next = self.project.frame(self.playhead + step * self.shuttleRate)
                self.seek(to: next)
                if next <= 0 { self.pause(); return }
            }
        }
    }

    func seek(to seconds: Double) {
        guard seconds.isFinite else { return }
        playhead = min(max(0, seconds), project.totalDuration)
        playbackObservers?.player.seek(to: CMTime(seconds: playhead, preferredTimescale: 60_000),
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
            playbackObservers?.player.replaceCurrentItem(with: nil)
            isBuildingPreview = false
            return
        }
        if playbackObservers == nil { installPlayerObserver() }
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
            // Stop the old decoder and any frame stepping while seeking the new item.
            // Retain the requested speed so a rebuild never changes direction.
            reverseTask?.cancel()
            reverseTask = nil
            playbackObservers?.seekingItem = item
            defer {
                if playbackObservers?.seekingItem === item { playbackObservers?.seekingItem = nil }
            }
            player.pause()
            player.replaceCurrentItem(with: item)
            let time = CMTime(seconds: min(resumeTime, built.composition.duration.seconds), preferredTimescale: 60_000)
            let completed = await player.seek(to: time, toleranceBefore: .zero, toleranceAfter: .zero)
            guard generation == previewGeneration, !Task.isCancelled else { return }
            guard isPlaying else { return }
            guard completed, canPlayPreview else { pause(); return }
            play(rate: shuttleRate)
        } catch {
            guard generation == previewGeneration, !Task.isCancelled else { return }
            pause()
            player.replaceCurrentItem(with: nil)
            errorBanner = "Preview unavailable. \(error.localizedDescription)"
        }
    }
}
