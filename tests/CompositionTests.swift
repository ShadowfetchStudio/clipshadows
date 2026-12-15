import AVFoundation
import CoreImage
import Foundation
import Testing
@testable import ClipShadows

@Suite(.serialized)
struct CompositionTests {
    let center = CGPoint(x: 160, y: 90)

    @Test func streamsBothShotsThroughADissolve() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let red = try await fixture.video("red", color: .red)
        let blue = try await fixture.video("blue", color: .blue)
        var project = ClipProject()
        project.mediaPool = [red, blue]
        project.append(red)
        project.append(blue)
        project.clips[1].transitionIn = .crossDissolve
        project.clips[1].transitionDuration = 0.4
        let samples = try await fixture.read(project, sample: [0, 29, 30, 36, 43, 59], pixels: [center])
        #expect(try #require(samples[0])[0][0] > 210)
        #expect(try #require(samples[30])[0][0] > 210)
        let blend = try #require(samples[36])[0]
        #expect(blend[0] > 70)
        #expect(blend[2] > 70)
        #expect(blend[1] < 25)
        let start = try #require(samples[0])[0]
        let end = try #require(samples[59])[0]
        #expect(start[1] < 15 && end[1] < 15)
        #expect(abs(Int(blend[1]) - Int(start[1])) < 10)
        #expect(try #require(samples[43])[0][2] > 210)
    }

    @Test func overlaysHaveActualPixelsAndRespectBounds() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let red = try await fixture.video("red", color: .red)
        let green = try await fixture.video("green", color: .green, frames: 12)
        var project = ClipProject()
        project.mediaPool = [red, green]
        project.append(red)
        project.append(green, on: .videoOverlay, near: 0.3)
        let samples = try await fixture.read(project, sample: [0, 9, 18, 21, 29],
                                             pixels: [center, CGPoint(x: 256, y: 144)])
        #expect(try #require(samples[0])[1][0] > 210)
        #expect(try #require(samples[9])[1][1] > 210)
        #expect(try #require(samples[18])[0][0] > 210)
        #expect(try #require(samples[21])[1][0] > 210)
    }

    @Test func stillsGapsAndSoundHaveATimedBackground() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let red = try fixture.still("red", color: .red)
        let tone = try fixture.tone("voice")
        var project = ClipProject()
        project.mediaPool = [red, tone]
        project.append(tone)
        project.append(red)
        project.clips[1].sourceEnd = 0.5
        project.clips[1].timelineStart = 0.5
        let samples = try await fixture.read(project, sample: [0, 15, 29, 30, 59], pixels: [center])
        #expect(try #require(samples[0])[0][0] < 15)
        #expect(try #require(samples[15])[0][0] > 210)
        #expect(try #require(samples[30])[0][0] < 15)
    }

    @Test func honorsPortraitSourceTransform() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let orientation = CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: 180, ty: 0)
        let red = try await fixture.video("portrait", color: .red, frames: 8, orientation: orientation)
        var project = ClipProject()
        project.mediaPool = [red]
        project.append(red)
        project.clips[0].transform.fillMode = .aspectFit
        let frames = try await fixture.read(project, sample: [0, 7], pixels: [center, CGPoint(x: 30, y: 90)])
        let colors = try #require(frames[0])
        #expect(colors[0][0] > 220)
        #expect(colors[1][0] < 10)
    }

    /// Camera files often carry sound that outlasts the picture. The picture must stay at
    /// its recorded speed and hold its last frame, never stretch to the sound's length.
    @Test func shortVideoTrackKeepsItsTimingBesideLongerSound() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let url = try await fixture.camera("camera", frames: 12, soundSeconds: 0.8) { $0 < 6 ? .red : .blue }
        let duration = try await AVURLAsset(url: url).load(.duration).seconds
        #expect(duration > 0.75)
        let camera = MediaAsset(id: UUID(), name: "camera", relativePath: url.lastPathComponent, kind: .video,
                                duration: duration, width: 320, height: 180, fps: 30, hasAudio: true, addedAt: .now)
        var project = ClipProject()
        project.mediaPool = [camera]
        project.append(camera)
        let samples = try await fixture.read(project, sample: [0, 5, 6, 9, 11, 12, 20, 23], pixels: [center])
        for index in [0, 5] { #expect(try #require(samples[index])[0][0] > 210, "frame \(index)") }
        for index in [6, 9, 11, 12, 20, 23] { #expect(try #require(samples[index])[0][2] > 210, "frame \(index)") }
        // The delivered movie keeps the full sound and the corrected picture timing.
        let movie = fixture.root.appending(path: "delivered.mp4")
        let edit = project
        try await HardwareExporter.export(project: edit, resolveURL: fixture.resolver(edit), codec: .h264,
                                          canvas: .square1x1, fps: .fps30, destinationURL: movie) { _, _ in }
        let output = AVURLAsset(url: movie)
        #expect(abs(try await output.load(.duration).seconds - duration) < 0.04)
        let frames = AVAssetImageGenerator(asset: output)
        frames.requestedTimeToleranceBefore = .zero
        frames.requestedTimeToleranceAfter = .zero
        let early = try await frames.image(at: CMTime(value: 4, timescale: 30)).image
        let late = try await frames.image(at: CMTime(value: 9, timescale: 30)).image
        #expect(RenderTests.pixel(CIImage(cgImage: early), x: 540, y: 540)[0] > 210)
        #expect(RenderTests.pixel(CIImage(cgImage: late), x: 540, y: 540)[2] > 210)
        let sound = try await AudioAnalysis.scan(movie, start: 0, end: 0.75, waveformOnly: true)
        #expect(sound.peaks.filter { $0 > 0.05 }.count >= Int(Double(sound.peaks.count) * 0.9))
    }

    @Test func offlineSourcesFailExplicitly() async throws {
        let project = Fixture.project(count: 1)
        await #expect(throws: EditorError.self) {
            _ = try await CompositionBuilder.build(project: project, resolveURL: { _ in nil })
        }
    }
}
