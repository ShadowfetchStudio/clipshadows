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
}
