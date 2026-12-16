import AVFoundation
import CoreImage
import Foundation
import Testing
@testable import ClipShadows

@Suite(.serialized, .hangGuard)
struct RangeTests {
    @Test @MainActor func pointsStayInBoundsAndResetForANewProject() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let editor = EditorStore(root: fixture.root, previewEnabled: false)
        editor.edit("Setup") { $0 = Fixture.project() }
        editor.seek(to: 1.999)
        editor.markIn()
        editor.seek(to: 6.004)
        editor.markOut()
        #expect(editor.exportRange == 2.0..<6.0)
        editor.selectClip(editor.project.clips[1].id)
        editor.deleteSelectedClip()
        #expect(editor.exportRange == 2.0..<5.0)
        editor.seek(to: 1)
        editor.markOut()
        #expect(editor.exportRange == 0.0..<1.0)
        editor.seek(to: 3)
        editor.markIn()
        #expect(editor.exportRange == 3.0..<5.0)
        editor.selectClip(editor.project.clips[0].id)
        editor.markClip()
        #expect(editor.exportRange == 0.0..<5.0)
        editor.newProject(named: "New selection", canvas: .square1x1, fps: .fps30)
        #expect(editor.exportRange == nil)
    }

    @Test func selectedSubtitlesClipAndStartAtZero() throws {
        var p = ClipProject()
        p.captions = [
            CaptionCue(id: UUID(), text: "Before", startTime: 0, endTime: 1),
            CaptionCue(id: UUID(), text: "First", startTime: 1, endTime: 3),
            CaptionCue(id: UUID(), text: "Second", startTime: 3.25, endTime: 5),
            CaptionCue(id: UUID(), text: "After", startTime: 4, endTime: 6)
        ]
        let selected = p.captions(in: 2..<4)
        #expect(selected.map(\.text) == ["First", "Second"])
        #expect(selected.map(\.startTime) == [0, 1.25])
        #expect(selected.map(\.endTime) == [1, 2])
        for format in SubtitleFile.Format.allCases {
            let text = try SubtitleFile.serialize(selected, as: format)
            #expect(try SubtitleFile.parse(text).map(\.startTime) == [0, 1.25])
        }
        #expect(p.captions(in: nil) == p.captions)
        #expect(p.captions.count == 4)
    }

    @Test func nonzeroRangeStartsMidDissolveAndKeepsItsAudio() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let red = try fixture.still("first", color: .red)
        let blue = try fixture.still("second", color: .blue)
        let sound = try fixture.tone("score", duration: 4, silence: 0..<2)
        var p = ClipProject()
        p.mediaPool = [red, blue, sound]
        p.append(red)
        p.append(blue)
        p.append(sound)
        p.clips[1].transitionIn = .crossDissolve
        p.clips[1].transitionDuration = 1
        let url = fixture.root.appending(path: "selection.mp4")
        try await HardwareExporter.export(project: p, resolveURL: fixture.resolver(p),
                                          codec: .h264, canvas: .square1x1, fps: .fps30,
                                          destinationURL: url, range: 2.5..<3.5) { _, _ in }
        let movie = AVURLAsset(url: url)
        #expect(abs(try await movie.load(.duration).seconds - 1) < 0.005)
        let frames = AVAssetImageGenerator(asset: movie)
        frames.requestedTimeToleranceBefore = .zero
        frames.requestedTimeToleranceAfter = .zero
        let first = try await frames.image(at: .zero)
        let pixel = RenderTests.pixel(CIImage(cgImage: first.image), x: 100, y: 100)
        #expect(pixel[0] > 60 && pixel[2] > 60)
        let last = try await frames.image(at: CMTime(value: 29, timescale: 30))
        let bluePixel = RenderTests.pixel(CIImage(cgImage: last.image), x: 100, y: 100)
        #expect(bluePixel[0] < 30 && bluePixel[2] > 215)
        let audio = try await AudioAnalysis.scan(url, start: 0, end: 1, waveformOnly: true)
        #expect(audio.peaks.filter { $0 > 0.05 }.count >= 45)
    }

    @Test func rangeAfterTheLastSoundStillExports() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let red = try fixture.still("picture", color: .red)
        let sound = try fixture.tone("intro", duration: 0.5)
        var draft = ClipProject()
        draft.mediaPool = [red, sound]
        draft.append(red)
        draft.append(sound)
        draft.append(sound, on: .audioMusic)
        draft.clips[2].timelineStart = 1.5
        let p = draft
        // Picture only before the music, then a stretch with no sound at all, then the music.
        for (name, range, audible) in [("quiet", 0.6..<1.4, false), ("music", 1.2..<1.8, true)] {
            let url = fixture.root.appending(path: name + ".mp4")
            try await HardwareExporter.export(project: p, resolveURL: fixture.resolver(p), codec: .h264,
                                              canvas: .square1x1, fps: .fps30, destinationURL: url,
                                              range: range) { _, _ in }
            let movie = AVURLAsset(url: url)
            #expect(abs(try await movie.load(.duration).seconds - (range.upperBound - range.lowerBound)) < 0.04)
            let frame = try await AVAssetImageGenerator(asset: movie).image(at: .zero)
            #expect(RenderTests.pixel(CIImage(cgImage: frame.image), x: 540, y: 540)[0] > 210)
            // Both carry a stereo track. The quiet excerpt's track is silent for its whole length.
            let audio = try #require(try await movie.loadTracks(withMediaType: .audio).first, "\(name)")
            #expect(abs(try await audio.load(.timeRange).duration.seconds - (range.upperBound - range.lowerBound)) < 0.04)
            if !audible {
                let level = try await AudioAnalysis.scan(url, start: 0, end: 0.8, waveformOnly: true)
                #expect(!level.peaks.isEmpty && level.peaks.allSatisfy { $0 < 0.001 })
            }
            if audible {
                let level = try await AudioAnalysis.scan(url, start: 0, end: 0.6, waveformOnly: true)
                let half = level.peaks.count / 2
                #expect(level.peaks[..<(half - 2)].allSatisfy { $0 < 0.02 })
                #expect(level.peaks[(half + 2)...].allSatisfy { $0 > 0.05 })
            }
        }
    }

    @Test func selectionWorksWithVideoSamplesAndRejectsAnInvalidRange() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let first = try await fixture.video("red", color: .red, frames: 12)
        let second = try await fixture.video("blue", color: .blue, frames: 12)
        var draft = ClipProject()
        draft.mediaPool = [first, second]
        draft.append(first)
        draft.append(second)
        let p = draft
        let url = fixture.root.appending(path: "short.mp4")
        await #expect(throws: EditorError.self) {
            try await HardwareExporter.export(project: p, resolveURL: fixture.resolver(p), codec: .h264,
                                              canvas: .hd1080p16x9, fps: .fps30, destinationURL: url,
                                              range: 2..<3) { _, _ in }
        }
        #expect(!FileManager.default.fileExists(atPath: url.path))
        try await HardwareExporter.export(project: p, resolveURL: fixture.resolver(p), codec: .h264,
                                          canvas: .hd1080p16x9, fps: .fps30, destinationURL: url,
                                          range: 0.4..<0.7) { _, _ in }
        let movie = AVURLAsset(url: url)
        #expect(abs(try await movie.load(.duration).seconds - 0.3) < 0.005)
        let start = try await AVAssetImageGenerator(asset: movie).image(at: .zero)
        let pixel = RenderTests.pixel(CIImage(cgImage: start.image), x: 100, y: 100)
        #expect(pixel[0] < 30 && pixel[2] > 215)
    }

    @Test func crossRateRangeEndsOnWholeExportFrames() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let red = try await fixture.video("red", color: .red, frames: 30)
        var draft = ClipProject()
        draft.fps = .fps30
        draft.mediaPool = [red]
        draft.append(red)
        let p = draft
        // Marks on the 30 fps grid: frames 3 to 14. At 24 fps that is 2.4 to 11.2 frames.
        let marked = 3.0 / 30 ..< 14.0 / 30
        let snapped = try #require(ExportRange.snap(marked, fps: 24, duration: p.totalDuration))
        #expect(abs(snapped.lowerBound - 2.0 / 24) < 1e-9 && abs(snapped.upperBound - 11.0 / 24) < 1e-9)
        let url = fixture.root.appending(path: "cross.mp4")
        try await HardwareExporter.export(project: p, resolveURL: fixture.resolver(p), codec: .h264,
                                          canvas: .square1x1, fps: .fps24, destinationURL: url,
                                          range: marked) { _, _ in }
        let movie = AVURLAsset(url: url)
        let track = try #require(try await movie.loadTracks(withMediaType: .video).first)
        let reader = try AVAssetReader(asset: movie)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
        reader.add(output)
        #expect(reader.startReading())
        var stamps: [Double] = []
        let reads = SampleReads("range")
        while let sample = await reads.next(output) {
            if sample.numSamples > 0 { stamps.append(sample.presentationTimeStamp.seconds) }
        }
        // The writer keeps source times behind an edit list, so compare against the first frame.
        #expect(stamps.count == 9)
        let delivery = ExportWindow(project: p, range: marked, fps: .fps24)
        #expect(delivery.frameCount == stamps.count)
        let single = delivery.estimatedBytes(codec: .h264, canvas: .socialVertical9x16, batch: false)
        let batch = delivery.estimatedBytes(codec: .h264, canvas: .socialVertical9x16, batch: true)
        #expect(batch == single + delivery.estimatedBytes(codec: .hevc, canvas: .uhd4K16x9, batch: false))
        let origin = stamps.min() ?? 0
        for (i, time) in stamps.sorted().enumerated() { #expect(abs(time - origin - Double(i) / 24) < 0.001, "frame \(i)") }
        #expect(abs(try await movie.load(.duration).seconds - 9.0 / 24) < 0.001)
        #expect(abs(try await track.load(.timeRange).duration.seconds - 9.0 / 24) < 0.001)
    }

    @Test @MainActor func retimedClipMarksWholeFrames() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let editor = EditorStore(root: fixture.root, previewEnabled: false)
        editor.edit("Setup") {
            $0 = Fixture.project(count: 1)
            $0.clips[0].speed = 0.7
            $0.clips[0].timelineStart = 1.0 / 30
        }
        let clip = try #require(editor.project.clips.first)
        #expect(abs(clip.timelineEnd * 30 - (clip.timelineEnd * 30).rounded()) > 0.1)
        editor.selectClip(clip.id)
        editor.markClip()
        let range = try #require(editor.exportRange)
        for bound in [range.lowerBound, range.upperBound] {
            #expect(abs(bound * 30 - (bound * 30).rounded()) < 1e-9)
        }
        #expect(range.upperBound <= editor.project.totalDuration)
        #expect(range.upperBound > clip.timelineEnd - 1.0 / 30)
    }

    @Test func snappingKeepsAtLeastOneFrameAndStaysInside() throws {
        #expect(ExportRange.snap(0.0 ..< 0.001, fps: 30, duration: 2) == 0.0 ..< 1.0 / 30)
        let end = try #require(ExportRange.snap(1.99 ..< 2.0, fps: 24, duration: 2))
        #expect(end.upperBound == 2 && end.lowerBound == 48.0 / 24 - 1.0 / 24)
        #expect(ExportRange.snap(1e50..<1e51, fps: 30, duration: 2) == nil)
        #expect(ExportRange.snap(0..<1, fps: 30, duration: .infinity) == nil)
        let partial = try #require(ExportRange.snap(0.5 ..< 1.01, fps: 30, duration: 1.01))
        #expect(partial.upperBound == 1.0)
        #expect(ExportRange.snap(0 ..< 1, fps: 30, duration: 0) == nil)
    }

    /// X marks the shot under the playhead, as Final Cut Pro does, even when another shot was
    /// selected when the project opened. Off every clip it falls back to the selection.
    @Test @MainActor func markClipFollowsThePlayheadAcrossRetimedShots() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let editor = EditorStore(root: fixture.root, previewEnabled: false)
        editor.edit("Setup") {
            $0 = Fixture.project(count: 3)
            // Shot 2 is retimed so both of its edges fall between frames.
            $0.clips[1].speed = 0.7
            $0.clips[2].timelineStart = $0.clips[1].timelineEnd
            var music = $0.clips[0]
            music.id = UUID()
            music.track = .audioMusic
            music.sourceEnd = 9.5
            $0.clips.append(music)
        }
        let shots = editor.project.clips
        func marks(_ clip: TimelineClip) -> Range<Double>? {
            ExportRange.snap(clip.timelineStart..<clip.timelineEnd, fps: 30, duration: editor.project.totalDuration)
        }
        // A project opens with its first clip selected. Play into shot 3 and press X.
        editor.selectClip(shots[0].id)
        editor.seek(to: shots[2].timelineStart + 1.5)
        editor.isPlaying = true
        editor.markClip()
        #expect(editor.exportRange == marks(shots[2]))
        #expect(editor.selectedClipId == shots[2].id, "the highlighted clip is the marked clip")
        #expect(editor.isPlaying, "marking does not stop playback")
        editor.pause()

        // Inside the retimed shot the marks cover whole frames of its span.
        editor.seek(to: shots[1].timelineStart + 2)
        editor.markClip()
        let retimed = try #require(editor.exportRange)
        #expect(retimed == marks(shots[1]))
        for bound in [retimed.lowerBound, retimed.upperBound] {
            #expect(abs(bound * 30 - (bound * 30).rounded()) < 1e-9)
        }

        // At a cut the incoming shot is under the playhead.
        editor.seek(to: shots[1].timelineStart)
        editor.markClip()
        #expect(editor.exportRange == marks(shots[1]))
        editor.seek(to: shots[2].timelineStart)
        editor.markClip()
        #expect(editor.exportRange == marks(shots[2]))

        // The main video track wins over overlapping sound unless the sound is selected.
        editor.seek(to: 2)
        editor.markClip()
        #expect(editor.exportRange == marks(shots[0]))
        editor.selectClip(shots[3].id)
        editor.markClip()
        #expect(editor.exportRange == marks(shots[3]))
        #expect(editor.selectedClipId == shots[3].id)

        // At the very end no clip is under the playhead. Use the selection.
        editor.selectClip(shots[1].id)
        editor.seek(to: editor.project.totalDuration)
        #expect(editor.playhead == editor.project.totalDuration)
        editor.markClip()
        #expect(editor.exportRange == marks(shots[1]))
        #expect(editor.selectedClipId == shots[1].id)

        // With nothing selected and no clip under the playhead there is nothing to mark.
        editor.exportRange = nil
        editor.selectClip(nil)
        #expect(editor.clipRangeTarget == nil)
        editor.markClip()
        #expect(editor.exportRange == nil)
    }
}
