import Foundation

/// Plain text and timing interchange. Rich placement and style metadata belong to the editor.
enum SubtitleFile {
    enum Format: String, CaseIterable, Identifiable {
        case srt, vtt
        var id: String { rawValue }
        var name: String { self == .srt ? "SubRip" : "WebVTT" }
    }

    static func parse(_ string: String, style: CaptionStyle = .cleanBox) throws -> [CaptionCue] {
        let normalized = string.trimmingCharacters(in: CharacterSet(charactersIn: "\u{FEFF}"))
            .replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        let groups = normalized.components(separatedBy: "\n").split { $0.trimmingCharacters(in: .whitespaces).isEmpty }
        let isVTT = groups.first?.first?.hasPrefix("WEBVTT") == true
        var cues: [CaptionCue] = []
        for (index, group) in groups.enumerated() {
            let lines = Array(group)
            if isVTT && (index == 0 || lines[0] == "STYLE" || lines[0] == "REGION" ||
                         lines[0] == "NOTE" || lines[0].hasPrefix("NOTE ")) { continue }
            let timingRow = lines[0].contains("-->") ? 0 : 1
            let invalid = EditorError("Check the timing and text in subtitle block \(index + 1). No captions were added.")
            guard lines.count > timingRow + 1 else { throw invalid }
            let parts = lines[timingRow].components(separatedBy: "-->")
            guard parts.count == 2,
                  let start = seconds(parts[0].trimmingCharacters(in: .whitespaces)),
                  let out = parts[1].split(whereSeparator: \.isWhitespace).first,
                  let end = seconds(String(out)), end > start, end <= 31 * 24 * 3600 else { throw invalid }
            let text = lines.dropFirst(timingRow + 1).joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { throw invalid }
            cues.append(CaptionCue(id: UUID(), text: text, startTime: start, endTime: end, style: style))
        }
        guard !cues.isEmpty else { throw EditorError("No subtitle cues were found.") }
        return cues.sorted { $0.startTime < $1.startTime }
    }

    private static func seconds(_ string: String) -> Double? {
        let parts = string.replacingOccurrences(of: ",", with: ".").split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 2, parts[1].count == 3, parts[1].allSatisfy(\.isNumber), let ms = Int(parts[1]) else { return nil }
        let fields = parts[0].split(separator: ":", omittingEmptySubsequences: false)
        guard (2...3).contains(fields.count), fields.allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isNumber) }),
              let seconds = Int(fields.last!), seconds < 60, let minutes = Int(fields[fields.count - 2]), minutes < 60,
              let hours = fields.count == 3 ? Int(fields[0]) : 0, hours <= 744 else { return nil }
        return Double(hours * 3600 + minutes * 60 + seconds) + Double(ms) / 1000
    }

    static func serialize(_ cues: [CaptionCue], as format: Format) throws -> String {
        guard !cues.isEmpty else { throw EditorError("Add captions before exporting subtitles.") }
        var blocks: [String] = format == .vtt ? ["WEBVTT"] : []
        for (i, cue) in cues.sorted(by: { $0.startTime < $1.startTime }).enumerated() {
            let text = cue.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty, cue.startTime >= 0, cue.endTime > cue.startTime, cue.endTime <= 31 * 24 * 3600 else {
                throw EditorError("Caption \(i + 1) has invalid timing or empty text.")
            }
            let start = Int((cue.startTime * 1000).rounded())
            let end = max(start + 1, Int((cue.endTime * 1000).rounded()))
            let prefix = format == .srt ? "\(i + 1)\n" : ""
            let body = text.components(separatedBy: .newlines).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.joined(separator: "\n")
            blocks.append("\(prefix)\(timestamp(start, format)) --> \(timestamp(end, format))\n\(body)")
        }
        return blocks.joined(separator: "\n\n") + "\n"
    }

    private static func timestamp(_ ms: Int, _ format: Format) -> String {
        let time = String(format: "%02d:%02d:%02d", ms / 3_600_000, ms / 60_000 % 60, ms / 1000 % 60)
        return time + (format == .srt ? "," : ".") + String(format: "%03d", ms % 1000)
    }
}

extension ClipProject {
    /// Generated text follows the source range that produced it. Imported and manual text
    /// stays at absolute timeline positions. Split a crossing cue at the new boundary.
    mutating func remapCaptions(from original: TimelineClip, to replacements: [TimelineClip]) {
        guard captions.contains(where: { $0.linkedClipID == original.id }) else { return }
        var result: [CaptionCue] = []
        for cue in captions {
            guard cue.linkedClipID == original.id else { result.append(cue); continue }
            let start = original.sourceStart + (cue.startTime - original.timelineStart) * original.speed
            let end = original.sourceStart + (cue.endTime - original.timelineStart) * original.speed
            var usedID = false
            for clip in replacements {
                let lower = max(start, clip.sourceStart)
                let upper = min(end, clip.sourceEnd)
                guard upper - lower > 0.00001 else { continue }
                var copy = cue
                if usedID { copy.id = UUID() }
                usedID = true
                copy.linkedClipID = clip.id
                copy.startTime = clip.timelineStart + (lower - clip.sourceStart) / clip.speed
                copy.endTime = clip.timelineStart + (upper - clip.sourceStart) / clip.speed
                result.append(copy)
            }
        }
        captions = result.sorted { $0.startTime < $1.startTime }
    }
}
