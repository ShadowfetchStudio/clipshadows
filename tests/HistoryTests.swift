import Foundation
import Testing
@testable import ClipShadows

@MainActor
@Suite(.hangGuard)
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
        #expect(try editor.library?.list().count == 3)
        editor.openProject(first)
        #expect(editor.project.name == "B")
    }

    @Test func savingACopyFlushesPendingChangesAndCanRescueAConflict() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let editor = EditorStore(root: fixture.root, previewEnabled: false)
        let library = try #require(editor.library)
        editor.newProject(named: "First", canvas: .square1x1, fps: .fps24)
        let first = try #require(editor.revision?.url)
        editor.edit("Rename") { $0.name = "Recent" }
        editor.duplicateProject()
        #expect(try library.open(first).project.name == "Recent")
        #expect(editor.project.name == "Recent Copy")
        let other = try #require(editor.revision?.url)
        let external = Data("External update".utf8)
        try external.write(to: other)
        editor.edit("Rename") { $0.name = "Unsaved" }
        editor.duplicateProject()
        #expect(try Data(contentsOf: other) == external)
        #expect(editor.project.name == "Unsaved Copy")
        #expect(editor.errorBanner == nil)
        #expect(try library.current()?.project.name == "Unsaved Copy")
    }

    @Test func adjacentControlsUndoSeparately() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let editor = EditorStore(root: fixture.root, previewEnabled: false)
        editor.edit("Setup") { $0 = Fixture.project() }
        editor.selectClip(editor.project.clips.first?.id)
        editor.selectedClip?.volume = 0.5
        editor.selectedClip?.volume = 0.4
        editor.selectedClip?.speed = 2
        editor.undoManager.undo()
        #expect(editor.selectedClip?.speed == 1)
        #expect(editor.selectedClip?.volume == 0.4)
        editor.selectedClip?.grade.exposure = 1
        editor.selectedClip?.grade.shadows = 0.3
        editor.undoManager.undo()
        #expect(editor.selectedClip?.grade.exposure == 1)
        #expect(editor.selectedClip?.grade.shadows == 0)
        editor.insertCaption()
        editor.selectedCaption?.text = "First"
        editor.selectedCaption?.text = "First shot"
        editor.selectedCaption?.yPosition = 0.33
        editor.undoManager.undo()
        #expect(editor.selectedCaption?.text == "First shot")
        editor.undoManager.undo()
        #expect(editor.selectedCaption?.text == "New caption")
    }

    @Test func duplicateIncludesOnlyItsLinkedCaptionsAndUndoRestoresThem() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let editor = EditorStore(root: fixture.root, previewEnabled: false)
        editor.edit("Setup") {
            $0 = Fixture.project()
            $0.captions = [CaptionCue(id: UUID(), text: "Spoken", startTime: 1, endTime: 2, linkedClipID: $0.clips[0].id),
                           CaptionCue(id: UUID(), text: "Manual", startTime: 1, endTime: 2)]
        }
        editor.selectClip(editor.project.clips.first?.id)
        editor.duplicateSelectedClip()
        let cues = editor.project.captions
        #expect(cues.count == 3)
        #expect(cues.last?.startTime == 11)
        #expect(cues.last?.linkedClipID == editor.selectedClipId)
        #expect(Set(cues.map(\.id)).count == 3)
        editor.undoManager.undo()
        #expect(editor.project.captions.count == 2)
        #expect(editor.project.clips.count == 2)
    }

    @Test func explicitSavePersistsAnEmptyProject() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let editor = EditorStore(root: fixture.root, previewEnabled: false)
        #expect(editor.revision == nil)
        editor.saveProject()
        let saved = try #require(editor.revision)
        #expect(try editor.library?.current()?.project.id == saved.project.id)
        #expect(!editor.hasUnsavedChanges)
    }
}
