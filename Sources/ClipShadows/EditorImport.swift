import AppKit
import AVFoundation
import UniformTypeIdentifiers

extension EditorStore {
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
                self.edit("Import Media", preview: false) { $0.mediaPool.insert(media, at: 0) }
                if autoAddToTimeline {
                    self.appendToTimeline(media: media)
                } else {
                    self.saveProject()
                }
                self.statusBanner = "Imported \"\(baseName)\" (\(media.resolutionLabel), \(String(format: "%.1fs", media.duration)))."
            }
        }
    }
}
