import AVFoundation
import CoreImage
import Foundation
import Testing
@testable import ClipShadows

@Suite(.hangGuard)
struct ImportTests {
    @Test @MainActor func batchPreservesOrderAndUndo() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let source = try await fixture.video("short", color: .blue, frames: 6)
        let image = try fixture.still("photo", color: .green)
        let clip = fixture.root.appending(path: source.relativePath)
        let still = fixture.root.appending(path: image.relativePath)
        let store = EditorStore(root: fixture.root, previewEnabled: false)
        await store.importFiles([clip, still], addToTimeline: true)
        #expect(store.project.mediaPool.map(\.name) == ["short", "photo"])
        #expect(store.project.clips.map(\.name) == ["short", "photo"])
        #expect(abs(store.project.clips[0].timelineDuration - 0.2) < 0.00001)
        #expect(store.project.clips[1].track == .videoMain)
        #expect(store.project.clips[1].timelineStart == 0.2)
        #expect(store.project.clips[1].timelineDuration == 5)
        #expect(store.project.mediaPool[1].width == 320)
        store.undoManager.undo()
        #expect(store.project.clips.isEmpty && store.project.mediaPool.isEmpty)
        store.undoManager.redo()
        #expect(store.project.mediaPool.count == 2)
        let asset = try #require(store.project.mediaPool.first)
        let copy = try #require(store.resolveMediaURL(for: asset.id))
        #expect(copy != clip)
        #expect(try Data(contentsOf: copy) == Data(contentsOf: clip))
    }

    @Test func corruptMediaDoesNotCreateCopies() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let library = try ProjectLibrary(root: fixture.root)
        let invalid = fixture.root.appending(path: "broken.mp4")
        try Data("not a movie".utf8).write(to: invalid)
        await #expect(throws: (any Error).self) {
            try await MediaImporter.copy(invalid, into: library.media)
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: library.media.path).isEmpty)
    }

    @Test @MainActor func relinkKeepsIdentityAndEdits() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let editor = EditorStore(root: fixture.root, previewEnabled: false)
        let source = try fixture.tone("bed")
        let replacement = try fixture.tone("backup")
        let short = try fixture.tone("short", duration: 0.3)
        await editor.importFiles([fixture.root.appending(path: source.relativePath)], addToTimeline: true)
        let initial = try #require(editor.project.mediaPool.first)
        await editor.relink(initial, to: fixture.root.appending(path: short.relativePath))
        #expect(editor.project.mediaPool.first == initial)
        #expect(editor.errorBanner != nil)
        await editor.relink(initial, to: fixture.root.appending(path: replacement.relativePath))
        #expect(editor.project.mediaPool.first?.relativePath != initial.relativePath)
        #expect(editor.project.mediaPool.first?.id == initial.id)
        #expect(editor.project.clips.first?.mediaId == initial.id)
        editor.undoManager.undo()
        #expect(editor.project.mediaPool.first == initial)
    }
}
