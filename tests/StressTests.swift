import AVFoundation
import CoreImage
import Darwin
import Foundation
import Synchronization
import Testing
@testable import ClipShadows

/// Large generated projects, fuzzing and crash checks for stress runs. Every test is off by default
/// and names the variable that enables it. CS_STRESS=1 runs the large project; CS_STRESS_CLIPS
/// (default 5000) changes its size. Times and memory are printed for comparison
/// between builds on the same Mac. Only correctness is asserted, so slow machines still pass.
@Suite(.serialized, .timeLimit(.minutes(20)))
@MainActor
struct StressTests {
    private static var footprintMiB: Double {
        var info = rusage_info_v4()
        let ok = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(getpid(), RUSAGE_INFO_V4, $0) }
        }
        return ok == 0 ? Double(info.ri_phys_footprint) / 1_048_576 : -1
    }

    private static func summary(_ samples: [Duration]) -> String {
        let ms = samples.map { Double($0.components.attoseconds) / 1e15 + Double($0.components.seconds) * 1000 }.sorted()
        guard !ms.isEmpty else { return "none" }
        func at(_ q: Double) -> Double { ms[min(ms.count - 1, Int(Double(ms.count - 1) * q))] }
        return String(format: "median %.2f ms, p95 %.2f ms, max %.2f ms over %d", at(0.5), at(0.95), ms.last!, ms.count)
    }

    /// Thousands of two-second shots over more than two hours, with music, captions and markers.
    /// Covers save and reopen, rapid edits with undo and redo, X at many playhead positions,
    /// Find with words in any order, composition and a decoded export near the end.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["CS_STRESS"] == "1"))
    func thousandsOfClipsOverHours() async throws {
        let count = max(100, Int(ProcessInfo.processInfo.environment["CS_STRESS_CLIPS"] ?? "") ?? 5000)
        let clock = ContinuousClock()
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        print("Stress footprint at start: \(Self.footprintMiB) MiB")
        let editor = EditorStore(root: fixture.root, previewEnabled: false)
        let video = try await fixture.video("Sky", color: .blue, frames: 60)
        let tone = try fixture.tone("Score", duration: 6)
        for asset in [video, tone] {
            try FileManager.default.copyItem(at: fixture.root.appending(path: asset.relativePath),
                                             to: editor.mediaDir.appending(path: asset.relativePath))
        }
        var p = ClipProject()
        p.canvas = .hd1080p16x9
        p.fps = .fps30
        p.mediaPool = [video, tone]
        var built = clock.now
        for i in 0..<count {
            var clip = TimelineClip(id: UUID(), mediaId: video.id, name: "Scene \(i / 10) take \(i % 10)", track: .videoMain,
                                    timelineStart: Double(i) * 2, sourceStart: 0, sourceEnd: 2)
            if i.isMultiple(of: 7) { clip.name += " harbor light" }
            p.clips.append(clip)
        }
        for i in 0..<(count / 3) {
            p.clips.append(TimelineClip(id: UUID(), mediaId: tone.id, name: "Score \(i)", track: .audioMusic,
                                        timelineStart: Double(i) * 6, sourceStart: 0, sourceEnd: 6))
        }
        p.captions = (0..<(count / 2)).map {
            CaptionCue(id: UUID(), text: "Line \($0) the light on the harbor", startTime: Double($0) * 4, endTime: Double($0) * 4 + 1.5)
        }
        p.markers = (0..<(count / 10)).map { TimelineMarker(time: Double($0) * 20 + 0.5, name: "Chapter \($0)") }
        let duration = p.totalDuration
        #expect(duration == Double(count) * 2)
        print("Stress project: \(p.clips.count) clips, \(p.captions.count) captions, \(p.markers.count) markers, \(duration / 3600) h, generated in \(built.duration(to: clock.now))")

        built = clock.now
        editor.makeProject(p)
        #expect(editor.flush())
        let url = try #require(editor.revision?.url)
        let bytes = try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int ?? 0
        print("Stress create and save: \(built.duration(to: clock.now)), \(bytes / 1024) KiB on disk")
        let reopen = clock.now
        editor.openProject(url)
        #expect(editor.errorBanner == nil)
        #expect(editor.project.clips == p.clips && editor.project.captions == p.captions && editor.project.markers == p.markers)
        print("Stress reopen: \(reopen.duration(to: clock.now)); footprint \(Self.footprintMiB) MiB")

        // Rapid edits: split, ripple delete and rename at spread-out positions, then undo all and redo all.
        let original = editor.project
        var edits: [Duration] = []
        var generator = SystemRandomNumberGenerator()
        let rounds = 60
        var recorded = 0
        for round in 0..<rounds {
            let before = editor.project
            let time = Double.random(in: 1..<(duration - 1), using: &generator).rounded(.down) + 0.5
            let start = clock.now
            switch round % 3 {
            case 0:
                editor.seek(to: time)
                editor.splitSelectedOrPlayhead()
            case 1:
                editor.seek(to: time)
                editor.selectClip(editor.project.clipUnderPlayhead(at: time, selected: nil)?.id)
                editor.deleteSelectedClip()
            default:
                editor.edit("Rename") { $0.name = "Stress \(round)" }
            }
            edits.append(start.duration(to: clock.now))
            if editor.project != before { recorded += 1 }
        }
        #expect(editor.project != original)
        let edited = editor.project
        var undos: [Duration] = []
        while editor.undoManager.canUndo {
            let start = clock.now
            editor.undoManager.undo()
            undos.append(start.duration(to: clock.now))
        }
        #expect(recorded > rounds / 2 && undos.count == recorded)
        #expect(editor.project.clips == original.clips && editor.project.name == original.name)
        var redos: [Duration] = []
        while editor.undoManager.canRedo {
            let start = clock.now
            editor.undoManager.redo()
            redos.append(start.duration(to: clock.now))
        }
        #expect(editor.project.clips == edited.clips && editor.project.name == edited.name)
        print("Stress edits: \(Self.summary(edits)); undo: \(Self.summary(undos)); redo: \(Self.summary(redos)); footprint \(Self.footprintMiB) MiB")

        // X marks the clip under the playhead, whole frames, at many positions.
        let marking = editor.project
        var marks: [Duration] = []
        for _ in 0..<500 {
            let time = Double.random(in: 0..<(marking.totalDuration - 0.1), using: &generator)
            editor.seek(to: time)
            let expected = try #require(marking.clipUnderPlayhead(at: editor.playhead, selected: editor.selectedClipId))
            let start = clock.now
            editor.markClip()
            marks.append(start.duration(to: clock.now))
            let range = try #require(editor.exportRange)
            #expect(editor.selectedClipId == expected.id)
            #expect(abs(range.lowerBound - expected.timelineStart) < 1.0 / 30 + 0.0001)
            #expect(abs(range.upperBound - expected.timelineEnd) < 1.0 / 30 + 0.0001)
        }
        print("Stress X: \(Self.summary(marks))")

        // Find in Timeline: index once, then queries with words in any order.
        let indexing = clock.now
        let index = try await MomentIndex.prepare(marking)
        print("Stress Find index (\(marking.clips.count + marking.captions.count + marking.markers.count) rows): \(indexing.duration(to: clock.now))")
        let titles = marking.clips.map(\.name) + marking.captions.map(\.text) + marking.markers.map(\.name)
        func expected(_ query: String) -> Int {
            let words = query.split(separator: " ")
            return titles.filter { title in words.allSatisfy { title.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil } }.count
        }
        var queries: [Duration] = []
        var found: [String: Int] = [:]
        for query in ["harbor light", "light harbor", "take 9 scene 42", "chapter 17", "absent words here", "l", "the"] {
            let start = clock.now
            found[query] = try await index.search(query).count
            queries.append(start.duration(to: clock.now))
            #expect(found[query] == expected(query), "\(query)")
        }
        #expect(found["harbor light"] == found["light harbor"])
        #expect(found["absent words here"] == 0)
        print("Stress Find queries: \(Self.summary(queries)); counts \(found.sorted { $0.key < $1.key })")

        // Build the whole composition and export one second near the end, then decode it.
        let compose = clock.now
        let resolver = editor.resolver(for: marking)
        let timeline = try await CompositionBuilder.build(project: marking, resolveURL: resolver,
                                                          renderSizeOverride: CGSize(width: 320, height: 180))
        #expect(abs(timeline.composition.duration.seconds - marking.totalDuration) < 0.05)
        print("Stress composition: \(compose.duration(to: clock.now)); footprint \(Self.footprintMiB) MiB")
        let movie = fixture.root.appending(path: "Tail.mp4")
        // Ripple deletes shorten the picture track, so end at its last shot.
        let lastShot = try #require(marking.clips.filter { $0.track == .videoMain }.max { $0.timelineEnd < $1.timelineEnd })
        let end = (lastShot.timelineEnd * 30).rounded(.down) / 30
        // CS_STRESS_KEEP names a folder that receives the edited project and range for StressTests/replayExport.
        if let keep = ProcessInfo.processInfo.environment["CS_STRESS_KEEP"] {
            let folder = URL(fileURLWithPath: keep, isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try JSONEncoder().encode(marking).write(to: folder.appending(path: "project.json"))
            try Data("\(end - 2) \(end - 1)".utf8).write(to: folder.appending(path: "range.txt"))
        }
        let exporting = clock.now
        let stallLimit = Duration.seconds(Int(ProcessInfo.processInfo.environment["CS_STRESS_STALL"] ?? "") ?? 120)
        try await HardwareExporter.export(project: marking, resolveURL: resolver, codec: .h264, canvas: marking.canvas,
                                          fps: marking.fps, destinationURL: movie, range: (end - 2)..<(end - 1),
                                          stallLimit: stallLimit) { _, _ in }
        print("Stress tail export: \(exporting.duration(to: clock.now))")
        let asset = AVURLAsset(url: movie)
        #expect(abs(try await asset.load(.duration).seconds - 1) < 0.005)
        let track = try #require(try await asset.loadTracks(withMediaType: .video).first)
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ])
        reader.add(output)
        #expect(reader.startReading())
        var frames = 0
        var blue = 0
        let reads = SampleReads("stress")
        while let sample = await reads.next(output) {
            frames += 1
            guard let pixels = CMSampleBufferGetImageBuffer(sample) else { continue }
            CVPixelBufferLockBaseAddress(pixels, .readOnly)
            let base = CVPixelBufferGetBaseAddress(pixels)!.assumingMemoryBound(to: UInt8.self)
            let row = CVPixelBufferGetBytesPerRow(pixels)
            let center = base + (CVPixelBufferGetHeight(pixels) / 2) * row + (CVPixelBufferGetWidth(pixels) / 2) * 4
            if center[0] > 150 && center[2] < 60 { blue += 1 }
            CVPixelBufferUnlockBaseAddress(pixels, .readOnly)
        }
        #expect(frames == 30)
        #expect(blue == frames)
        let audio = try await asset.loadTracks(withMediaType: .audio)
        #expect(audio.count == 1)
        print("Stress decoded tail: \(frames) frames, \(blue) blue at the center, \(audio.count) sound track; footprint \(Self.footprintMiB) MiB")

        // Missing media at scale: every shot shares one source. Move it away, then relink once.
        let source = try #require(editor.resolveMediaURL(for: video.id))
        let moved = fixture.root.appending(path: "Moved Sky.mov")
        try FileManager.default.moveItem(at: source, to: moved)
        let offline = fixture.root.appending(path: "Offline.mp4")
        let refusing = clock.now
        do {
            try await HardwareExporter.export(project: editor.project, resolveURL: editor.resolver(for: editor.project),
                                              codec: .h264, canvas: marking.canvas, fps: marking.fps, destinationURL: offline,
                                              range: (end - 2)..<(end - 1)) { _, _ in }
            Issue.record("An export with its only video source missing must fail.")
        } catch {
            #expect("\(error)".contains("offline"), "\(error)")
        }
        #expect(!FileManager.default.fileExists(atPath: offline.path))
        print("Stress offline export refused: \(refusing.duration(to: clock.now))")
        let relinking = clock.now
        let missing = try #require(editor.media(for: video.id))
        await editor.relink(missing, to: moved)
        #expect(editor.errorBanner == nil)
        let restored = try #require(editor.resolveMediaURL(for: video.id))
        #expect(FileManager.default.isReadableFile(atPath: restored.path))
        #expect(editor.project.clips.filter { $0.mediaId == video.id }.count == edited.clips.filter { $0.mediaId == video.id }.count)
        print("Stress relink of \(editor.project.clips.filter { $0.mediaId == video.id }.count) shots: \(relinking.duration(to: clock.now))")
        try await HardwareExporter.export(project: editor.project, resolveURL: editor.resolver(for: editor.project),
                                          codec: .h264, canvas: marking.canvas, fps: marking.fps, destinationURL: offline,
                                          range: (end - 2)..<(end - 1)) { _, _ in }
        #expect(abs(try await AVURLAsset(url: offline).load(.duration).seconds - 1) < 0.005)
        #expect(editor.flush())
        let reopened = EditorStore(root: fixture.root, previewEnabled: false)
        #expect(reopened.errorBanner == nil)
        #expect(reopened.media(for: video.id)?.relativePath == editor.media(for: video.id)?.relativePath)
        print("Stress relinked export and reopen passed; footprint \(Self.footprintMiB) MiB")
    }
    /// Exports one second from a generated timeline, sized by CS_DEEP_SHOTS shots of CS_DEEP_SECONDS
    /// each, with optional music (CS_DEEP_MUSIC=1) and captions (CS_DEEP_CAPTIONS=1), starting at
    /// CS_DEEP_AT seconds (negative counts from the end). Reports a stall after 60 seconds.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["CS_DEEP_SHOTS"] != nil))
    func deepRangeExportProbe() async throws {
        let env = ProcessInfo.processInfo.environment
        let shots = Int(env["CS_DEEP_SHOTS"] ?? "") ?? 1000
        let seconds = Int(env["CS_DEEP_SECONDS"] ?? "") ?? 2
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let video = try await fixture.video("Sky", color: .blue, frames: 30 * seconds)
        let tone = try fixture.tone("Score", duration: 6)
        var p = ClipProject()
        p.canvas = .hd1080p16x9
        p.fps = .fps30
        p.mediaPool = [video, tone]
        p.clips = (0..<shots).map {
            TimelineClip(id: UUID(), mediaId: video.id, name: "Shot \($0)", track: .videoMain,
                         timelineStart: Double($0 * seconds), sourceStart: 0, sourceEnd: Double(seconds))
        }
        var total = Double(shots * seconds)
        // CS_DEEP_LONG uses one long source of `shots` seconds with a frame every ten minutes instead:
        // "timeline" places all of it from zero, "source" places only its last 10 s at zero,
        // and "still" spans the same length with a still, so nothing reads deep source time.
        if let long = env["CS_DEEP_LONG"], !long.isEmpty {
            let url = fixture.root.appending(path: "Long.mov")
            if long != "still" { try await Self.sparseMovie(url, seconds: shots, every: 600) }
            let source = MediaAsset(id: UUID(), name: "Long", relativePath: "Long.mov", kind: .video, duration: Double(shots),
                                    width: 160, height: 90, fps: 1, hasAudio: false, addedAt: .now)
            let still = try fixture.still("Light", color: .blue)
            p.mediaPool += [source, still]
            switch long {
            case "source":
                p.clips = [TimelineClip(id: UUID(), mediaId: source.id, name: "Tail", track: .videoMain,
                                        timelineStart: 0, sourceStart: Double(shots - 10), sourceEnd: Double(shots))]
                total = 10
            case "still":
                p.clips = [TimelineClip(id: UUID(), mediaId: still.id, name: "Still", track: .videoMain,
                                        timelineStart: 0, sourceStart: 0, sourceEnd: Double(shots))]
                total = Double(shots)
            default:
                p.clips = [TimelineClip(id: UUID(), mediaId: source.id, name: "Long", track: .videoMain,
                                        timelineStart: 0, sourceStart: 0, sourceEnd: Double(shots))]
                total = Double(shots)
            }
        }
        if env["CS_DEEP_MUSIC"] == "1" {
            p.clips += (0..<Int(total / 6)).map {
                TimelineClip(id: UUID(), mediaId: tone.id, name: "Score", track: .audioMusic,
                             timelineStart: Double($0) * 6, sourceStart: 0, sourceEnd: 6)
            }
        }
        if env["CS_DEEP_CAPTIONS"] == "1" {
            p.captions = (0..<Int(total / 4)).map {
                CaptionCue(id: UUID(), text: "Line \($0)", startTime: Double($0) * 4, endTime: Double($0) * 4 + 1.5)
            }
        }
        let at = Double(env["CS_DEEP_AT"] ?? "") ?? -2
        let start = at < 0 ? total + at : at
        let root = fixture.root
        let pool = p.mediaPool
        let resolver: @Sendable (UUID) -> URL? = { id in
            pool.first { $0.id == id }.map { root.appending(path: $0.relativePath) }
        }
        let movie = fixture.root.appending(path: "Deep.mp4")
        let project = p
        let clock = ContinuousClock()
        let began = clock.now
        // Race the export against a deadline without awaiting a task that may never return.
        // CS_DEEP_STALL sets the exporter's stall limit in seconds. CS_DEEP_CANCEL cancels after that many seconds.
        let stallLimit = Duration.seconds(Int(env["CS_DEEP_STALL"] ?? "") ?? 120)
        let cancelAfter = Int(env["CS_DEEP_CANCEL"] ?? "")
        let outcome: String = await withCheckedContinuation { continuation in
            let settled = Mutex(false)
            @Sendable func settle(_ value: String) {
                if settled.withLock({ done in defer { done = true }; return !done }) { continuation.resume(returning: value) }
            }
            let export = Task.detached {
                do {
                    try await HardwareExporter.export(project: project, resolveURL: resolver, codec: .h264, canvas: project.canvas,
                                                      fps: project.fps, destinationURL: movie, range: start..<(start + 1),
                                                      stallLimit: stallLimit) { _, _ in }
                    settle("finished")
                } catch {
                    settle("failed: \(error)")
                }
            }
            if let cancelAfter {
                Task.detached {
                    try? await Task.sleep(for: .seconds(cancelAfter))
                    export.cancel()
                }
            }
            Task.detached {
                try? await Task.sleep(for: .seconds(60))
                settle("stalled")
            }
        }
        print("Deep probe \(env["CS_DEEP_LONG"] ?? "shots"): \(shots) shots x \(seconds) s (\(total / 3600) h), music \(env["CS_DEEP_MUSIC"] ?? "0"), captions \(env["CS_DEEP_CAPTIONS"] ?? "0"), range at \(start) s: \(outcome) after \(began.duration(to: clock.now))")
        #expect(outcome == "finished")
    }

    /// Re-exports a project saved by CS_STRESS_KEEP (CS_REPLAY=<folder>) with regenerated media. CS_REPLAY_DROP
    /// takes a comma list to shrink it: captions, music, far (clips more than a minute from the range).
    @Test(.enabled(if: ProcessInfo.processInfo.environment["CS_REPLAY"] != nil))
    func replayExport() async throws {
        let env = ProcessInfo.processInfo.environment
        let folder = URL(fileURLWithPath: try #require(env["CS_REPLAY"]), isDirectory: true)
        var p = try JSONDecoder().decode(ClipProject.self, from: Data(contentsOf: folder.appending(path: "project.json")))
        let bounds = try String(contentsOf: folder.appending(path: "range.txt"), encoding: .utf8).split(separator: " ").compactMap { Double($0) }
        let range = bounds[0]..<bounds[1]
        let drop = Set((env["CS_REPLAY_DROP"] ?? "").split(separator: ",").map(String.init))
        if drop.contains("captions") { p.captions = [] }
        if drop.contains("music") { p.clips.removeAll { !$0.track.isVideo } }
        if drop.contains("far") {
            p.clips.removeAll { $0.timelineEnd < range.lowerBound - 60 || $0.timelineStart > range.upperBound + 60 }
            p.captions.removeAll { $0.endTime < range.lowerBound - 60 || $0.startTime > range.upperBound + 60 }
        }
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let video = try await fixture.video("Sky", color: .blue, frames: 60)
        let tone = try fixture.tone("Score", duration: 6)
        var files: [UUID: URL] = [:]
        for asset in p.mediaPool {
            files[asset.id] = fixture.root.appending(path: (asset.kind == .video ? video : tone).relativePath)
        }
        let resolver: @Sendable (UUID) -> URL? = { [files] in files[$0] }
        let movie = fixture.root.appending(path: "Replay.mp4")
        let project = p
        let limit = Duration.seconds(Int(env["CS_DEEP_STALL"] ?? "") ?? 20)
        let clock = ContinuousClock()
        let began = clock.now
        var outcome = "finished"
        do {
            try await HardwareExporter.export(project: project, resolveURL: resolver, codec: .h264, canvas: project.canvas,
                                              fps: project.fps, destinationURL: movie, range: range, stallLimit: limit) { _, _ in }
        } catch {
            outcome = "failed: \(error)"
        }
        print("Replay \(p.clips.count) clips, \(p.captions.count) captions, \(p.totalDuration / 3600) h, range \(range), drop \(drop.sorted()): \(outcome) after \(began.duration(to: clock.now))")
        #expect(outcome == "finished")
    }

    /// A blue movie `seconds` long with one frame every `every` seconds, so hours of source take
    /// a few dozen frames to write.
    private static func sparseMovie(_ url: URL, seconds: Int, every: Int) async throws {
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.jpeg, AVVideoWidthKey: 160, AVVideoHeightKey: 90
        ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: 160, kCVPixelBufferHeightKey as String: 90
        ])
        writer.add(input)
        #expect(writer.startWriting())
        writer.startSession(atSourceTime: .zero)
        let pool = try #require(adaptor.pixelBufferPool)
        for n in stride(from: 0, to: seconds, by: every) {
            while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(2)) }
            var buffer: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
            let pixels = try #require(buffer)
            ColorPipeline.sharedCIContext.render(CIImage(color: .blue), to: pixels,
                                                 bounds: CGRect(x: 0, y: 0, width: 160, height: 90), colorSpace: VideoColor.space)
            #expect(adaptor.append(pixels, withPresentationTime: CMTime(value: Int64(n), timescale: 1)))
        }
        input.markAsFinished()
        writer.endSession(atSourceTime: CMTime(value: Int64(seconds), timescale: 1))
        await writer.finishWriting()
        #expect(writer.status == .completed)
    }

    /// Seeded semantic fuzzing of a saved project. Each round changes, removes or duplicates one
    /// value. The library must reject the file or the editor must open, index and render it.
    /// Run with CS_FUZZ=<rounds>. CS_FUZZ_SEED picks the sequence.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["CS_FUZZ"] != nil))
    func mutatedProjectsAreRejectedOrRender() async throws {
        let env = ProcessInfo.processInfo.environment
        let rounds = Int(env["CS_FUZZ"] ?? "") ?? 300
        var rng = SplitMix(seed: UInt64(env["CS_FUZZ_SEED"] ?? "") ?? 1)
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let editor = EditorStore(root: fixture.root, previewEnabled: false)
        let video = try await fixture.video("Sky", color: .blue, frames: 60)
        let still = try fixture.still("Light", color: .red)
        let tone = try fixture.tone("Score", duration: 4)
        for asset in [video, still, tone] {
            try FileManager.default.copyItem(at: fixture.root.appending(path: asset.relativePath),
                                             to: editor.mediaDir.appending(path: asset.relativePath))
        }
        var p = ClipProject()
        p.canvas = .hd1080p16x9
        p.mediaPool = [video, still, tone]
        p.append(video)
        p.append(still)
        p.append(video)
        p.append(tone, on: .audioMusic)
        p.clips[1].transitionIn = .crossDissolve
        p.clips[1].transitionDuration = 0.5
        p.clips[2].transitionIn = .fadeToBlack
        p.clips[0].endTransform = ClipTransform(scale: 1.3, panX: 0.2, panY: -0.1, rotationDegrees: 5)
        p.clips[3].fadeIn = 0.5
        p.clips[3].fadeOut = 0.5
        p.captions = [CaptionCue(id: UUID(), text: "Hello", startTime: 0.5, endTime: 2, linkedClipID: p.clips[0].id)]
        p.markers = [TimelineMarker(time: 1, name: "One")]
        editor.makeProject(p)
        #expect(editor.flush())
        let url = try #require(editor.revision?.url)
        let library = try #require(editor.library)
        let good = try Data(contentsOf: url)
        let ids = [p.id, video.id, still.id, tone.id, p.clips[0].id, p.clips[1].id, p.captions[0].id].map(\.uuidString)
        let palette: [Any] = [-1.0, 0.0, -0.000001, 1e-12, 0.25, 4.0, 1000.0, 1e9, 2_147_483_648.0, 1e300, -1e300,
                              "", "../escape.mov", String(repeating: "x", count: 5000), "Cross Dissolve", "Fade to Black",
                              true, NSNull(), [String: Any](), [Any]()]
        var accepted = 0
        var rejected = 0
        for round in 0..<rounds {
            let root = try JSONSerialization.jsonObject(with: good, options: [.mutableContainers])
            var leaves: [[Any]] = []
            func walk(_ node: Any, _ path: [Any]) {
                if let dict = node as? NSDictionary {
                    for case let key as String in dict.allKeys { walk(dict[key]!, path + [key]) }
                } else if let array = node as? NSArray {
                    for index in 0..<array.count { walk(array[index], path + [index]) }
                }
                if !path.isEmpty { leaves.append(path) }
            }
            walk(root, [])
            let path = leaves[Int(rng.next() % UInt64(leaves.count))]
            var parent: Any = root
            for step in path.dropLast() {
                parent = (step as? String).map { (parent as! NSDictionary)[$0]! } ?? (parent as! NSArray)[step as! Int]
            }
            let operation = rng.next() % 10
            let value: Any = operation == 9 ? ids[Int(rng.next() % UInt64(ids.count))] : palette[Int(rng.next() % UInt64(palette.count))]
            var change = "\(path.map { "\($0)" }.joined(separator: "."))"
            if let dict = parent as? NSMutableDictionary, let key = path.last as? String {
                if operation == 8 { dict.removeObject(forKey: key); change += " removed" } else { dict[key] = value; change += " = \(String(describing: value).prefix(40))" }
            } else if let array = parent as? NSMutableArray, let index = path.last as? Int {
                if operation == 8 { array.add(array[index]); change += " duplicated" } else { array[index] = value; change += " = \(String(describing: value).prefix(40))" }
            }
            try JSONSerialization.data(withJSONObject: root).write(to: url)
            let project: ClipProject
            do {
                project = try library.open(url).project
            } catch {
                rejected += 1
                continue
            }
            accepted += 1
            print("Fuzz round \(round) accepted: \(change)")
            _ = MomentIndex(project).matches("one")
            let relaunched = EditorStore(root: fixture.root, previewEnabled: false)
            #expect(relaunched.revision != nil && relaunched.errorBanner == nil, "\(change)")
            relaunched.seek(to: project.totalDuration / 2)
            relaunched.markClip()
            _ = await relaunched.launchCleanup?.value
            guard project.totalDuration > 0,
                  let timeline = try? await CompositionBuilder.build(project: project, resolveURL: relaunched.resolver(for: project),
                                                                     renderSizeOverride: CGSize(width: 160, height: 90)) else { continue }
            let generator = AVAssetImageGenerator(asset: timeline.composition)
            generator.videoComposition = timeline.videoComposition
            for fraction in [0.1, 0.5, 0.9] {
                _ = try? await generator.image(at: CompositionBuilder.time(project.totalDuration * fraction))
            }
        }
        print("Fuzz: \(accepted) accepted, \(rejected) rejected of \(rounds)")
        #expect(accepted + rejected == rounds)
    }
}

extension StressTests {
    /// Half of a real crash test. With CS_CRASH_MODE=export or save and CS_CRASH_ROOT set, this
    /// works on a library in that folder, prints "CRASH READY" mid-way and keeps going until the
    /// driver kills the process with SIGKILL. crashRecovery then checks the same folder.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["CS_CRASH_ROOT"] != nil
                   && ProcessInfo.processInfo.environment["CS_CRASH_CHILD"] == "1"))
    func crashChild() async throws {
        let env = ProcessInfo.processInfo.environment
        let root = URL(fileURLWithPath: try #require(env["CS_CRASH_ROOT"]), isDirectory: true)
        let fixture = try Fixture()
        let editor = EditorStore(root: root, previewEnabled: false)
        let video = try await fixture.video("Sky", color: .blue, frames: 120)
        let tone = try fixture.tone("Score", duration: 4)
        for asset in [video, tone] {
            try FileManager.default.copyItem(at: fixture.root.appending(path: asset.relativePath),
                                             to: editor.mediaDir.appending(path: asset.relativePath))
        }
        var p = ClipProject()
        p.canvas = .hd1080p16x9
        p.mediaPool = [video, tone]
        for _ in 0..<(env["CS_CRASH_MODE"] == "export" ? 60 : 3000) {
            p.append(video)
            p.append(tone, on: .audioMusic)
        }
        p.name = "Save 0"
        editor.makeProject(p)
        #expect(editor.flush())
        if env["CS_CRASH_MODE"] == "export" {
            let out = root.appending(path: "Out", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
            let movie = out.appending(path: "Movie.mov")
            try Data("previous delivery".utf8).write(to: movie)
            let project = editor.project
            print("CRASH STARTING")
            try await HardwareExporter.export(project: project, resolveURL: editor.resolver(for: project), codec: .proRes422HQ,
                                              canvas: .hd1080p16x9, fps: .fps30, destinationURL: movie, replace: true,
                                              ledger: editor.library?.staging) { progress, _ in
                if progress > 0.2 { print("CRASH READY \(progress)") }
            }
            print("CRASH MISSED: export finished")
        } else if env["CS_CRASH_MODE"] == "copy" {
            // Save a Copy, package import and new projects all publish through create.
            let library = try #require(editor.library)
            for i in 1...100_000 {
                var copy = editor.project
                copy.id = UUID()
                copy.name = "Copy \(i)"
                _ = try library.create(copy)
                if i == 5 { print("CRASH READY") }
            }
        } else {
            for i in 1...100_000 {
                editor.edit("Rename") { $0.name = "Save \(i)" }
                #expect(editor.flush())
                if i == 20 { print("CRASH READY") }
            }
        }
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["CS_CRASH_ROOT"] != nil
                   && ProcessInfo.processInfo.environment["CS_CRASH_CHILD"] == nil))
    func crashRecovery() async throws {
        let env = ProcessInfo.processInfo.environment
        let root = URL(fileURLWithPath: try #require(env["CS_CRASH_ROOT"]), isDirectory: true)
        let fm = FileManager.default
        let editor = EditorStore(root: root, previewEnabled: false)
        let sweep = await editor.launchCleanup?.value
        print("Crash recovery removed: \(sweep?.removed.map(\.lastPathComponent) ?? [])")
        #expect(editor.errorBanner == nil)
        #expect(editor.revision != nil)
        #expect(editor.project.name.hasPrefix("Save "))
        let projects = root.appending(path: "ClipData/Projects")
        let names = try fm.contentsOfDirectory(atPath: projects.path).sorted()
        print("Crash recovery project files: \(names); opened \(editor.project.name)")
        if env["CS_CRASH_MODE"] == "copy" {
            // A copy interrupted before it was published may leave a hidden temporary file, never a partial project.
            let entries = try #require(editor.library).list()
            let unreadable = entries.filter { !$0.isReadable }
            print("Crash recovery copies: \(entries.count) projects, \(unreadable.count) unreadable")
            #expect(unreadable.isEmpty)
            #expect(names.allSatisfy { $0.hasSuffix(".json") || $0.hasSuffix(".json.previous") || $0.contains(".json.sb-") })
        } else {
            #expect(names.allSatisfy { $0.hasSuffix(".json") || $0.hasSuffix(".json.previous") })
        }
        if env["CS_CRASH_MODE"] == "export" {
            let out = root.appending(path: "Out")
            let contents = try fm.contentsOfDirectory(atPath: out.path)
            print("Crash recovery destination folder: \(contents)")
            #expect(contents == ["Movie.mov"])
            #expect(try Data(contentsOf: out.appending(path: "Movie.mov")) == Data("previous delivery".utf8))
        }
        let staging = root.appending(path: "ClipData/Staging")
        let records = (try? fm.contentsOfDirectory(atPath: staging.path)) ?? []
        print("Crash recovery staging records: \(records)")
        #expect(records.isEmpty)
    }
}

/// A small deterministic generator for repeatable fuzzing.
struct SplitMix: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
