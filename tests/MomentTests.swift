import Foundation
import Testing
@testable import ClipShadows

struct MomentTests {
    @Test @MainActor func directRangeReviewRejectsStaleOrBusyResults() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let editor = EditorStore(root: fixture.root, previewEnabled: false)
        var p = Fixture.project()
        p.addMarker(at: 2, name: "In")
        p.addMarker(at: 6, name: "Out")
        editor.makeProject(p)
        editor.sheet = .moments
        let hit = try #require(MomentIndex(p).matches("In").first)
        editor.isExporting = true
        editor.reviewExcerpt(hit)
        #expect(editor.sheet == .moments && editor.exportRange == nil)
        editor.isExporting = false
        editor.reviewExcerpt(hit)
        #expect(editor.sheet == .export && editor.exportRange == 2..<6)
        #expect(editor.playhead == 2)
        editor.sheet = .moments
        editor.edit("Insert boundary", preview: false) { $0.addMarker(at: 3) }
        editor.exportRange = 0..<1
        editor.reviewExcerpt(hit)
        #expect(editor.sheet == .moments && editor.exportRange == 0..<1)
    }

    @Test @MainActor func markFilteredMoment() throws {
        let f = try Fixture()
        defer { f.cleanUp() }
        let store = EditorStore(root: f.root, previewEnabled: false)
        var p = Fixture.project()
        p.addMarker(at: 2, name: "Keep")
        p.addMarker(at: 4, name: "Other")
        p.addMarker(at: 10, name: "End")
        p.captions = [CaptionCue(id: UUID(), text: "Phrase", startTime: 1, endTime: 3)]
        store.makeProject(p)
        let index = MomentIndex(p)
        let keep = try #require(index.matches("Keep").first)
        #expect(keep.spanDescription == 2.0.durationText + " to next marker")
        store.markMoment(keep)
        #expect(store.exportRange == 2..<4)
        #expect(store.playhead == 2)
        store.markMoment(try #require(index.matches("Phrase").first))
        #expect(store.exportRange == 1..<3)
        store.markMoment(try #require(index.matches("").first { $0.id.source == .clip }))
        #expect(store.exportRange == 0..<5)
        store.markMoment(try #require(index.matches("End").first))
        #expect(store.exportRange == 0..<5)
        #expect(store.playhead == 0)
        store.makeProject(Fixture.project())
        store.markMoment(keep)
        #expect(store.exportRange == nil)
        #expect(store.playhead == 0)
    }

    @Test func deletingThenMarkingDoesNotReuseAnExistingLabel() {
        var project = Fixture.project()
        project.addMarker(at: 1)
        project.addMarker(at: 2)
        project.markers.removeFirst()
        project.addMarker(at: 3)
        #expect(Set(project.markers.map(\.name)).count == 2)
    }

    @Test @MainActor func nameWhileRollingUndoRenameAndReopen() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let store = EditorStore(root: fixture.root, previewEnabled: false)
        store.makeProject(Fixture.project())
        store.seek(to: 2.001)
        store.isPlaying = true
        store.beginNamingMarker()
        guard case .nameMarker(let draft) = store.sheet else { Issue.record("No marker draft"); return }
        #expect(store.project.markers.isEmpty)
        store.seek(to: 6)
        store.commitMarker(draft, name: "  First take  ")
        store.sheet = nil
        #expect(store.isPlaying && store.playhead == 6)
        #expect(store.project.markers.first?.time == 2)
        let id = try #require(store.project.markers.first?.id)
        store.pause()
        store.seek(to: 2)
        store.beginNamingMarker()
        guard case .nameMarker(let rename) = store.sheet else { Issue.record("No rename"); return }
        store.commitMarker(rename, name: "Keep")
        #expect(store.project.markers.count == 1 && store.project.markers.first?.id == id)
        store.undoManager.undo()
        #expect(store.project.markers.first?.name == "First take")
        store.undoManager.redo()
        #expect(store.flush())
        store.openProject(try #require(store.revision?.url))
        #expect(store.project.markers.first?.name == "Keep")
        store.makeProject(Fixture.project())
        store.commitMarker(draft, name: "Stale")
        #expect(store.project.markers.isEmpty)
    }

    @Test @MainActor func searchDoesNotMoveUntilCommitted() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        var project = Fixture.project()
        project.clips[1].name = "River"
        project.markers = [TimelineMarker(time: 3, name: "River bend")]
        project.captions = [CaptionCue(id: UUID(), text: "Down the rivière", startTime: 1, endTime: 2)]
        let store = EditorStore(root: fixture.root, previewEnabled: false)
        store.makeProject(project)
        store.page = .color
        store.showLibrary = false
        let index = MomentIndex(project)
        #expect(index.matches("  RIV  ").map(\.time) == [1, 3, 5])
        #expect(index.matches("riviere").first?.time == 1)
        #expect(index.matches("absent").isEmpty)
        #expect(store.playhead == 0)
        let hit = try #require(index.matches("bend").first)
        store.jump(to: hit)
        #expect(store.playhead == 3 && store.page == .color && !store.showLibrary)
        #expect(!store.hasUnsavedChanges)
        store.edit("Remove") { $0.markers = [] }
        store.seek(to: 0)
        store.jump(to: hit)
        #expect(store.playhead == 0)
    }

    @Test func measureRepeatedLookup() {
        var project = Fixture.project(count: 1000)
        project.captions = (0..<1000).map { CaptionCue(id: UUID(), text: "Review take \($0)", startTime: Double($0), endTime: Double($0+1)) }
        let terms = ["r", "re", "review", "take 999", "absent"]
        let baseline = ContinuousClock.now
        var previous = 0
        for _ in 0..<20 {
            for term in terms {
                previous += project.clips.filter { $0.name.localizedCaseInsensitiveContains(term) }.count
                previous += project.captions.filter { $0.text.localizedCaseInsensitiveContains(term) }.count
            }
        }
        let start = ContinuousClock.now
        print("Separate clip and caption filters: \(baseline.duration(to: start))")
        let index = MomentIndex(project)
        let ready = ContinuousClock.now
        var count = 0
        for _ in 0..<20 {
            for term in terms { count += index.matches(term).count }
        }
        #expect(count == 60020 && count == previous)
        print("Moment index 2000 rows: \(start.duration(to: ready)), 100 queries: \(ready.duration(to: .now))")
    }
}
