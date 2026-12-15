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

    @Test func offlineSourcesFailExplicitly() async throws {
        let project = Fixture.project(count: 1)
        await #expect(throws: EditorError.self) {
            _ = try await CompositionBuilder.build(project: project, resolveURL: { _ in nil })
        }
    }
}
