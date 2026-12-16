import AVFoundation
import Foundation
import Synchronization
import Testing
@testable import ClipShadows

@Suite(.hangGuard)
struct ScaleTests {
    /// Time is reported for local comparisons. Only deterministic work counts and media
    /// correctness are assertions, so slower test machines have no arbitrary time limit.
    @Test @MainActor func previewResolvesEachUsedSourceOnce() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let store = EditorStore(root: fixture.root, previewEnabled: false)
        let video = try await fixture.video("Blue", color: .blue, frames: 30)
        let still = try fixture.still("Red", color: .red)
        let tone = try fixture.tone("Music", duration: 2)
        let unused = (0..<1000).map { index -> MediaAsset in
            var asset = video
            asset.id = UUID()
            asset.relativePath = "unused-\(index).mov"
            return asset
        }
        var p = ClipProject()
        p.mediaPool = unused + [video, still, tone]
        for asset in [video, still, tone] {
            try FileManager.default.copyItem(at: fixture.root.appending(path: asset.relativePath),
                                             to: store.mediaDir.appending(path: asset.relativePath))
        }
        for _ in 0..<120 {
            p.append(video)
            p.append(still)
            p.append(tone, on: .audioMusic)
        }
        let clock = ContinuousClock()
        let start = clock.now
        let resolver = store.resolver(for: p)
        let prepared = clock.now
        let calls = Mutex(0)
        let result = try await CompositionBuilder.build(project: p, resolveURL: { id in
            calls.withLock { $0 += 1 }
            return resolver(id)
        }, renderSizeOverride: CGSize(width: 320, height: 180))
        let finished = clock.now
        let count = calls.withLock { $0 }
        print("Preview fixture: 360 edits, 1003 assets, \(count) source lookups. Prepare \(start.duration(to: prepared)), compose \(prepared.duration(to: finished)).")
        #expect(resolver(unused[0].id) == nil)
        #expect(count == 3)
        #expect(result.videoComposition.instructions.count == 240)
        #expect(result.composition.duration.seconds == 360)
        #expect(result.audioMix.inputParameters.count == 1)
    }

    @Test @MainActor func mediaIndexFollowsRelinksUndoReopenAndProjectSwitches() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let editor = EditorStore(root: fixture.root, previewEnabled: false)
        let old = try fixture.still("First", color: .blue)
        let new = try fixture.still("Replacement", color: .red)
        await editor.importFiles([fixture.root.appending(path: old.relativePath)], addToTimeline: true)
        let initial = try #require(editor.project.mediaPool.first)
        let originalURL = try #require(editor.resolveMediaURL(for: initial.id))
        let snapshot = editor.resolver(for: editor.project)
        await editor.relink(initial, to: fixture.root.appending(path: new.relativePath))
        #expect(editor.media(for: initial.id)?.name == "Replacement")
        #expect(editor.resolveMediaURL(for: initial.id) != originalURL)
        #expect(snapshot(initial.id) == originalURL)
        editor.undoManager.undo()
        #expect(editor.media(for: initial.id) == initial)
        #expect(editor.resolveMediaURL(for: initial.id) == originalURL)
        #expect(editor.flush())
        let reopened = EditorStore(root: fixture.root, previewEnabled: false)
        let url = try #require(reopened.revision?.url)
        #expect(reopened.resolveMediaURL(for: initial.id) == originalURL)
        reopened.newProject(named: "Other", canvas: .square1x1, fps: .fps24)
        #expect(reopened.media(for: initial.id) == nil)
        reopened.openProject(url)
        #expect(reopened.resolveMediaURL(for: initial.id) == originalURL)
    }
}
