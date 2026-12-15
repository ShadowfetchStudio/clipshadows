import Foundation

struct MarkerDraft: Hashable {
    let projectID: UUID
    let time: Double
    let existing: TimelineMarker?
}

struct MomentIndex {
    struct Hit: Identifiable {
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
    }

    private let rows: [Hit]

    init(_ project: ClipProject) {
        let duration = project.totalDuration
        var hits: [Hit] = []
        func append(_ source: Hit.Source, _ id: UUID, _ time: Double, _ text: String) {
            guard time <= duration else { return }
            hits.append(Hit(id: .init(source: source, uuid: id), projectID: project.id,
                            time: time, title: text, searchKey: Self.fold(text)))
        }
        for m in project.markers { append(.marker, m.id, m.time, m.name) }
        for c in project.clips { append(.clip, c.id, c.timelineStart, c.name) }
        for c in project.captions { append(.caption, c.id, c.startTime, c.text) }
        rows = hits.sorted { $0.time < $1.time }
    }

    private static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: .current)
    }

    func matches(_ text: String) -> [Hit] {
        let query = Self.fold(text.trimmingCharacters(in: .whitespacesAndNewlines))
        return query.isEmpty ? rows : rows.filter { $0.searchKey.contains(query) }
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
