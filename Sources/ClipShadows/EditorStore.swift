import AppKit
import AVFoundation
import Foundation
import UniformTypeIdentifiers

@MainActor
final class EditorStore: ObservableObject {
    @Published var project: ClipProject = ClipProject()
    @Published var selectedClipId: UUID?
    @Published var selectedCaptionId: UUID?
    @Published var playhead: Double = 0.0
    @Published var isPlaying: Bool = false
    @Published var timelineZoom: Double = 42.0 // pixels per second

    @Published var isBuildingPreview: Bool = false
    @Published var isProcessingTool: Bool = false
    @Published var isExporting: Bool = false
    @Published var exportProgress: Double = 0.0
    @Published var exportStatus: String = ""
    @Published var statusBanner: String?
    @Published var errorBanner: String?

    let player = AVPlayer()
    private var timeObserver: Any?
    private var rebuildTask: Task<Void, Never>?

    let projectRoot: URL
    let dataRoot: URL
    let mediaDir: URL
    let exportsDir: URL
    private let projectFileURL: URL

    init() {
        let root = Self.resolveProjectRoot()
        self.projectRoot = root
        self.dataRoot = root.appendingPathComponent("ClipData", isDirectory: true)
        self.mediaDir = dataRoot.appendingPathComponent("media", isDirectory: true)
        self.exportsDir = dataRoot.appendingPathComponent("exports", isDirectory: true)
        self.projectFileURL = dataRoot.appendingPathComponent("project.json")

        let fm = FileManager.default
        try? fm.createDirectory(at: mediaDir, withIntermediateDirectories: true)
        try? fm.createDirectory(at: exportsDir, withIntermediateDirectories: true)

        loadProject()
        installPlayerObserver()
        schedulePreviewRebuild()
    }

    static func resolveProjectRoot() -> URL {
        return ProjectLocation.root()
    }

    func resolveMediaURL(for mediaId: UUID) -> URL? {
        guard let asset = project.mediaPool.first(where: { $0.id == mediaId }) else { return nil }
        return ProjectLocation.mediaURL(asset.relativePath, in: mediaDir)
    }

    var selectedClip: TimelineClip? {
        get { project.clips.first(where: { $0.id == selectedClipId }) }
        set {
            guard let newValue, let idx = project.clips.firstIndex(where: { $0.id == newValue.id }) else { return }
            project.clips[idx] = newValue
            saveProject()
            schedulePreviewRebuild()
        }
    }

    var selectedCaption: CaptionCue? {
        get { project.captions.first(where: { $0.id == selectedCaptionId }) }
        set {
            guard let newValue, let idx = project.captions.firstIndex(where: { $0.id == newValue.id }) else { return }
            project.captions[idx] = newValue
            saveProject()
            schedulePreviewRebuild()
        }
    }

    // MARK: - Playback & Transport

    private func installPlayerObserver() {
        let interval = CMTime(seconds: 1.0 / 30.0, preferredTimescale: 600)
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            Task { @MainActor in
                guard let self else { return }
                let sec = time.seconds
                if sec.isFinite {
                    self.playhead = sec
                }
                if self.isPlaying, self.player.rate == 0 {
                    self.isPlaying = false
                }
            }
        }
    }

    func togglePlay() {
        if isPlaying {
            player.pause()
            isPlaying = false
        } else {
            if playhead >= max(0.1, project.totalDuration - 0.05) {
                seek(to: 0)
            }
            player.play()
            isPlaying = true
        }
    }

    func seek(to seconds: Double) {
        let clamped = max(0, min(max(project.totalDuration, 0), seconds))
        playhead = clamped
        let cm = CMTime(seconds: clamped, preferredTimescale: 600)
        player.seek(to: cm, toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func stepFrame(delta: Int) {
        let step = Double(delta) / Double(project.fps.rawValue)
        seek(to: playhead + step)
    }

    // MARK: - Media Import (Video / Audio / VoiceShadows WAV / MP3)

    func presentImportMediaPanel() {
        let panel = NSOpenPanel()
        panel.title = "Import 4K Video, Audio, or VoiceShadows Track"
        panel.message = "Select MP4, MOV, ProRes, WAV, MP3, or M4A files to add to your ClipShadows Media Pool."
        panel.allowedContentTypes = [.movie, .mpeg4Movie, .quickTimeMovie, .audio, .wav, .mp3, .mpeg4Audio]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        if panel.runModal() == .OK {
            for url in panel.urls {
                importMedia(from: url, autoAddToTimeline: true)
            }
        }
    }

    func importMedia(from sourceURL: URL, autoAddToTimeline: Bool = true) {
        errorBanner = nil
        let didAccess = sourceURL.startAccessingSecurityScopedResource()
        let baseName = sourceURL.deletingPathExtension().lastPathComponent
        let ext = sourceURL.pathExtension.lowercased()
        let destName = "\(UUID().uuidString.prefix(8).lowercased())-\(sourceURL.lastPathComponent)"
        let destURL = mediaDir.appendingPathComponent(destName)

        do {
            try FileManager.default.copyItem(at: sourceURL, to: destURL)
        } catch {
            if didAccess { sourceURL.stopAccessingSecurityScopedResource() }
            errorBanner = "Could not import \(sourceURL.lastPathComponent): \(error.localizedDescription)"
            return
        }
        if didAccess { sourceURL.stopAccessingSecurityScopedResource() }

        Task {
            let avAsset = AVURLAsset(url: destURL)
            let dur = (try? await avAsset.load(.duration).seconds) ?? 0
            let videoTrack = try? await avAsset.loadTracks(withMediaType: .video).first
            let audioTrack = try? await avAsset.loadTracks(withMediaType: .audio).first

            var w = 0, h = 0
            var fps = 30.0
            if let vt = videoTrack {
                let nat = (try? await vt.load(.naturalSize)) ?? .zero
                let tx = (try? await vt.load(.preferredTransform)) ?? .identity
                let transformed = nat.applying(tx)
                w = Int(abs(transformed.width).rounded())
                h = Int(abs(transformed.height).rounded())
                let fr = (try? await vt.load(.nominalFrameRate)) ?? 30
                fps = Double(fr > 0 ? fr : 30)
            }

            let kind: MediaKind = (videoTrack != nil) ? .video : (["png", "jpg", "jpeg", "heic"].contains(ext) ? .image : .audio)
            let media = MediaAsset(
                id: UUID(),
                name: baseName,
                relativePath: destName,
                kind: kind,
                duration: max(0.5, dur),
                width: w,
                height: h,
                fps: fps,
                hasAudio: audioTrack != nil,
                addedAt: Date()
            )

            await MainActor.run {
                self.project.mediaPool.insert(media, at: 0)
                if autoAddToTimeline {
                    self.appendToTimeline(media: media)
                } else {
                    self.saveProject()
                }
                self.statusBanner = "Imported \"\(baseName)\" (\(media.resolutionLabel), \(String(format: "%.1fs", media.duration)))."
            }
        }
    }

    func appendToTimeline(media: MediaAsset, trackOverride: TrackKind? = nil) {
        let track: TrackKind = trackOverride ?? (media.kind == .video ? .videoMain : .audioVoice)
        let existingEnd = project.clips.filter { $0.track == track }.map(\.timelineEnd).max() ?? 0
        let clip = TimelineClip(
            id: UUID(),
            mediaId: media.id,
            name: media.name,
            track: track,
            timelineStart: existingEnd,
            sourceStart: 0,
            sourceEnd: media.duration
        )
        project.clips.append(clip)
        selectedClipId = clip.id
        saveProject()
        schedulePreviewRebuild()
    }

    // MARK: - NLE Timeline Operations (Split, Ripple Delete, Trim, Retime)

    func splitSelectedOrPlayhead() {
        let target: TimelineClip? = {
            if let sel = selectedClip, playhead > sel.timelineStart + 0.08, playhead < sel.timelineEnd - 0.08 {
                return sel
            }
            return project.clips.first { $0.track == .videoMain && playhead > $0.timelineStart + 0.08 && playhead < $0.timelineEnd - 0.08 }
        }()
        guard let clip = target, let idx = project.clips.firstIndex(where: { $0.id == clip.id }) else {
            statusBanner = "Move the playhead inside a clip to split (⌘B)."
            return
        }

        let offsetTimeline = playhead - clip.timelineStart
        let splitSource = clip.sourceStart + offsetTimeline * clip.speed

        var left = clip
        left.sourceEnd = splitSource

        var right = clip
        right.id = UUID()
        right.timelineStart = playhead
        right.sourceStart = splitSource
        right.transitionIn = .cut

        project.clips[idx] = left
        project.clips.insert(right, at: idx + 1)
        selectedClipId = right.id
        saveProject()
        schedulePreviewRebuild()
        statusBanner = "Split \"\(clip.name)\" at \(TimecodeFormatter.format(playhead, fps: project.fps.rawValue))."
    }

    func deleteSelectedClip(ripple: Bool = true) {
        guard let clip = selectedClip else { return }
        let track = clip.track
        let removedDuration = clip.timelineDuration
        let removedStart = clip.timelineStart

        project.clips.removeAll { $0.id == clip.id }
        if ripple && track == .videoMain {
            for i in project.clips.indices where project.clips[i].track == .videoMain && project.clips[i].timelineStart > removedStart {
                project.clips[i].timelineStart = max(0, project.clips[i].timelineStart - removedDuration)
            }
        }
        selectedClipId = project.clips.first?.id
        saveProject()
        schedulePreviewRebuild()
    }

    func duplicateSelectedClip() {
        guard let clip = selectedClip else { return }
        let trackEnd = project.clips.filter { $0.track == clip.track }.map(\.timelineEnd).max() ?? 0
        var copy = clip
        copy.id = UUID()
        copy.timelineStart = trackEnd
        project.clips.append(copy)
        selectedClipId = copy.id
        saveProject()
        schedulePreviewRebuild()
    }

    func repackVideoTrack() {
        let v1 = project.clips.filter { $0.track == .videoMain }.sorted { $0.timelineStart < $1.timelineStart }
        var cursor = 0.0
        for clip in v1 {
            if let idx = project.clips.firstIndex(where: { $0.id == clip.id }) {
                project.clips[idx].timelineStart = cursor
                cursor += project.clips[idx].timelineDuration
            }
        }
        saveProject()
        schedulePreviewRebuild()
    }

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
                    self.project.clips.removeAll { $0.id == clipSnapshot.id }
                    var cursor = clipSnapshot.timelineStart
                    var lastId: UUID?
                    for (rStart, rEnd) in ranges {
                        var piece = clipSnapshot
                        piece.id = UUID()
                        piece.timelineStart = cursor
                        piece.sourceStart = rStart
                        piece.sourceEnd = rEnd
                        piece.transitionIn = .cut
                        self.project.clips.append(piece)
                        cursor += piece.timelineDuration
                        lastId = piece.id
                    }
                    if clipSnapshot.track == .videoMain {
                        self.repackVideoTrack()
                    }
                    self.selectedClipId = lastId
                    self.saveProject()
                    self.schedulePreviewRebuild()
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
                    self.project.captions.append(contentsOf: cues)
                    self.project.captions.sort { $0.startTime < $1.startTime }
                    self.selectedCaptionId = cues.first?.id
                    self.saveProject()
                    self.schedulePreviewRebuild()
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

    func addManualCaption(text: String = "CLIPSHADOWS 4K", style: CaptionStyle = .viralPop) {
        let cue = CaptionCue(
            id: UUID(),
            text: text,
            startTime: playhead,
            endTime: playhead + 3.0,
            style: style
        )
        project.captions.append(cue)
        project.captions.sort { $0.startTime < $1.startTime }
        selectedCaptionId = cue.id
        saveProject()
        schedulePreviewRebuild()
    }

    func applyStyleToAllCaptions(_ style: CaptionStyle) {
        for i in project.captions.indices {
            project.captions[i].style = style
        }
        saveProject()
        schedulePreviewRebuild()
    }

    func deleteCaption(_ cue: CaptionCue) {
        project.captions.removeAll { $0.id == cue.id }
        if selectedCaptionId == cue.id { selectedCaptionId = project.captions.first?.id }
        saveProject()
        schedulePreviewRebuild()
    }

    // MARK: - Live Metal Preview Composition Rebuild

    func schedulePreviewRebuild() {
        rebuildTask?.cancel()
        rebuildTask = Task {
            try? await Task.sleep(for: .milliseconds(90))
            guard !Task.isCancelled else { return }
            await rebuildPreviewNow()
        }
    }

    func rebuildPreviewNow() async {
        guard !project.clips.isEmpty else {
            player.replaceCurrentItem(with: nil)
            return
        }
        isBuildingPreview = true
        let proj = project
        let mediaDirURL = mediaDir
        let resolver: @Sendable (UUID) -> URL? = { id in
            guard let asset = proj.mediaPool.first(where: { $0.id == id }) else { return nil }
            return ProjectLocation.mediaURL(asset.relativePath, in: mediaDirURL)
        }
        // Keep live preview responsive at max 1080p height while preserving exact canvas aspect ratio
        let fullSize = proj.canvas.size
        let previewScale = min(1.0, 1080.0 / max(fullSize.height, 1))
        let previewSize = CGSize(
            width: (fullSize.width * previewScale / 2).rounded() * 2,
            height: (fullSize.height * previewScale / 2).rounded() * 2
        )

        do {
            let built = try await CompositionBuilder.build(project: proj, resolveURL: resolver, renderSizeOverride: previewSize)
            let item = AVPlayerItem(asset: built.composition)
            item.videoComposition = built.videoComposition
            item.audioMix = built.audioMix
            let resumeTime = playhead
            let wasPlaying = isPlaying
            player.replaceCurrentItem(with: item)
            let cm = CMTime(seconds: min(resumeTime, max(0, built.composition.duration.seconds)), preferredTimescale: 600)
            await player.seek(to: cm, toleranceBefore: .zero, toleranceAfter: .zero)
            if wasPlaying { player.play() }
        } catch {
            errorBanner = "Preview build error: \(error.localizedDescription)"
        }
        isBuildingPreview = false
    }

    // MARK: - 4K & Social Hardware Export

    func exportMovie(codec: ExportCodecPreset, canvas: CanvasPreset, fps: FrameRatePreset) {
        guard !project.clips.isEmpty else {
            errorBanner = "Add at least one clip to the timeline before exporting."
            return
        }
        let panel = NSSavePanel()
        panel.title = "Export \(canvas.shortLabel) (\(codec.rawValue))"
        panel.nameFieldStringValue = "\(ProjectLocation.filename(project.name))_\(canvas.shortLabel.replacingOccurrences(of: " ", with: "_")).\(codec.fileExtension)"
        panel.allowedContentTypes = codec == .proRes422HQ ? [.quickTimeMovie] : [.mpeg4Movie]
        guard panel.runModal() == .OK, let dest = panel.url else { return }

        runExport(to: dest, codec: codec, canvas: canvas, fps: fps)
    }

    func batchExportYouTubeAndSocial(fps: FrameRatePreset) {
        guard !project.clips.isEmpty else {
            errorBanner = "Add at least one clip to the timeline before batch exporting."
            return
        }
        let panel = NSOpenPanel()
        panel.title = "Choose Folder for Multi-Platform Batch Export"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let folder = panel.url else { return }

        let safeBase = ProjectLocation.filename(project.name)
        let jobs: [(String, CanvasPreset, ExportCodecPreset)] = [
            ("\(safeBase)_YouTube_4K_16x9.mp4", .uhd4K16x9, .hevc),
            ("\(safeBase)_TikTok_Reels_Shorts_9x16.mp4", .socialVertical9x16, .h264)
        ]

        isExporting = true
        exportProgress = 0.02
        exportStatus = "Starting Multi-Platform Batch Export (4K 16:9 + 9:16 Social)…"
        errorBanner = nil

        let proj = project
        let mediaDirURL = mediaDir
        let resolver: @Sendable (UUID) -> URL? = { id in
            guard let asset = proj.mediaPool.first(where: { $0.id == id }) else { return nil }
            return ProjectLocation.mediaURL(asset.relativePath, in: mediaDirURL)
        }

        Task.detached(priority: .userInitiated) {
            do {
                for (index, job) in jobs.enumerated() {
                    let dest = folder.appendingPathComponent(job.0)
                    let baseOffset = Double(index) / Double(jobs.count)
                    let span = 1.0 / Double(jobs.count)
                    try await HardwareExporter.export(
                        project: proj,
                        resolveURL: resolver,
                        codec: job.2,
                        canvas: job.1,
                        fps: fps,
                        destinationURL: dest
                    ) { p, msg in
                        Task { @MainActor in
                            self.exportProgress = baseOffset + p * span
                            self.exportStatus = "[\(index + 1)/\(jobs.count)] \(msg)"
                        }
                    }
                }
                if !proj.captions.isEmpty {
                    try? HardwareExporter.exportSRT(captions: proj.captions, to: folder.appendingPathComponent("\(safeBase)_captions.srt"))
                }
                await MainActor.run {
                    self.isExporting = false
                    self.exportProgress = 1.0
                    self.statusBanner = "Batch export finished! Saved 4K 16:9 + 9:16 Social MP4s to \(folder.lastPathComponent)."
                    NSWorkspace.shared.activateFileViewerSelecting([folder])
                }
            } catch {
                await MainActor.run {
                    self.isExporting = false
                    self.errorBanner = "Batch export failed: \(error.localizedDescription)"
                }
            }
        }
    }

    func exportSRTSubtitles() {
        guard !project.captions.isEmpty else {
            errorBanner = "No captions on Track T1 to export."
            return
        }
        let panel = NSSavePanel()
        panel.title = "Export SRT Subtitles"
        panel.nameFieldStringValue = "\(ProjectLocation.filename(project.name)).srt"
        guard panel.runModal() == .OK, let dest = panel.url else { return }
        do {
            try HardwareExporter.exportSRT(captions: project.captions, to: dest)
            statusBanner = "Exported SRT subtitles to \(dest.lastPathComponent)."
        } catch {
            errorBanner = "SRT export failed: \(error.localizedDescription)"
        }
    }

    private func runExport(to dest: URL, codec: ExportCodecPreset, canvas: CanvasPreset, fps: FrameRatePreset) {
        isExporting = true
        exportProgress = 0.02
        exportStatus = "Preparing hardware encoder…"
        errorBanner = nil

        let proj = project
        let mediaDirURL = mediaDir
        let resolver: @Sendable (UUID) -> URL? = { id in
            guard let asset = proj.mediaPool.first(where: { $0.id == id }) else { return nil }
            return ProjectLocation.mediaURL(asset.relativePath, in: mediaDirURL)
        }

        Task.detached(priority: .userInitiated) {
            do {
                try await HardwareExporter.export(
                    project: proj,
                    resolveURL: resolver,
                    codec: codec,
                    canvas: canvas,
                    fps: fps,
                    destinationURL: dest
                ) { pct, msg in
                    Task { @MainActor in
                        self.exportProgress = pct
                        self.exportStatus = msg
                    }
                }
                await MainActor.run {
                    self.isExporting = false
                    self.exportProgress = 1.0
                    self.statusBanner = "Exported \(dest.lastPathComponent) (\(canvas.shortLabel) · \(codec.rawValue))."
                    NSWorkspace.shared.activateFileViewerSelecting([dest])
                }
            } catch {
                await MainActor.run {
                    self.isExporting = false
                    self.errorBanner = "Export failed: \(error.localizedDescription)"
                }
            }
        }
    }

    // MARK: - Persistence

    func saveProject() {
        project.updatedAt = Date()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(project) {
            try? data.write(to: projectFileURL, options: .atomic)
        }
    }

    private func loadProject() {
        guard let data = try? Data(contentsOf: projectFileURL) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let loaded = try? decoder.decode(ClipProject.self, from: data) {
            self.project = loaded
            self.selectedClipId = loaded.clips.first?.id
            self.selectedCaptionId = loaded.captions.first?.id
        }
    }
}
