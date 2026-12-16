import Foundation
import Testing
@testable import ClipShadows

@Suite(.hangGuard)
struct TranscriptTests {
    static func largeProject() -> ClipProject {
        var project = ClipProject()
        project.captions = (0..<20000).map { row in
            CaptionCue(id: UUID(), text: "Opening line \(row) and a long description from the résumé of the Zürich production team. Closing reference \(row).", startTime: Double(row), endTime: Double(row + 1))
        }
        return project
    }

    @MainActor @Test func largeTranscriptHeartbeat() async throws {
        let project = Self.largeProject()
        var gap = Duration.zero
        var tick = ContinuousClock.now
        let heartbeat = Task { @MainActor in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .milliseconds(2)) } catch { return }
                let next = ContinuousClock.now
                gap = max(gap, tick.duration(to: next))
                tick = next
            }
        }
        defer { heartbeat.cancel() }
        try await Task.sleep(for: .milliseconds(10))
        let start = ContinuousClock.now
        let index = try await MomentIndex.prepare(project)
        let indexed = ContinuousClock.now
        let hits = try await index.search("reference 19999")
        let done = ContinuousClock.now
        try await Task.sleep(for: .milliseconds(10))
        #expect(hits.count == 1 && hits.first?.time == 19999)
        print("Transcript, build \(start.duration(to: indexed)), filter \(indexed.duration(to: done)), actor gap \(gap)")
    }

    @Test func cancelledSearchCannotPublishPartialResults() async throws {
        let project = Self.largeProject()
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await MomentIndex.prepare(project)
        }
        await #expect(throws: CancellationError.self) { try await task.value }
        let index = try await MomentIndex.prepare(project)
        let query = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await index.search("production")
        }
        await #expect(throws: CancellationError.self) { try await query.value }
        let matches = try await index.search("ZURICH")
        #expect(matches.count == 20000)
    }

    @Test func excerptsPreserveTheMatchedPhrase() throws {
        let original = String(repeating: "🌊 Wind over water. ", count: 8) + "Zürich\nCentral Station" + String(repeating: " near the lake", count: 8)
        let excerpt = MomentIndex.excerpt(original, matching: " zurich ")
        #expect(String(excerpt.characters).hasPrefix("…"))
        #expect(String(excerpt.characters).contains("Zürich Central"))
        #expect(String(excerpt.characters).hasSuffix("…"))
        #expect(excerpt.runs.contains { $0.inlinePresentationIntent == .stronglyEmphasized })
        #expect(String(MomentIndex.excerpt("Unchanged", matching: "").characters) == "Unchanged")
    }
}
