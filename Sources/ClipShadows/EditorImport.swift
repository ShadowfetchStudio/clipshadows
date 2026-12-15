import AppKit
import AVFoundation
import ImageIO
import UniformTypeIdentifiers

enum MediaImporter {
    static func copy(_ source: URL, into directory: URL, replacing old: MediaAsset? = nil,
                     requiredDuration: Double = 0, ledger: StagingLedger? = nil) async throws -> MediaAsset {
        try Task.checkCancellation()
        let access = source.startAccessingSecurityScopedResource()
        defer { if access { source.stopAccessingSecurityScopedResource() } }
        let url = source.resolvingSymlinksInPath()
        guard url.isFileURL, try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
            throw EditorError("Select a media file.")
        }
        let name = source.deletingPathExtension().lastPathComponent
        let ext = url.pathExtension.lowercased()
        let filename = UUID().uuidString + (ext.isEmpty ? "" : ".\(ext)")
        var media = MediaAsset(id: old?.id ?? UUID(), name: name, relativePath: filename, kind: .audio,
                               duration: 0, width: 0, height: 0, fps: 0, hasAudio: false, addedAt: .now)
        if UTType(filenameExtension: ext)?.conforms(to: .image) == true {
            guard let image = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let properties = CGImageSourceCopyPropertiesAtIndex(image, 0, nil) as? [CFString: Any],
                  let width = properties[kCGImagePropertyPixelWidth] as? Int,
                  let height = properties[kCGImagePropertyPixelHeight] as? Int, width > 0, height > 0,
                  CIImage(contentsOf: url, options: [.applyOrientationProperty: true]) != nil else {
                throw EditorError("The image cannot be decoded.")
            }
            let rotated = (properties[kCGImagePropertyOrientation] as? Int ?? 1) >= 5
            media.kind = .image
            media.width = rotated ? height : width
            media.height = rotated ? width : height
            media.duration = old?.duration ?? 5
        } else {
            let asset = AVURLAsset(url: url)
            let duration = try await asset.load(.duration).seconds
            let video = try await asset.loadTracks(withMediaType: .video).first
            let audio = try await asset.loadTracks(withMediaType: .audio).first
            guard duration.isFinite, duration > 0, video != nil || audio != nil,
                  try await asset.load(.isPlayable), try await !asset.load(.hasProtectedContent) else {
                throw EditorError("No playable video or audio track was found.")
            }
            guard duration <= ClipProject.maximumDuration else {
                throw EditorError("Choose media no longer than 31 days.")
            }
            media.duration = duration
            media.hasAudio = audio != nil
            if let video {
                let size = try await video.load(.naturalSize)
                let transform = try await video.load(.preferredTransform)
                let bounds = CGRect(origin: .zero, size: size).applying(transform)
                media.width = Int(bounds.width.rounded())
                media.height = Int(bounds.height.rounded())
                media.fps = Double(try await video.load(.nominalFrameRate))
                media.kind = .video
            }
        }
        if let old, media.kind != old.kind || (media.kind != .image && media.duration + 0.0001 < requiredDuration) || (old.hasAudio && !media.hasAudio) {
            throw EditorError("Choose a \(old.kind.rawValue) file with the original tracks and enough duration for the existing cuts.")
        }
        try Task.checkCancellation()
        // Copy under a hidden staging name, then rename. A crash mid-copy leaves only a
        // registered `.import-` item that the next launch removes, never a half-written library file.
        let dest = directory.appendingPathComponent(filename)
        // The journal owns this name even when the source has a long or unusual extension.
        let partial = directory.appendingPathComponent(".import-\(UUID().uuidString)")
        let cleanup = StagingLedger.cleanupAction(for: partial, ledger: ledger)
        defer { cleanup() }
        try FileManager.default.copyItem(at: url, to: partial)
        try Task.checkCancellation()
        try FileManager.default.moveItem(at: partial, to: dest)
        return media
    }
}

extension EditorStore {
    var busy: Bool { isImporting || isProcessingTool || isExporting }

    func presentImportMediaPanel(addToTimeline: Bool = true) {
        guard !isImporting else { return }
        let panel = NSOpenPanel()
        panel.title = addToTimeline ? "Import and Add to Timeline" : "Import into Library"
        panel.allowedContentTypes = [.movie, .audio, .image]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.prompt = "Import"
        if panel.runModal() == .OK {
            let urls = panel.urls
            Task { await importFiles(urls, addToTimeline: addToTimeline) }
        }
    }

    func importMedia(from sourceURL: URL, autoAddToTimeline: Bool = true) {
        Task { await importFiles([sourceURL], addToTimeline: autoAddToTimeline) }
    }

    func importFiles(_ urls: [URL], addToTimeline: Bool) async {
        guard !urls.isEmpty, !isImporting, library != nil else { return }
        isImporting = true
        errorBanner = nil
        let projectID = project.id
        defer { isImporting = false; importStatus = "" }
        var imported: [MediaAsset] = []
        var failures: [String] = []
        for (index, url) in urls.enumerated() {
            guard !Task.isCancelled, project.id == projectID else { break }
            importStatus = "Importing \(index + 1) of \(urls.count)"
            do {
                let media = try await MediaImporter.copy(url, into: mediaDir, ledger: library?.staging)
                imported.append(media)
            } catch {
                failures.append("\(url.lastPathComponent) — \(error.localizedDescription)")
            }
        }
        guard !Task.isCancelled, projectID == project.id else {
            if Task.isCancelled { statusBanner = "Import cancelled" }
            else { errorBanner = "The project changed during import. No clips were added." }
            for media in imported { discardNewCopy(media) }
            return
        }
        if !imported.isEmpty {
            var libraryOnly = 0
            edit("Import Media", preview: addToTimeline) { draft in
                draft.mediaPool.append(contentsOf: imported)
                if addToTimeline {
                    for asset in imported {
                        let clip = draft.append(asset)
                        if clip.timelineEnd > ClipProject.maximumDuration {
                            draft.clips.removeLast()
                            libraryOnly += 1
                        } else {
                            selectClip(clip.id)
                        }
                    }
                }
            }
            if libraryOnly > 0 {
                errorBanner = "Some files were added only to the library because the timeline is limited to 31 days."
            }
            statusBanner = imported.count == 1 ? "Imported \(imported[0].name)" : "Imported \(imported.count) items"
        }
        if !failures.isEmpty { errorBanner = "Couldn’t import \(failures.joined(separator: "\n"))" }
    }

    /// Only called for new UUID-named files that never entered a project's undo history.
    private func discardNewCopy(_ asset: MediaAsset) {
        let url = mediaDir.appendingPathComponent(asset.relativePath)
        if unlink(url.path) != 0 && errno != ENOENT {
            errorBanner = "An unused copy could not be removed. Check \(url.lastPathComponent) in the media folder."
        }
    }

    func presentRelinkPanel(_ asset: MediaAsset) {
        let panel = NSOpenPanel()
        panel.title = "Relink “\(asset.name)”"
        panel.allowedContentTypes = asset.kind == .video ? [.movie] : asset.kind == .audio ? [.audio] : [.image]
        panel.prompt = "Relink"
        if panel.runModal() == .OK, let url = panel.url {
            Task { await relink(asset, to: url) }
        }
    }

    func relink(_ asset: MediaAsset, to url: URL) async {
        guard !isImporting else { return }
        isImporting = true
        importStatus = "Relinking \(asset.name)…"
        errorBanner = nil
        defer { isImporting = false; importStatus = "" }
        let projectID = project.id
        let duration = project.clips.filter { $0.mediaId == asset.id }.map(\.sourceEnd).max() ?? 0
        do {
            let media = try await MediaImporter.copy(url, into: mediaDir, replacing: asset, requiredDuration: duration,
                                                    ledger: library?.staging)
            guard !Task.isCancelled, project.id == projectID, let i = project.mediaPool.firstIndex(of: asset),
                  project.clips.allSatisfy({ media.kind == .image || $0.mediaId != asset.id || $0.sourceEnd <= media.duration + 0.0001 }) else {
                if Task.isCancelled { statusBanner = "Relink cancelled" }
                else { errorBanner = "The edit changed during relinking. Try again." }
                discardNewCopy(media)
                return
            }
            edit("Relink Media") { $0.mediaPool[i] = media }
            statusBanner = "Relinked \(asset.name)"
        } catch is CancellationError {
            statusBanner = "Relink cancelled"
        } catch {
            errorBanner = "Couldn’t relink \(asset.name). \(error.localizedDescription)"
        }
    }
}
