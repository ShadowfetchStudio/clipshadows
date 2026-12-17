import AVFoundation
import CoreImage
import Foundation
import Testing
@testable import ClipShadows

@Suite(.serialized, .hangGuard) @MainActor
struct PlaybackDeliveryTests {
    @Test func emptyLaunchNeedsNoPlayerClock() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let editor = EditorStore(root: fixture.root)
        editor.pause()
        editor.seek(to: 0)
        editor.schedulePreviewRebuild()
        #expect(editor.playbackObservers == nil)
        #expect(editor.rebuildTask == nil)
        editor.makeProject(Fixture.project())
        let first = try #require(editor.playbackObservers)
        editor.schedulePreviewRebuild()
        #expect(first === editor.playbackObservers)
        editor.rebuildTask?.cancel()
    }

    @Test func missingPreviewDoesNotStartShuttling() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let editor = EditorStore(root: fixture.root, previewEnabled: true)
        editor.edit("Setup", preview: false) { $0 = Fixture.project() }
        editor.seek(to: 2)
        editor.shuttle(forward: true)
        #expect(!editor.isPlaying)
        editor.shuttle(forward: false)
        #expect(editor.shuttleRate == 0)
        #expect(editor.playhead == 2)
    }

    @Test func missingSourceCanBeRestoredAfterPreviewFailure() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let editor = EditorStore(root: fixture.root)
        let picture = try fixture.still("Return", color: .red)
        var project = ClipProject()
        project.mediaPool = [picture]
        project.append(picture)
        editor.makeProject(project)
        await editor.rebuildTask?.value
        #expect(!editor.canPlayPreview)
        #expect(editor.errorBanner != nil)
        editor.errorBanner = nil
        try FileManager.default.copyItem(at: fixture.root.appending(path: picture.relativePath),
                                         to: editor.mediaDir.appending(path: picture.relativePath))
        editor.schedulePreviewRebuild()
        await editor.rebuildTask?.value
        #expect(editor.canPlayPreview)
        #expect(editor.errorBanner == nil)
    }

    @Test func reverseSurvivesRebuildAndStopsAtStart() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let editor = EditorStore(root: fixture.root, previewEnabled: true)
        let picture = try fixture.still("Sky", color: .red)
        await editor.importFiles([fixture.root.appending(path: picture.relativePath)], addToTimeline: true)
        await editor.rebuildTask?.value
        let old = try #require(editor.player.currentItem)
        editor.seek(to: 1.5)
        editor.shuttle(forward: false)
        editor.schedulePreviewRebuild()
        await editor.rebuildTask?.value
        let current = try #require(editor.player.currentItem)
        #expect(old !== current)
        NotificationCenter.default.post(name: .AVPlayerItemDidPlayToEndTime, object: old)
        #expect(editor.shuttleRate == -1)
        #expect(editor.player.rate <= 0)
        NotificationCenter.default.post(name: .AVPlayerItemDidPlayToEndTime, object: current)
        #expect(editor.playhead == 0)
        #expect(!editor.isPlaying)
        #expect(editor.reverseTask == nil)
        #expect(editor.player.rate == 0)
    }

    @Test func deliverySummaryUsesOnlyOverlappingContent() {
        var project = Fixture.project()
        project.clips[0].muted = true
        project.captions = [CaptionCue(id: UUID(), text: "Title", startTime: 5, endTime: 6)]
        let early = ExportWindow(project: project, range: 0..<5, fps: .fps24)
        #expect(!early.hasAudio)
        #expect(!early.hasCaptions)
        let late = ExportWindow(project: project, range: 5..<6, fps: .fps24)
        #expect(late.hasAudio)
        #expect(late.hasCaptions)
        project.clips[1].volume = 0
        let silent = ExportWindow(project: project, range: 6..<7, fps: .fps24)
        #expect(!silent.hasAudio)
        #expect(!silent.hasCaptions)
        let crossRate = ExportWindow(project: project, range: (3.0/30)..<(14.0/30), fps: .fps24)
        #expect(crossRate.duration == 0.375)
    }

    @Test func sidecarMatchesMovieAtDifferentExportRate() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let suite = "PairedDelivery-" + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let editor = EditorStore(root: fixture.root, previewEnabled: false, exportDefaults: defaults)
        let picture = try fixture.still("Sky", color: .blue)
        await editor.importFiles([fixture.root.appending(path: picture.relativePath)], addToTimeline: true)
        editor.edit("Captions") {
            $0.fps = .fps30
            $0.captions = [
                CaptionCue(id: UUID(), text: "Lead", startTime: 0.09, endTime: 0.099),
                CaptionCue(id: UUID(), text: "Body", startTime: 0.15, endTime: 0.8)
            ]
        }
        let movie = fixture.root.appending(path: "marked.mp4")
        let sidecar = fixture.root.appending(path: "marked.srt")
        let job = EditorStore.ExportJob(url: movie, codec: .h264, canvas: .hd1080p16x9, fps: .fps24, replace: false)
        editor.startExport([job], burnCaptions: false, range: (3.0/30)..<(14.0/30), sidecar: sidecar)
        await editor.exportTask?.value
        #expect(editor.errorBanner == nil)
        let duration = try await AVURLAsset(url: movie).load(.duration)
        #expect(abs(duration.seconds - 0.375) < 0.001)
        let cues = try SubtitleFile.parse(String(contentsOf: sidecar, encoding: .utf8))
        #expect(cues.map(\.text) == ["Lead", "Body"])
        #expect(cues.map(\.startTime) == [0.007, 0.067])
        #expect(cues.map(\.endTime) == [0.016, 0.375])
        editor.saveProject()
        #expect(editor.lastExport == [movie, sidecar])
        let reopened = EditorStore(root: fixture.root, previewEnabled: false, exportDefaults: defaults)
        #expect(reopened.project.id == editor.project.id)
        #expect(reopened.lastExport == [movie, sidecar])
        // Cancelling another delivery before it publishes must not erase this shortcut.
        reopened.startExport([job], burnCaptions: false, range: nil, sidecar: nil)
        reopened.cancelExport()
        await reopened.exportTask?.value
        #expect(reopened.lastExport == [movie, sidecar])
    }
}
