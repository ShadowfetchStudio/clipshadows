import AppKit
import AVFoundation
import UniformTypeIdentifiers

extension EditorStore {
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
}
