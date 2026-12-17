import AVFoundation
import CoreImage
import Foundation
import Testing
@testable import ClipShadows

@Suite(.serialized, .hangGuard)
struct ExportTests {
    @Test func rejectsRecreatedDestinationFolderDuringExport() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let manager = FileManager.default
        let folder = fixture.root.appending(path: "external")
        let original = fixture.root.appending(path: "detached")
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        let target = folder.appending(path: "private.srt")
        let destination = try ExportDestination(url: target, replace: false)
        try manager.moveItem(at: folder, to: original)
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        let text = Data("captions".utf8)
        try text.write(to: destination.staging)
        #expect(throws: EditorError.self) { try destination.commitSubtitles(expected: text) }
        #expect(!manager.fileExists(atPath: target.path))
        #expect(try Data(contentsOf: destination.staging) == text)
        try manager.removeItem(at: folder)
        try manager.moveItem(at: original, to: folder)
        try text.write(to: destination.staging)
        try destination.commitSubtitles(expected: text)
        #expect(try Data(contentsOf: target) == text)
    }

    @Test func unsupportedSwapCannotReplaceAnotherSave() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let file = fixture.root.appending(path: "cut.srt")
        let prior = Data("previous".utf8)
        try prior.write(to: file)
        var destination = try ExportDestination(url: file, replace: true)
        destination.disableSwap = true
        let text = Data("new captions".utf8)
        try text.write(to: destination.staging)
        #expect(throws: EditorError.self) { try destination.commitSubtitles(expected: text) }
        #expect(try Data(contentsOf: file) == prior)
    }

    @Test func destinationRenamedAfterFinalCheckIsNotReplaced() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let manager = FileManager.default
        let target = fixture.root.appending(path: "cut.srt")
        let renamed = fixture.root.appending(path: "cut renamed.srt")
        let prior = Data("prior captions".utf8)
        let newcomer = Data("saved by another app".utf8)
        try prior.write(to: target)
        var destination = try ExportDestination(url: target, replace: true)
        destination.beforePublication = {
            try FileManager.default.moveItem(at: target, to: renamed)
            try newcomer.write(to: target)
        }
        let text = Data("new captions".utf8)
        try text.write(to: destination.staging)
        #expect(throws: EditorError.self) { try destination.commitSubtitles(expected: text) }
        #expect(try Data(contentsOf: target) == newcomer)
        #expect(try Data(contentsOf: renamed) == prior)
        #expect(try Data(contentsOf: destination.staging) == text)
        let entries = try manager.contentsOfDirectory(atPath: fixture.root.path).sorted()
        #expect(entries == [destination.staging.lastPathComponent, "cut renamed.srt", "cut.srt"].sorted())
    }

    /// The exchange succeeds, but the file it displaced cannot be put back. Cleanup must not delete it.
    @Test func interruptedRestoreKeepsTheDisplacedFileAndTheExport() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let library = try ProjectLibrary(root: fixture.root)
        let manager = FileManager.default
        let folder = fixture.root.appending(path: "Exports")
        try manager.createDirectory(at: folder, withIntermediateDirectories: false)
        let target = folder.appending(path: "cut.srt")
        let renamed = folder.appending(path: "cut renamed.srt")
        let prior = Data("prior captions".utf8)
        let newcomer = Data("saved by another app".utf8)
        try prior.write(to: target)
        let cue = CaptionCue(id: UUID(), text: "New", startTime: 0, endTime: 1)
        let text = Data(try SubtitleFile.serialize([cue], as: .srt).utf8)
        defer { _ = chflags(target.path, 0) }
        #expect(throws: EditorError.self) {
            try HardwareExporter.exportSubtitles([cue], to: target, replace: true, ledger: library.staging) {
                $0.beforePublication = {
                    try FileManager.default.moveItem(at: target, to: renamed)
                    try newcomer.write(to: target)
                }
                // A locked file cannot be renamed, so the restoring exchange fails.
                $0.beforeRestore = {
                    guard chflags(target.path, UInt32(UF_IMMUTABLE)) == 0 else { throw EditorError("chflags failed") }
                }
            }
        }
        _ = chflags(target.path, 0)
        #expect(try Data(contentsOf: target) == text)
        #expect(try Data(contentsOf: renamed) == prior)
        let kept = folder.appending(path: "cut (previous).srt")
        #expect((try? Data(contentsOf: kept)) == newcomer)
        let entries = try manager.contentsOfDirectory(atPath: folder.path).sorted()
        #expect(entries == ["cut (previous).srt", "cut renamed.srt", "cut.srt"])
        _ = StagingTicketAge.expire(library.staging)
        _ = library.staging.sweep(media: library.media, unregisteredAge: 0)
        #expect((try? Data(contentsOf: kept)) == newcomer)
    }

    @Test func fileCreatedAtNewDestinationAfterFinalCheckIsKept() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let target = fixture.root.appending(path: "new.srt")
        let newcomer = Data("saved by another app".utf8)
        var destination = try ExportDestination(url: target, replace: false)
        destination.beforePublication = { try newcomer.write(to: target) }
        let text = Data("new captions".utf8)
        try text.write(to: destination.staging)
        #expect(throws: EditorError.self) { try destination.commitSubtitles(expected: text) }
        #expect(try Data(contentsOf: target) == newcomer)
        #expect(try Data(contentsOf: destination.staging) == text)
    }

    @Test func replacementKeepsTheEarlierFileAttributes() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let manager = FileManager.default
        let target = fixture.root.appending(path: "tagged.srt")
        try Data("prior".utf8).write(to: target)
        let created = Date(timeIntervalSince1970: 1_577_836_800)
        try manager.setAttributes([.posixPermissions: 0o640, .creationDate: created], ofItemAtPath: target.path)
        #expect(setxattr(target.path, "user.clipshadows-test", "kept", 4, 0, 0) == 0)
        let cue = CaptionCue(id: UUID(), text: "Replacement", startTime: 0, endTime: 1)
        try HardwareExporter.exportSubtitles([cue], to: target, replace: true)
        #expect(try Data(contentsOf: target) == Data(try SubtitleFile.serialize([cue], as: .srt).utf8))
        let attributes = try manager.attributesOfItem(atPath: target.path)
        #expect((attributes[.posixPermissions] as? NSNumber)?.intValue == 0o640)
        #expect(attributes[.creationDate] as? Date == created)
        #expect(getxattr(target.path, "user.clipshadows-test", nil, 0, 0, 0) == 4)
        #expect(try manager.contentsOfDirectory(atPath: fixture.root.path) == ["tagged.srt"])
    }

    /// Attaches small generated disk images. Set CS_DISK_IMAGE_TESTS=1 to run.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["CS_DISK_IMAGE_TESTS"] == "1"), arguments: ["APFS", "ExFAT"])
    func volumeDetachedAfterFinalCheckKeepsThePriorExport(_ format: String) throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let image = fixture.root.appending(path: "volume.dmg")
        let name = "CST" + UUID().uuidString.prefix(6)
        try DiskImage.run(["create", "-quiet", "-size", "16m", "-fs", format, "-volname", name, "-o", image.path])
        var volume = try DiskImage.attach(image)
        defer { _ = try? DiskImage.run(["detach", "-force", volume.path]) }
        let target = volume.appending(path: "cut.srt")
        let prior = Data("prior captions".utf8)
        try prior.write(to: target)
        var destination = try ExportDestination(url: target, replace: true)
        let text = Data("new captions".utf8)
        try text.write(to: destination.staging)
        let mounted = volume
        destination.beforePublication = { try DiskImage.run(["detach", "-force", mounted.path]) }
        #expect(throws: (any Error).self) { try destination.commitSubtitles(expected: text) }
        volume = try DiskImage.attach(image)
        let reattached = volume.appending(path: "cut.srt")
        #expect(try Data(contentsOf: reattached) == prior)
        let stage = volume.appending(path: destination.staging.lastPathComponent)
        #expect(try Data(contentsOf: stage) == text)
    }

    /// Detaches a generated APFS image between the exchange and the restore. Set CS_DISK_IMAGE_TESTS=1 to run.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["CS_DISK_IMAGE_TESTS"] == "1"))
    func volumeDetachedDuringRestoreKeepsBothFiles() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let library = try ProjectLibrary(root: fixture.root)
        let image = fixture.root.appending(path: "volume.dmg")
        let name = "CST" + UUID().uuidString.prefix(6)
        try DiskImage.run(["create", "-quiet", "-size", "16m", "-fs", "APFS", "-volname", name, "-o", image.path])
        var volume = try DiskImage.attach(image)
        defer { _ = try? DiskImage.run(["detach", "-force", volume.path]) }
        let target = volume.appending(path: "cut.srt")
        let renamed = volume.appending(path: "cut renamed.srt")
        let prior = Data("prior captions".utf8)
        let newcomer = Data("saved by another app".utf8)
        try prior.write(to: target)
        let cue = CaptionCue(id: UUID(), text: "New", startTime: 0, endTime: 1)
        let text = Data(try SubtitleFile.serialize([cue], as: .srt).utf8)
        let mounted = volume
        var staging = ""
        #expect(throws: (any Error).self) {
            try HardwareExporter.exportSubtitles([cue], to: target, replace: true, ledger: library.staging) {
                staging = $0.staging.lastPathComponent
                $0.beforePublication = {
                    try FileManager.default.moveItem(at: target, to: renamed)
                    try newcomer.write(to: target)
                }
                $0.beforeRestore = { try DiskImage.run(["detach", "-force", mounted.path]) }
            }
        }
        volume = try DiskImage.attach(image)
        // The next launch sweeps registrations whose owner has exited.
        _ = StagingTicketAge.expire(library.staging)
        _ = library.staging.sweep(media: library.media, unregisteredAge: 0)
        #expect(try Data(contentsOf: volume.appending(path: "cut.srt")) == text)
        #expect(try Data(contentsOf: volume.appending(path: "cut renamed.srt")) == prior)
        let survivors = try FileManager.default.contentsOfDirectory(at: volume, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent == staging || $0.lastPathComponent == "cut (previous).srt" }
        #expect(survivors.compactMap { try? Data(contentsOf: $0) } == [newcomer])
    }

    /// Times repeated confirmed subtitle replacements. Set CS_PUBLISH_BENCH=1 to run.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["CS_PUBLISH_BENCH"] == "1"))
    func replacementPublicationTiming() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let target = fixture.root.appending(path: "bench.srt")
        let cue = CaptionCue(id: UUID(), text: "Timing", startTime: 0, endTime: 1)
        try HardwareExporter.exportSubtitles([cue], to: target)
        var samples: [Double] = []
        for _ in 0..<500 {
            let start = ContinuousClock.now
            try HardwareExporter.exportSubtitles([cue], to: target, replace: true)
            let elapsed = ContinuousClock.now - start
            samples.append(Double(elapsed.components.attoseconds) / 1e12 + Double(elapsed.components.seconds) * 1e6)
        }
        samples.sort()
        let total = samples.reduce(0, +) / 1000
        print(String(format: "publish-bench n=500 median=%.1fus p95=%.1fus total=%.1fms",
                     samples[250], samples[475], total))
        #expect(try FileManager.default.contentsOfDirectory(atPath: fixture.root.path) == ["bench.srt"])
    }

    @Test(arguments: [ExportCodecPreset.h264, .hevc, .proRes422HQ])
    func outputHasExpectedTracks(_ codec: ExportCodecPreset) async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let red = try await fixture.video("shot", color: .red, frames: 12)
        let sound = try fixture.tone("tone", duration: 0.4)
        var project = ClipProject()
        project.mediaPool = [red, sound]
        project.append(red)
        project.append(sound)
        let url = fixture.root.appending(path: "edited." + codec.fileExtension)
        let canvas: CanvasPreset = codec == .hevc ? .uhd4K16x9 : .square1x1
        let fps: FrameRatePreset = codec == .hevc ? .fps60 : .fps30
        try await HardwareExporter.export(project: project, resolveURL: fixture.resolver(project),
                                          codec: codec, canvas: canvas, fps: fps, destinationURL: url) { _, _ in }
        let movie = AVURLAsset(url: url)
        let video = try await movie.loadTracks(withMediaType: .video)
        let audio = try await movie.loadTracks(withMediaType: .audio)
        let track = try #require(video.first)
        let size = try await track.load(.naturalSize)
        let rate = try await track.load(.nominalFrameRate)
        let duration = try await movie.load(.duration)
        #expect(size == canvas.size)
        #expect(abs(Double(rate) - Double(fps.rawValue)) < 0.01)
        #expect(abs(duration.seconds - 0.4) < 0.04)
        #expect(audio.count == 1)
        let formats = try await track.load(.formatDescriptions)
        let types: [ExportCodecPreset: FourCharCode] = [.h264: kCMVideoCodecType_H264,
            .hevc: kCMVideoCodecType_HEVC, .proRes422HQ: kCMVideoCodecType_AppleProRes422HQ]
        #expect(formats.first?.mediaSubType.rawValue == types[codec])
        let result = try await AVAssetImageGenerator(asset: movie).image(at: .zero)
        #expect(RenderTests.pixel(CIImage(cgImage: result.image), x: 100, y: 100)[0] > 220)
    }

    @Test(arguments: [ExportCodecPreset.h264, .proRes422HQ])
    func pictureOnlyMoviesCarryASilentStereoTrack(codec: ExportCodecPreset) async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let red = try fixture.still("red", color: .red)
        var draft = ClipProject()
        draft.mediaPool = [red]
        draft.append(red)
        let p = draft
        #expect(codec.expectsAudio)
        let url = fixture.root.appending(path: "silent.\(codec.fileExtension)")
        try await HardwareExporter.export(project: p, resolveURL: fixture.resolver(p), codec: codec,
                                          canvas: .square1x1, fps: .fps30, destinationURL: url) { _, _ in }
        let movie = AVURLAsset(url: url)
        let track = try #require(try await movie.loadTracks(withMediaType: .audio).first)
        let format = try #require(try await track.load(.formatDescriptions).first)
        let stream = try #require(format.audioStreamBasicDescription)
        #expect(stream.mChannelsPerFrame == 2 && stream.mSampleRate == 48_000)
        #expect(abs(try await track.load(.timeRange).duration.seconds - 2) < 0.03)
        let level = try await AudioAnalysis.scan(url, start: 0, end: 2, waveformOnly: true)
        #expect(!level.peaks.isEmpty && level.peaks.allSatisfy { $0 < 0.001 })
        // Callers can still ask for a picture-only movie.
        let bare = fixture.root.appending(path: "bare.\(codec.fileExtension)")
        try await HardwareExporter.export(project: p, resolveURL: fixture.resolver(p), codec: codec,
                                          canvas: .square1x1, fps: .fps30, destinationURL: bare,
                                          includeSilentAudio: false) { _, _ in }
        #expect(try await AVURLAsset(url: bare).loadTracks(withMediaType: .audio).isEmpty)
    }

    @Test func captionsCanBeBurnedInOrOmittedWithoutChangingDuration() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        var project = ClipProject()
        project.captions = [CaptionCue(id: UUID(), text: "HELLO", startTime: 0, endTime: 0.25,
                                       style: .cleanBox, yPosition: 0.5)]
        for burn in [true, false] {
            let url = fixture.root.appending(path: burn ? "title.mp4" : "clean.mp4")
            try await HardwareExporter.export(project: project, resolveURL: { _ in nil }, codec: .h264,
                                              canvas: .square1x1, fps: .fps24, destinationURL: url,
                                              burnCaptions: burn) { _, _ in }
            let asset = AVURLAsset(url: url)
            let duration = try await asset.load(.duration)
            #expect(abs(duration.seconds - 0.25) < 0.01)
            let shot = try await AVAssetImageGenerator(asset: asset).image(at: .zero)
            let image = CIImage(cgImage: shot.image)
            let maximum = image.applyingFilter("CIAreaMaximum", parameters: [kCIInputExtentKey: CIVector(cgRect: image.extent)])
            let brightness = RenderTests.pixel(maximum, x: 0, y: 0)[0]
            #expect(burn ? brightness > 200 : brightness < 20)
        }
    }

    @Test(arguments: [0.0, 0.1, 0.5, 0.99, 0.995]) func cancellationPreservesAnExistingMovie(at threshold: Double) async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let red = try fixture.still("red", color: .red)
        var project = ClipProject()
        project.mediaPool = [red]
        project.append(red)
        let url = fixture.root.appending(path: "final.mp4")
        let before = Data("original".utf8)
        try before.write(to: url)
        let source = project
        let operation = Task {
            try await HardwareExporter.export(project: source, resolveURL: fixture.resolver(source), codec: .h264,
                                              canvas: .hd1080p16x9, fps: .fps30, destinationURL: url, replace: true) { p, _ in
                if p >= threshold { withUnsafeCurrentTask { $0?.cancel() } }
            }
        }
        await #expect(throws: CancellationError.self) { try await operation.value }
        #expect(try Data(contentsOf: url) == before)
        #expect(try FileManager.default.contentsOfDirectory(atPath: fixture.root.path).sorted() == ["final.mp4", "red.png"])
    }

    /// A reader that never delivers a frame blocked the export forever: Cancel did nothing and the
    /// two-minute stall check never ran. Both now end the export promptly and leave nothing behind.
    @Test(arguments: [false, true]) func stalledReaderEndsByWatchdogOrCancel(cancel: Bool) async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let cue = CaptionCue(id: UUID(), text: "HOLD", startTime: 0, endTime: 1, style: .cleanBox, yPosition: 0.5)
        var project = ClipProject()
        project.captions = [cue]
        VideoCompositor.heldCaptions.withLock { _ = $0.insert(cue.id) }
        defer { VideoCompositor.heldCaptions.withLock { _ = $0.remove(cue.id) } }
        let url = fixture.root.appending(path: "held.mp4")
        let source = project
        let clock = ContinuousClock()
        let began = clock.now
        let operation = Task {
            try await HardwareExporter.export(project: source, resolveURL: { _ in nil }, codec: .h264, canvas: .square1x1,
                                              fps: .fps24, destinationURL: url,
                                              stallLimit: cancel ? .seconds(600) : .seconds(2)) { _, _ in }
        }
        if cancel {
            try await Task.sleep(for: .seconds(1))
            operation.cancel()
            await #expect(throws: CancellationError.self) { try await operation.value }
        } else {
            do {
                try await operation.value
                Issue.record("An export whose frames are all held cannot finish.")
            } catch {
                #expect((error as? EditorError)?.errorDescription?.contains("stopped responding") == true, "\(error)")
            }
        }
        #expect(began.duration(to: clock.now) < .seconds(20))
        #expect(try FileManager.default.contentsOfDirectory(atPath: fixture.root.path).isEmpty)
    }

    @Test func successfulExportReplacesOnlyWhenConfirmed() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let media = try await fixture.video("footage", color: .blue, frames: 6)
        var p = ClipProject()
        p.mediaPool = [media]
        p.append(media)
        let url = fixture.root.appending(path: "final.mp4")
        try Data("prior".utf8).write(to: url)
        let project = p
        await #expect(throws: EditorError.self) {
            try await HardwareExporter.export(project: project, resolveURL: fixture.resolver(project),
                                              codec: .h264, canvas: .socialVertical9x16, fps: .fps30, destinationURL: url) { _, _ in }
        }
        #expect(try String(contentsOf: url, encoding: .utf8) == "prior")
        try await HardwareExporter.export(project: project, resolveURL: fixture.resolver(project),
                                          codec: .h264, canvas: .socialVertical9x16, fps: .fps30, destinationURL: url, replace: true) { _, _ in }
        let asset = AVURLAsset(url: url)
        // Footage without sound now carries a silent stereo track (pass 030).
        let tracks = try await asset.loadTracks(withMediaType: .audio)
        #expect(tracks.count == 1)
        #expect(try await asset.load(.duration).seconds > 0.1)
    }

    @Test(arguments: ["empty", "redirected", "directory"])
    func incompleteStageCannotReplaceAnExistingMovie(_ kind: String) throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let movie = fixture.root.appending(path: "retained.mp4")
        let before = Data("prior movie".utf8)
        try before.write(to: movie)
        let export = try ExportDestination(url: movie, replace: true)
        switch kind {
        case "empty":
            try Data().write(to: export.staging)
        case "directory":
            try FileManager.default.createDirectory(at: export.staging, withIntermediateDirectories: false)
        default:
            let other = fixture.root.appending(path: "other.mp4")
            try Data("unrelated".utf8).write(to: other)
            try FileManager.default.createSymbolicLink(at: export.staging, withDestinationURL: other)
        }
        #expect(throws: EditorError.self) { try export.commit() }
        #expect(try Data(contentsOf: movie) == before)
    }

    @Test func headerOnlyMovieCannotReplacePriorExport() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let url = fixture.root.appending(path: "retained.mp4")
        let prior = Data("retained".utf8)
        try prior.write(to: url)
        let export = try ExportDestination(url: url, replace: true)
        try Data([0, 0, 0, 12, 102, 116, 121, 112, 105, 115, 111, 109]).write(to: export.staging)
        #expect(throws: EditorError.self) { try export.commit() }
        await #expect(throws: (any Error).self) {
            try await export.commitMovie(expectedSize: CGSize(width: 640, height: 480), duration: 1,
                                         frameRate: 30, requiresAudio: false)
        }
        #expect(try Data(contentsOf: url) == prior)
    }

    @Test func stageSwapAfterValidationIsRejected() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let url = fixture.root.appending(path: "original.mp4")
        let export = try ExportDestination(url: url, replace: false)
        try Data("first".utf8).write(to: export.staging)
        let snapshot = try export.staging.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey, .fileResourceIdentifierKey])
        try Data("other".utf8).write(to: export.staging, options: .atomic)
        #expect(throws: EditorError.self) { try export.commit(verified: snapshot) }
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }

    @Test func lateMovieAndSubtitleConflictsPreserveTheNewerFile() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let movie = fixture.root.appending(path: "cut.mp4")
        try Data("old".utf8).write(to: movie)
        let export = try ExportDestination(url: movie, replace: true)
        try Data("rendered".utf8).write(to: export.staging)
        let verified = try export.staging.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey, .fileResourceIdentifierKey])
        let newer = Data("another editor wrote this".utf8)
        try newer.write(to: movie, options: .atomic)
        #expect(throws: EditorError.self) { try export.commit(verified: verified) }
        #expect(try Data(contentsOf: movie) == newer)
        let url = ExportDestination.available(fixture.root.appending(path: "cut.srt"))
        try newer.write(to: url)
        let cue = CaptionCue(id: UUID(), text: "Example", startTime: 0, endTime: 1)
        #expect(throws: (any Error).self) { try HardwareExporter.exportSubtitles([cue], to: url) }
        #expect(try Data(contentsOf: url) == newer)
    }

    @Test func rejectsUnverifiedSubtitleReplacement() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        for ext in ["srt", "vtt"] {
            let url = fixture.root.appending(path: "keep.\(ext)")
            let original = Data("prior".utf8)
            try original.write(to: url)
            let export = try ExportDestination(url: url, replace: true)
            try Data("wrong".utf8).write(to: export.staging)
            #expect(throws: EditorError.self) { try export.commit() }
            let expected = Data("right".utf8)
            #expect(throws: EditorError.self) { try export.commitSubtitles(expected: expected) }
            #expect(try Data(contentsOf: url) == original)
            try expected.write(to: export.staging)
            try export.commitSubtitles(expected: expected)
            #expect(try Data(contentsOf: url) == expected)
        }
    }
}

enum DiskImage {
    @discardableResult
    static func run(_ arguments: [String]) throws -> Data {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
        process.arguments = arguments
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw EditorError("hdiutil \(arguments[0]) failed") }
        return data
    }

    /// Mounts without showing the volume in Finder and returns the mount point.
    static func attach(_ image: URL) throws -> URL {
        let data = try run(["attach", "-nobrowse", "-plist", image.path])
        let plist = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        let entities = plist?["system-entities"] as? [[String: Any]] ?? []
        guard let path = entities.compactMap({ $0["mount-point"] as? String }).first else {
            throw EditorError("The disk image did not mount.")
        }
        return URL(fileURLWithPath: path, isDirectory: true)
    }
}

/// Makes every registration look as if its owner exited, as at the next launch.
enum StagingTicketAge {
    static func expire(_ ledger: StagingLedger) -> Int {
        let records = (try? FileManager.default.contentsOfDirectory(at: ledger.directory, includingPropertiesForKeys: nil)) ?? []
        var changed = 0
        for record in records where record.pathExtension == "json" {
            guard let data = try? Data(contentsOf: record),
                  var entry = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
            entry["started"] = 1
            if let updated = try? JSONSerialization.data(withJSONObject: entry), (try? updated.write(to: record)) != nil {
                changed += 1
            }
        }
        return changed
    }
}
