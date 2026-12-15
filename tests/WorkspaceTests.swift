import CoreImage
import Foundation
import Testing
@testable import ClipShadows

struct WorkspaceTests {
    @Test func visibleGeometryIsBoundedForLongTimelines() {
        for zoom in [0.01, 1, 50, 500] {
            let viewport = TimelineViewport(left: 3000, width: 1280, zoom: zoom)
            #expect(viewport.visible(0, 800000))
            #expect(!viewport.visible(0, 1))
            #expect(viewport.length(0, 800000) <= 1520.001)
            #expect(viewport.step * zoom >= 64)
            #expect(viewport.step * zoom <= 160)
        }
    }

    @Test @MainActor func workspaceFollowsSelection() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let store = EditorStore(root: fixture.root, previewEnabled: false)
        store.edit("Setup") { $0 = Fixture.project() }
        store.focus(store.project.clips[0], at: 2)
        store.showPage(.color)
        #expect(!store.gradeMaster)
        store.insertCaption()
        #expect(store.page == .captions)
        #expect(store.selectedCaption?.startTime == 2)
        store.focus(store.project.clips[1])
        #expect(store.page == .edit)
        #expect(store.selectedCaption == nil)
        store.setZoom(-1)
        #expect(store.timelineZoom > 0)
    }

    @Test func sampleFramesAreOriginalAndDiffer() {
        let a = SampleProject.landscape(scene: 0, phase: 0)
        let b = SampleProject.landscape(scene: 1, phase: 0)
        #expect(a.extent == CGRect(x: 0, y: 0, width: 1024, height: 576))
        let first = RenderTests.pixel(a, x: 470, y: 490)
        let second = RenderTests.pixel(b, x: 470, y: 490)
        #expect(first != second)
        #expect(first[3] == 255)
    }

    @Test @MainActor func workspaceSelectionMatchesTheVisibleEdit() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let store = EditorStore(root: fixture.root, previewEnabled: false)
        store.edit("Setup") { $0 = Fixture.project() }
        store.focus(store.project.clips[0], at: 5)
        store.showPage(.color)
        #expect(store.selectedClipId == store.project.clips[1].id)
        store.insertCaption()
        store.focus(store.project.clips[1])
        store.showPage(.captions)
        #expect(store.selectedCaption != nil)
        store.showPage(.edit)
        #expect(store.selectedCaptionId == nil)
        store.deleteSelectedClip()
        #expect(store.project.clips.count == 1)
        #expect(store.project.captions.count == 1)
    }

    @Test @MainActor func zoomFollowsTheWindowUntilManuallyChanged() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let store = EditorStore(root: fixture.root, previewEnabled: false)
        store.updateFit(width: 1234, duration: 12, reset: true)
        #expect(store.timelineZoom * 12 + 40 <= 1234)
        let wide = store.timelineZoom
        store.updateFit(width: 814, duration: 12)
        #expect(store.timelineZoom == store.fitZoom)
        #expect(store.timelineZoom < wide)
        store.setZoom(120)
        store.updateFit(width: 1234, duration: 12)
        #expect(store.timelineZoom == 120)
        store.updateFit(width: 814, duration: 0, reset: true)
        #expect(store.timelineZoom == 48)
    }

    @Test @MainActor func captionCommandsNeverEditTheUnderlyingClip() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let editor = EditorStore(root: fixture.root, previewEnabled: false)
        editor.edit("Setup") {
            $0 = Fixture.project()
            $0.captions = [CaptionCue(id: UUID(), text: "Sunrise", startTime: 1, endTime: 3)]
        }
        let original = editor.project.clips
        editor.focus(original[0], at: 2)
        editor.showPage(.captions)
        #expect(editor.selectedCaption?.text == "Sunrise")
        #expect(editor.selectedClip == nil)
        #expect(!editor.canSplit)
        #expect(!editor.canCloseGaps)
        #expect(editor.transcriptionClip == original[0])
        #expect(!editor.selectedHasAudio)
        editor.deleteSelectedClip(ripple: false)
        #expect(editor.project.captions.isEmpty)
        #expect(!editor.hasSelection)
        editor.deleteSelectedClip(ripple: false)
        #expect(editor.project.clips == original)
        editor.undoManager.undo()
        #expect(editor.selectedCaption?.text == "Sunrise")
        #expect(editor.selectedClip == nil)
        editor.undoManager.redo()
        #expect(editor.page == .captions)
        #expect(!editor.hasSelection)
        editor.showPage(.edit)
        #expect(editor.selectedClip == original[0])
    }

    @Test @MainActor func uncaptionedTimeInTranscriptHasNoClipEditTarget() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let editor = EditorStore(root: fixture.root, previewEnabled: false)
        editor.edit("Setup") { $0 = Fixture.project() }
        let original = editor.project.clips
        editor.focus(original[1], at: 6)
        editor.showPage(.captions)
        #expect(!editor.hasSelection)
        #expect(editor.transcriptionClip == original[1])
        editor.markSelectedClip()
        #expect(editor.exportRange == nil)
        editor.duplicateSelectedClip()
        editor.splitSelectedOrPlayhead()
        editor.trimToPlayhead(.start)
        #expect(editor.project.clips == original)
        editor.showPage(.edit)
        #expect(editor.selectedClip == original[1])
    }

    @Test @MainActor func transcriptRemembersSourceWithoutChangingTheEditSelection() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let editor = EditorStore(root: fixture.root, previewEnabled: false)
        editor.edit("Setup") {
            $0 = Fixture.project()
            $0.captions = [CaptionCue(id: UUID(), text: "Hello", startTime: 1, endTime: 3, linkedClipID: $0.clips[0].id)]
        }
        let clips = editor.project.clips
        editor.focus(clips[1], at: 6)
        editor.focus(editor.project.captions[0])
        #expect(editor.transcriptionClip == clips[0])
        #expect(editor.selectedClipId == nil)
        editor.showPage(.edit)
        #expect(editor.selectedClip == clips[1])
        editor.showPage(.captions)
        editor.focus(clips[0])
        #expect(editor.page == .edit)
        #expect(editor.selectedClip == clips[0])
        #expect(editor.selectedCaption == nil)
        editor.showPage(.captions)
        editor.newProject(named: "Next", canvas: .hd1080p16x9, fps: .fps24)
        #expect(editor.transcriptionClip == nil)
        #expect(!editor.hasSelection)
        #expect(editor.page == .edit)
    }
}
