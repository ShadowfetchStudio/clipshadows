import AppKit
import UniformTypeIdentifiers

extension EditorStore {
    func presentSubtitlePanel() {
        let panel = NSOpenPanel()
        panel.title = "Import Subtitles"
        panel.prompt = "Import"
        panel.allowedContentTypes = SubtitleFile.Format.allCases.compactMap { UTType(filenameExtension: $0.rawValue) }
        if panel.runModal() == .OK, let file = panel.url { importSubtitles(file) }
    }

    func importSubtitles(_ url: URL) {
        beginTool("Reading subtitles…") {
            let id = self.project.id
            let imported = try await Self.readCaptions(url)
            try Task.checkCancellation()
            guard self.project.id == id else { return }
            self.edit("Import Subtitles") { draft in
                draft.captions += imported
                draft.captions.sort { $0.startTime < $1.startTime }
                self.selectCaption(imported.first?.id)
            }
            self.seek(to: imported[0].startTime)
            self.statusBanner = "Imported \(imported.count) captions"
        }
    }

    private nonisolated static func readCaptions(_ url: URL) async throws -> [CaptionCue] {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: url)
        let encoding: String.Encoding = data.starts(with: [255, 254]) || data.starts(with: [254, 255]) ? .utf16 : .utf8
        guard let text = String(data: data, encoding: encoding) else {
            throw EditorError("Save the subtitle file as UTF-8 or UTF-16 and try again.")
        }
        return try SubtitleFile.parse(text)
    }

    func replaceCaptionText(_ query: String, with replacement: String) {
        guard !query.isEmpty else { return }
        edit("Replace Caption Text") { draft in
            for i in draft.captions.indices {
                draft.captions[i].text = draft.captions[i].text.replacingOccurrences(of: query, with: replacement,
                                                                                   options: [.caseInsensitive])
            }
        }
    }
}
