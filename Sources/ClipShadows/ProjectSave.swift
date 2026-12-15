import Foundation
import Synchronization

/// A single immutable snapshot. If a switch or quit races an autosave, both callers
/// receive the same result. Neither writer needs a callback on the main actor to finish.
final class ProjectSave: Sendable {
    struct Outcome: Sendable {
        let revision: ProjectLibrary.Revision?
        let failure: String?
    }

    let generation: Int
    private let project: ClipProject
    private let base: ProjectLibrary.Revision?
    private let library: ProjectLibrary?
    private let result = Mutex<Outcome?>(nil)

    init(project: ClipProject, base: ProjectLibrary.Revision?, library: ProjectLibrary?, generation: Int) {
        self.project = project
        self.base = base
        self.library = library
        self.generation = generation
    }

    func finish() -> Outcome {
        result.withLock { value in
            if let value { return value }
            let saved = persist()
            value = saved
            return saved
        }
    }

    private func persist() -> Outcome {
        guard let library else {
            return Outcome(revision: nil, failure: "Library unavailable. The changes have not been saved.")
        }
        var written: ProjectLibrary.Revision?
        do {
            let saved = try base.map { try library.save(project, replacing: $0) } ?? library.create(project)
            written = saved
            try library.activate(saved)
            return Outcome(revision: saved, failure: nil)
        } catch {
            // The project file may have succeeded even if the current-project pointer failed.
            // Retrying must use the bytes now on disk, especially for a first save.
            return Outcome(revision: written, failure: "Couldn’t save changes. \(error.localizedDescription)")
        }
    }
}
