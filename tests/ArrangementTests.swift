import Foundation
import Testing
@testable import ClipShadows

@Suite(.hangGuard)
struct ArrangementTests {
    @Test func photosCanBeExtendedButMoviesStayWithinSourceHandles() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let library = try ProjectLibrary(root: fixture.root)
        var p = Fixture.project(count: 1)
        let movie = p.clips[0]
        p.trim(movie.id, edge: .end, to: 40)
        #expect(p.clips[0].sourceEnd == 10)
        let image = try fixture.still("photo", color: .red)
        p.mediaPool.append(image)
        let still = p.append(image)
        p.trim(still.id, edge: .end, to: 20)
        #expect(p.clips[1].timelineEnd == 20)
        p.trim(movie.id, edge: .end, to: 4)
        p.trim(still.id, edge: .start, to: 2)
        #expect(p.clips[1].timelineStart == 4)
        #expect(p.clips[1].timelineEnd == 20)
        let saved = try library.create(p)
        #expect(try library.open(saved.url).project.clips == p.clips)
    }

    @Test @MainActor func photoDurationShiftsOnlyTheSameLaneAndSurvivesRelink() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let editor = EditorStore(root: fixture.root, previewEnabled: false)
        let still = try fixture.still("still", color: .blue)
        let replacement = try fixture.still("alternative", color: .red)
        await editor.importFiles([fixture.root.appending(path: still.relativePath)], addToTimeline: true)
        let asset = try #require(editor.project.mediaPool.first)
        let id = try #require(editor.selectedClipId)
        editor.appendToTimeline(media: asset)
        editor.appendToTimeline(media: asset, trackOverride: .videoOverlay)
        editor.setPhotoDuration(id, seconds: 7.5)
        #expect(editor.project.clips.map(\.timelineStart) == [0, 7.5, 0])
        #expect(editor.project.mediaPool.first?.duration == 5)
        await editor.relink(asset, to: fixture.root.appending(path: replacement.relativePath))
        #expect(editor.errorBanner == nil)
        #expect(editor.project.mediaPool.first?.name == "alternative")
        #expect(editor.flush())
        let saved = EditorStore(root: fixture.root, previewEnabled: false)
        #expect(saved.project.clips[0].timelineDuration == 7.5)
        editor.undoManager.undo()
        editor.undoManager.undo()
        #expect(editor.project.clips[1].timelineStart == 5)
    }

    @Test @MainActor func adjacentSwapPreservesGapsOtherLanesAndLinkedCues() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let editor = EditorStore(root: fixture.root, previewEnabled: false)
        editor.edit("Setup") { project in
            project = Fixture.project(count: 3)
            project.clips[0].sourceEnd = 5
            project.clips[2].track = .videoOverlay
            project.captions = [
                CaptionCue(id: UUID(), text: "One", startTime: 1, endTime: 2, linkedClipID: project.clips[0].id),
                CaptionCue(id: UUID(), text: "Manual", startTime: 3, endTime: 4),
                CaptionCue(id: UUID(), text: "Two", startTime: 5, endTime: 7, linkedClipID: project.clips[1].id)
            ]
        }
        let old = editor.project
        editor.focus(old.clips[0], at: 1)
        #expect(!editor.canReorder(forward: false))
        editor.reorderSelected(forward: true)
        #expect(editor.project.clips.map(\.timelineStart) == [7, 0, 10])
        #expect(editor.project.clips[0].timelineEnd == 10)
        #expect(editor.project.captions.map(\.startTime) == [0, 3, 8])
        #expect(editor.playhead == 8)
        #expect(editor.flush())
        editor.undoManager.undo()
        #expect(editor.project.clips == old.clips)
        #expect(editor.project.captions == old.captions)
        #expect(editor.playhead == 1)
    }

    @Test @MainActor func detachedAudioStaysInSyncAndNeverOverwritesAnotherClip() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let editor = EditorStore(root: fixture.root, previewEnabled: false)
        editor.edit("Setup") { project in
            project = Fixture.project(count: 2)
            project.clips[0].speed = 2
            project.clips[0].volume = 0.75
            project.clips[1].track = .audioVoice
            project.clips[1].timelineStart = 1
            project.captions = [CaptionCue(id: UUID(), text: "Line", startTime: 0, endTime: 1,
                                           linkedClipID: project.clips[0].id)]
        }
        let original = editor.project.clips[0]
        editor.selectClip(original.id)
        editor.detachAudio()
        let sound = try #require(editor.selectedClip)
        #expect(sound.track == .audioMusic)
        #expect(sound.timelineStart == original.timelineStart && sound.timelineDuration == 2.5)
        #expect(sound.sourceStart == original.sourceStart && sound.volume == original.volume)
        #expect(editor.project.clips[0].muted)
        #expect(editor.project.captions[0].linkedClipID == sound.id)
        editor.selectClip(original.id)
        editor.selectedClip?.muted = false
        editor.detachAudio()
        #expect(editor.errorBanner != nil)
        #expect(editor.project.clips.count == 3)
        editor.undoManager.undo()
        editor.undoManager.undo()
        #expect(editor.project.clips[0] == original)
        #expect(editor.project.captions[0].linkedClipID == original.id)
    }
}
