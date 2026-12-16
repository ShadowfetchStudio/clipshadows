import AVFoundation
import CoreImage
import Foundation
import Synchronization
import Testing
@testable import ClipShadows

@Suite(.serialized, .hangGuard)
struct ExcerptTests: Sendable {
    @Test(.enabled(if: ProcessInfo.processInfo.environment["CS_PARALLEL"] == "1"))
    func concurrentDelivery() async throws {
        async let a: Void = fiveJobs()
        async let b: Void = fiveJobs()
        async let c: Void = fiveJobs()
        _ = try await (a, b, c)
    }

    @Test func unrelatedMissingShotDoesNotBlockExcerpt() async throws {
        let f = try Fixture()
        defer { f.cleanUp() }
        let missing = try f.still("Missing", color: .red)
        let available = try f.still("Available", color: .blue)
        var project = ClipProject()
        project.mediaPool = [missing, available]
        project.append(missing)
        project.append(available)
        try FileManager.default.removeItem(at: f.root.appending(path: missing.relativePath))
        let destination = f.root.appending(path: "excerpt.mp4")
        try await HardwareExporter.export(project: project, resolveURL: f.resolver(project),
            codec: .h264, canvas: .square1x1, fps: .fps30, destinationURL: destination,
            range: 2..<2.5) { _,_ in }
        let duration = try await AVURLAsset(url: destination).load(.duration)
        #expect(abs(duration.seconds - 0.5) < 0.005)
        project.clips[1].transitionIn = .crossDissolve
        project.clips[1].transitionDuration = 1
        await #expect(throws: (any Error).self) {
            try await HardwareExporter.export(project: project, resolveURL: f.resolver(project),
                codec: .h264, canvas: .square1x1, fps: .fps30,
                destinationURL: f.root.appending(path: "dissolve.mp4"), range: 2..<2.5) { _,_ in }
        }
    }

    @Test @MainActor func undoRestoresMarksLostByDeletingTheLastShot() throws {
        let f = try Fixture()
        defer { f.cleanUp() }
        let store = EditorStore(root: f.root, previewEnabled: false)
        store.makeProject(Fixture.project())
        store.seek(to: 7)
        store.markClip()
        #expect(store.selectedClipId == store.project.clips[1].id)
        store.deleteSelectedClip()
        #expect(store.exportRange == nil)
        store.undoManager.undo()
        #expect(store.exportRange == 5..<10)
        store.undoManager.redo()
        #expect(store.exportRange == nil)
        store.exportRange = 1..<2
        store.undoManager.undo()
        #expect(store.exportRange == 1..<2)
    }

    @Test @MainActor func fiveJobs() async throws {
        let f = try Fixture()
        defer { f.cleanUp() }
        let still = try f.still("Harbor", color: .blue)
        var p = ClipProject()
        for i in 0..<100 {
            var item = still
            item.id = UUID()
            item.name = "Shot \(i)"
            p.mediaPool.append(item)
            p.append(item)
        }
        p.markers = [TimelineMarker(time: 101.5, name: "Stop")]
        let resolve = f.resolver(p)
        for returning in [false, true] {
            let start = ContinuousClock.now
            let store = EditorStore(root: f.root, previewEnabled: false)
            if !returning { store.makeProject(p) }
            let opened = ContinuousClock.now
            try #require(store.project.id == p.id)
            store.seek(to: 101)
            store.beginNamingMarker()
            guard case .nameMarker(let draft) = store.sheet else { Issue.record("Missing marker"); return }
            store.commitMarker(draft, name: returning ? "Review" : "Keep")
            store.sheet = nil
            let marked = ContinuousClock.now
            store.seek(to: 0)
            let index = try await MomentIndex.prepare(store.project)
            let hits = try await index.search(returning ? "Review" : "Keep")
            let hit = try #require(hits.first)
            store.jump(to: hit)
            let found = ContinuousClock.now
            #expect(store.playhead == 101)
            store.splitSelectedOrPlayhead()
            #expect(store.project.clips.count == 101)
            store.undoManager.undo()
            #expect(store.project.clips.count == 100)
            let undone = ContinuousClock.now
            store.markMoment(hit)
            let range = try #require(store.exportRange)
            #expect(range == 101..<101.5)
            let calls = Mutex(0)
            let destination = f.root.appending(path: "excerpt-\(returning).mp4")
            try await HardwareExporter.export(project: store.project, resolveURL: { id in
                calls.withLock { $0 += 1 }
                return resolve(id)
            }, codec: .h264, canvas: .square1x1, fps: .fps30, destinationURL: destination, range: range) { _,_ in }
            let done = ContinuousClock.now
            let duration = try await AVURLAsset(url: destination).load(.duration)
            #expect(abs(duration.seconds - 0.5) < 0.005)
            #expect(calls.withLock { $0 } == 1)
            print("Jobs returning=\(returning) \(start.duration(to: opened)) \(opened.duration(to: marked)) \(marked.duration(to: found)) \(found.duration(to: undone)) \(undone.duration(to: done)) resolutions=\(calls.withLock { $0 })")
            #expect(store.flush())
        }
    }
}
