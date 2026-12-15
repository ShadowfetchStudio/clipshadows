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
}
