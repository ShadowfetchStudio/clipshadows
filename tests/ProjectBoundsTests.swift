import CoreImage
import Foundation
import Testing
@testable import ClipShadows

@Suite(.hangGuard)
struct ProjectBoundsTests {
    private let limit = ClipProject.maximumDuration

    @Test @MainActor func captionsRemainSaveableAtLastFrame() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let editor = EditorStore(root: fixture.root, previewEnabled: false)
        editor.edit("Setup") {
            $0.captions = [CaptionCue(id: UUID(), text: "End", startTime: limit - 4, endTime: limit)]
        }
        editor.seek(to: limit)
        editor.addManualCaption()
        var cue = try #require(editor.selectedCaption)
        #expect(cue.startTime == limit - editor.project.frameDuration)
        #expect(cue.endTime == limit)
        cue.startTime = limit + 2
        cue.endTime = limit + 4
        editor.selectedCaption = cue
        let moved = try #require(editor.selectedCaption)
        #expect(moved.startTime == limit - 2 && moved.endTime == limit)
        var invalid = moved
        invalid.startTime = .infinity
        editor.selectedCaption = invalid
        #expect(editor.selectedCaption == moved)
        try #require(editor.library).validate(editor.project)
    }

    @Test @MainActor func editingOnlyTheOutPointKeepsTheInPoint() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let editor = EditorStore(root: fixture.root, previewEnabled: false)
        editor.edit("Setup") {
            $0.captions = [CaptionCue(id: UUID(), text: "End", startTime: 1, endTime: 4)]
        }
        editor.selectCaption(editor.project.captions[0].id)
        editor.selectedCaption?.endTime = limit + 100
        #expect(editor.selectedCaption?.startTime == 1)
        #expect(editor.selectedCaption?.endTime == limit)
    }

    @Test func splitStillCanBeExtendedToTheProjectLimit() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let library = try ProjectLibrary(root: fixture.root)
        var project = Fixture.project(count: 1)
        project.mediaPool[0].kind = .image
        project.mediaPool[0].hasAudio = false
        project.clips[0].speed = 4
        let id = project.clips[0].id
        var extended = project.clips[0]
        extended.sourceEnd = extended.sourceStart + limit * extended.speed
        project.updateClip(extended)
        #expect(project.totalDuration == limit)
        try library.validate(project)
        project.trim(id, edge: .end, to: limit)
        try library.validate(project)
    }

    @Test @MainActor func rejectedEditRestoresSelection() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let editor = EditorStore(root: fixture.root, previewEnabled: false)
        editor.edit("Setup") { $0 = Fixture.project(count: 1) }
        let previous = editor.project
        editor.selectClip(previous.clips[0].id)
        editor.edit("Append") {
            $0.clips[0].timelineStart = limit - 5
            let next = $0.append(previous.mediaPool[0])
            editor.selectClip(next.id)
        }
        #expect(editor.project == previous)
        #expect(editor.selectedClipId == previous.clips[0].id)
        #expect(editor.errorBanner != nil)
    }

    @Test func movesTrimsAndRetimingRespectLastFreeFrame() {
        var project = Fixture.project()
        let id = project.clips[0].id
        project.clips[1].timelineStart = limit - 5
        project.move(id, to: limit + 1)
        #expect(project.clips[0].timelineEnd == limit - 5)
        let last = project.clips[1].id
        project.trim(last, edge: .end, to: limit + 3)
        #expect(project.clips[1].timelineEnd == limit)
        var slower = project.clips[0]
        slower.speed = 0.5
        project.updateClip(slower)
        #expect(project.totalDuration <= limit)
    }

    @Test @MainActor func importedMediaStaysAvailableWhenLaneIsFull() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let editor = EditorStore(root: fixture.root, previewEnabled: false)
        editor.edit("Setup") {
            $0 = Fixture.project(count: 1)
            $0.clips[0].timelineStart = limit - 5
        }
        let still = try fixture.still("Frame", color: .blue)
        await editor.importFiles([fixture.root.appending(path: still.relativePath)], addToTimeline: true)
        #expect(editor.project.mediaPool.count == 2)
        #expect(editor.project.clips.count == 1)
        #expect(editor.errorBanner != nil)
        try #require(editor.library).validate(editor.project)
    }

    @Test func packageRejectsExtremeStillOffsetsBeforeImport() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let library = try ProjectLibrary(root: fixture.root)
        let package = fixture.root.appending(path: "Still.clipshadows")
        let media = package.appending(path: "Media")
        try FileManager.default.createDirectory(at: media, withIntermediateDirectories: true)
        let still = try fixture.still("Frame", color: .blue)
        try FileManager.default.copyItem(at: fixture.root.appending(path: still.relativePath),
                                         to: media.appending(path: still.relativePath))
        var project = ClipProject()
        project.mediaPool = [still]
        project.append(still)
        project.clips[0].sourceStart = 1e15
        project.clips[0].sourceEnd = 1e15 + 1
        try ProjectLibrary.encoded(project).write(to: package.appending(path: "project.json"))
        await #expect(throws: EditorError.self) { try await ProjectPackage.read(package, into: library) }
        #expect(try library.list().isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(atPath: library.media.path).isEmpty)
    }

    @Test func automaticNamesSkipDanglingLinksAndFitLongStems() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let file = fixture.root.appending(path: "clip.srt")
        try FileManager.default.createSymbolicLink(at: file, withDestinationURL: fixture.root.appending(path: "absent"))
        #expect(ExportDestination.available(file).lastPathComponent == "clip 2.srt")
        let long = fixture.root.appending(path: String(repeating: "a", count: 251) + ".srt")
        try Data().write(to: long)
        let next = ExportDestination.available(long)
        #expect(next.lastPathComponent.utf8.count <= 255)
        #expect(next.lastPathComponent.hasSuffix(" 2.srt"))
        try Data().write(to: next, options: .withoutOverwriting)
    }
}
