import AppKit
import AVFoundation
import UniformTypeIdentifiers

extension EditorStore {
    struct ExportJob: Sendable {
        let url: URL
        let codec: ExportCodecPreset
        let canvas: CanvasPreset
        let fps: FrameRatePreset
        let replace: Bool
    }

    var hasAudio: Bool {
        ExportWindow(project: project, range: nil, fps: project.fps).hasAudio
    }

    func exportMovie(codec: ExportCodecPreset, canvas: CanvasPreset, fps: FrameRatePreset,
                     burnCaptions: Bool = true, sidecar: Bool = false, range: Range<Double>? = nil) {
        guard !isExporting, project.totalDuration > 0 else { return }
        let panel = NSSavePanel()
        panel.title = "Export Movie"
        let stem = ProjectLocation.filename("\(project.name) – \(canvas.shortLabel)")
        panel.nameFieldStringValue = "\(stem).\(codec.fileExtension)"
        panel.allowedContentTypes = codec == .proRes422HQ ? [.quickTimeMovie] : [.mpeg4Movie]
        guard panel.runModal() == .OK, let dest = panel.url, allowedOutput(dest) else { return }
        let job = ExportJob(url: dest, codec: codec, canvas: canvas, fps: fps, replace: true)
        startExport([job], burnCaptions: burnCaptions, range: range,
                    sidecar: sidecar ? dest.deletingPathExtension().appendingPathExtension("srt") : nil)
    }

    func batchExportYouTubeAndSocial(fps: FrameRatePreset, burnCaptions: Bool = true,
                                     sidecar: Bool = true, range: Range<Double>? = nil) {
        guard !isExporting, project.totalDuration > 0 else { return }
        let panel = NSOpenPanel()
        panel.title = "Choose Export Folder"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let folder = panel.url, allowedOutput(folder) else { return }
        let name = ProjectLocation.filename(project.name)
        let jobs = [
            ExportJob(url: ExportDestination.available(folder.appending(path: "\(name) – 4K Landscape.mp4")),
                      codec: .hevc, canvas: .uhd4K16x9, fps: fps, replace: false),
            ExportJob(url: ExportDestination.available(folder.appending(path: "\(name) – Vertical.mp4")),
                      codec: .h264, canvas: .socialVertical9x16, fps: fps, replace: false)
        ]
        startExport(jobs, burnCaptions: burnCaptions, range: range,
                    sidecar: sidecar ? folder.appending(path: "\(name).srt") : nil)
    }

    func allowedOutput(_ url: URL) -> Bool {
        let target = url.resolvingSymlinksInPath().standardizedFileURL.path
        let media = mediaDir.resolvingSymlinksInPath().standardizedFileURL.path
        guard target != media, !target.hasPrefix(media + "/") else {
            errorBanner = "Choose a destination outside the library’s media folder."
            return false
        }
        return true
    }

    /// “About 12 seconds left”, once enough of the export has run to estimate.
    nonisolated static func remainingText(progress: Double, elapsed: TimeInterval) -> String? {
        guard progress >= 0.05, progress < 1, elapsed >= 1 else { return nil }
        let left = elapsed * (1 - progress) / progress
        if left < 5 { return "Almost done" }
        let formatter = DateComponentsFormatter()
        formatter.unitsStyle = .full
        formatter.allowedUnits = left < 60 ? [.second] : left < 3_600 ? [.minute] : [.hour, .minute]
        formatter.maximumUnitCount = 2
        let rounded = left < 60 ? (left / 5).rounded() * 5 : left
        return formatter.string(from: rounded).map { "About \($0) left" }
    }

    var exportRemaining: String? {
        guard let exportStarted else { return nil }
        return Self.remainingText(progress: exportProgress, elapsed: Date.now.timeIntervalSince(exportStarted))
    }

    func cancelExport() {
        exportTask?.cancel()
        exportStatus = "Cancelling…"
    }

    func startExport(_ jobs: [ExportJob], burnCaptions: Bool, range: Range<Double>?, sidecar: URL?) {
        guard !jobs.isEmpty, !isExporting else { return }
        let snapshot = project
        let resolve = resolver(for: snapshot)
        let ledger = library?.staging
        let id = UUID()
        exportID = id
        isExporting = true
        exportStarted = .now
        exportProgress = 0
        exportStatus = "Preparing timeline…"
        errorBanner = nil
        pause()
        exportTask = Task {
            var finished: [URL] = []
            defer {
                isExporting = false
                exportStarted = nil
                exportTask = nil
                exportID = nil
                lastExport = finished
            }
            do {
                for (index, job) in jobs.enumerated() {
                    try Task.checkCancellation()
                    try await HardwareExporter.export(project: snapshot, resolveURL: resolve, codec: job.codec,
                                                       canvas: job.canvas, fps: job.fps, destinationURL: job.url,
                                                       replace: job.replace, burnCaptions: burnCaptions, range: range,
                                                       ledger: ledger) { progress, label in
                        Task { @MainActor in
                            guard self.exportID == id, self.exportTask?.isCancelled == false else { return }
                            let overall = (Double(index) + progress) / Double(jobs.count)
                            guard overall >= self.exportProgress else { return }
                            self.exportProgress = overall
                            self.exportStatus = jobs.count > 1 ? "\(index + 1) of \(jobs.count) · \(label)" : label
                        }
                    }
                    finished.append(job.url)
                }
                // Both batch destinations use the same export frame rate and share one SRT.
                let delivery = ExportWindow(project: snapshot, range: range, fps: jobs[0].fps)
                let cues = snapshot.captions(in: delivery.range)
                if let sidecar, !cues.isEmpty {
                    try Task.checkCancellation()
                    let url = ExportDestination.available(sidecar)
                    try HardwareExporter.exportSubtitles(cues, to: url, ledger: ledger)
                    finished.append(url)
                }
                exportProgress = 1
                statusBanner = finished.count == 1 ? "Saved \(jobs[0].url.lastPathComponent)" : "Saved \(finished.count) files"
            } catch is CancellationError {
                statusBanner = finished.isEmpty ? "Export cancelled" : "Export cancelled. \(finished.count) completed \(finished.count == 1 ? "file" : "files") kept."
            } catch {
                let prefix = finished.isEmpty ? "Export failed." : "Saved \(finished.count) \(finished.count == 1 ? "file" : "files"). The next export failed."
                errorBanner = "\(prefix) \(error.localizedDescription)"
                errorRecovery = .exportAgain
            }
        }
    }

    func exportSRTSubtitles(format: SubtitleFile.Format = .srt, range: Range<Double>? = nil) {
        let cues = project.captions(in: range)
        guard !cues.isEmpty else { return }
        let panel = NSSavePanel()
        panel.title = "Export Subtitles"
        panel.nameFieldStringValue = "\(ProjectLocation.filename(project.name)).\(format.rawValue)"
        panel.allowedContentTypes = [UTType(filenameExtension: format.rawValue) ?? .plainText]
        guard panel.runModal() == .OK, let dest = panel.url, allowedOutput(dest) else { return }
        do {
            try HardwareExporter.exportSubtitles(cues, as: format, to: dest, replace: true, ledger: library?.staging)
            lastExport = [dest]
            statusBanner = "Saved \(dest.lastPathComponent)"
        } catch {
            errorBanner = "Couldn’t save subtitles. \(error.localizedDescription)"
        }
    }
}
