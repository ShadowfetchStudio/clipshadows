import Foundation
import Testing
@testable import ClipShadows

@MainActor
struct HistoryTests {
    @Test func reversibleEditsAndCoalescedSliders() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let editor = EditorStore(root: fixture.root, previewEnabled: false)
        editor.edit("Add") { $0 = Fixture.project() }
        editor.selectClip(editor.project.clips[0].id)
        editor.playhead = 2
        editor.splitSelectedOrPlayhead()
        let right = editor.selectedClipId
        #expect(editor.project.clips.count == 3)
        editor.undoManager.undo()
        #expect(editor.project.clips.count == 2)
        #expect(editor.selectedClipId == editor.project.clips[0].id)
        editor.undoManager.redo()
        #expect(editor.selectedClipId == right)
        editor.selectedClip?.volume = 0.5
        editor.selectedClip?.volume = 0.25
        editor.undoManager.undo()
        #expect(editor.selectedClip?.volume == 1)
        #expect(editor.flush())
        let reopened = EditorStore(root: fixture.root, previewEnabled: false)
        #expect(reopened.project.clips == editor.project.clips)
    }

    @Test func switchingAndRecoveringProjects() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let editor = EditorStore(root: fixture.root, previewEnabled: false)
        editor.newProject(named: "A", canvas: .portrait4x5, fps: .fps24)
        let first = try #require(editor.revision?.url)
        editor.edit("Rename") { $0.name = "B" }
        editor.newProject(named: "C", canvas: .square1x1, fps: .fps30)
        #expect(!editor.undoManager.canUndo)
        editor.openProject(first)
        #expect(editor.project.name == "B")
        editor.openProject(first, recovering: true)
        #expect(editor.project.name == "A Recovered")
        #expect(editor.projects.count == 3)
        editor.openProject(first)
        #expect(editor.project.name == "B")
    }
}
