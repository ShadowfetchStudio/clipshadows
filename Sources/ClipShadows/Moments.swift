import Foundation

struct MarkerDraft: Hashable {
    let projectID: UUID
    let time: Double
    let existing: TimelineMarker?
}

struct MomentIndex: Sendable {
    struct Hit: Identifiable, Sendable {
        enum Source: Int { case marker, clip, caption }
        struct ID: Hashable {
            let source: Source
            let uuid: UUID
        }
        let id: ID
        let projectID: UUID
        let time: Double
        let title: String
        let searchKey: String
        let end: Double
        let endsAtProjectEnd: Bool
        var canMark: Bool { end > time }
        var spanDescription: String {
            guard canMark else { return "End of project" }
            let length = (end - time).durationText
            guard id.source == .marker else { return length }
            return length + (endsAtProjectEnd ? " to end" : " to next marker")
        }
    }

    private let rows: [Hit]

    // Nonisolated async entry points keep folding and matching off the main actor
    // and inherit cancellation from the view task.
    static func prepare(_ project: ClipProject) async throws -> Self {
        try Task.checkCancellation()
        let index = Self(project)
        try Task.checkCancellation()
        return index
    }

    func search(_ text: String) async throws -> [Hit] {
        try Task.checkCancellation()
        let hits = matches(text)
        try Task.checkCancellation()
        return hits
    }

    init(_ project: ClipProject) {
        let duration = project.totalDuration
        var hits: [Hit] = []
        func append(_ source: Hit.Source, _ id: UUID, _ time: Double, _ text: String, until end: Double) {
            guard time <= duration, !Task.isCancelled else { return }
            hits.append(Hit(id: .init(source: source, uuid: id), projectID: project.id,
                            time: time, title: text, searchKey: Self.fold(text), end: end, endsAtProjectEnd: end == duration))
        }
        // Precompute boundaries once, before filtering. Equal-time markers share an end.
        var next = duration
        var previous = duration
        for m in project.markers.sorted(by: { $0.time > $1.time }) where m.time <= duration {
            if m.time < previous { next = previous }
            append(.marker, m.id, m.time, m.name, until: next)
            previous = m.time
        }
        for c in project.clips { append(.clip, c.id, c.timelineStart, c.name, until: c.timelineEnd) }
        for c in project.captions { append(.caption, c.id, c.startTime, c.text, until: c.endTime) }
        rows = Task.isCancelled ? [] : hits.sorted { $0.time < $1.time }
    }

    /// Construct snippets only for visible rows. Keep the full title for speech and help.
    static func excerpt(_ title: String, matching query: String) -> AttributedString {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty, let match = title.range(of: term,
            options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: .current)
        else { return AttributedString(title) }
        let start = title.index(match.lowerBound, offsetBy: -12, limitedBy: title.startIndex) ?? title.startIndex
        let end = title.index(match.upperBound, offsetBy: 38, limitedBy: title.endIndex) ?? title.endIndex
        func oneLine(_ part: Substring) -> String {
            part.map { $0.isNewline ? " " : String($0) }.joined()
        }
        var result = AttributedString((start == title.startIndex ? "" : "…") + oneLine(title[start..<match.lowerBound]))
        var emphasis = AttributedString(oneLine(title[match]))
        emphasis.inlinePresentationIntent = .stronglyEmphasized
        result += emphasis
        result += AttributedString(oneLine(title[match.upperBound..<end]) + (end == title.endIndex ? "" : "…"))
        return result
    }

    private static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: .current)
    }

    func matches(_ text: String) -> [Hit] {
        let query = Self.fold(text.trimmingCharacters(in: .whitespacesAndNewlines))
        if query.isEmpty { return rows }
        var found: [Hit] = []
        for (i, hit) in rows.enumerated() {
            if i.isMultiple(of: 128), Task.isCancelled { return [] }
            if hit.searchKey.contains(query) { found.append(hit) }
        }
        return found
    }
}

extension EditorStore {
    func beginNamingMarker() {
        guard hasTimeline, sheet == nil else { return }
        let time = min(project.totalDuration, project.frame(playhead))
        let marker = project.marker(at: time)
        sheet = .nameMarker(MarkerDraft(projectID: project.id, time: time, existing: marker))
    }

    func commitMarker(_ draft: MarkerDraft, name: String) {
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        guard project.id == draft.projectID, draft.time <= project.totalDuration,
              project.marker(at: draft.time) == draft.existing else {
            errorBanner = "The timeline changed. Choose the frame again."
            return
        }
        edit(draft.existing == nil ? "Add Marker" : "Rename Marker", preview: false) { project in
            if let old = draft.existing, let i = project.markers.firstIndex(where: { $0.id == old.id }) {
                project.markers[i].name = title
            } else {
                project.addMarker(at: draft.time, name: title)
            }
        }
    }

    /// Open the existing review sheet only after validating the current span.
    func reviewExcerpt(_ hit: MomentIndex.Hit) {
        guard sheet == .moments, !isExporting, markMoment(hit) else { return }
        sheet = .export
    }

    @discardableResult
    func markMoment(_ hit: MomentIndex.Hit) -> Bool {
        let id = hit.id.uuid
        let duration = project.totalDuration
        let end: Double?
        switch hit.id.source {
        case .marker:
            guard project.markers.contains(where: { $0.id == id && $0.time == hit.time }) else { return false }
            // The next boundary may be hidden by the active filter.
            end = project.markers.lazy.map(\.time).filter { $0 > hit.time }.min() ?? duration
        case .clip:
            end = project.clips.first { $0.id == id && $0.timelineStart == hit.time }?.timelineEnd
        case .caption:
            end = project.captions.first { $0.id == id && $0.startTime == hit.time }?.endTime
        }
        guard hit.projectID == project.id, let end, end == hit.end, end > hit.time, hit.time < duration,
              let marks = ExportRange.snap(hit.time..<end, fps: project.fps.rawValue, duration: duration) else { return false }
        exportRange = marks
        pause()
        seek(to: marks.lowerBound)
        return true
    }

    func jump(to hit: MomentIndex.Hit) {
        let id = hit.id.uuid
        let time: Double? = switch hit.id.source {
        case .marker: project.markers.first { $0.id == id }?.time
        case .clip: project.clips.first { $0.id == id }?.timelineStart
        case .caption: project.captions.first { $0.id == id }?.startTime
        }
        guard hit.projectID == project.id, let time, time <= project.totalDuration else {
            errorBanner = "This moment is no longer on the timeline. Search again."
            return
        }
        pause()
        seek(to: time)
    }
}
