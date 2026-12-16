import CoreImage
import Foundation
import Testing
@testable import ClipShadows

@Suite(.hangGuard)
struct MotionTests {
    @Test func twoKeyframesAndSplitAreContinuous() {
        var p = Fixture.project(count: 1)
        p.clips[0].endTransform = ClipTransform(scale: 2, panX: 0.5, panY: -0.5, rotationDegrees: 20, opacity: 0.4)
        let original = p.clips[0]
        let middle = original.transform(at: 2.5)
        #expect(middle.scale == 1.5)
        #expect(middle.panX == 0.25)
        #expect(middle.rotationDegrees == 10)
        #expect(middle.opacity == 0.7)
        p.split(original.id, at: 2.5)
        #expect(p.clips[0].endTransform == middle)
        #expect(p.clips[1].transform == middle)
        #expect(p.clips[1].transform(at: 4).scale == original.transform(at: 4).scale)
        #expect(p.clips[1].transform(at: 50) == original.endTransform)
    }

    @Test func timedOpacityReachesTheRenderedFrame() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        var p = ClipProject()
        let red = try fixture.still("red", color: .red)
        p.mediaPool = [red]
        p.append(red)
        p.clips[0].endTransform = ClipTransform(opacity: 0)
        let frames = try await fixture.read(p, sample: [0, 30, 59], pixels: [CGPoint(x: 150, y: 80)])
        let start = try #require(frames[0])[0][0]
        let middle = try #require(frames[30])[0][0]
        let end = try #require(frames[59])[0][0]
        #expect(start > middle && middle > end)
        #expect(start > 210 && end < 60)
    }

    @Test func sampleIsSelfContainedAndEditable() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let library = try ProjectLibrary(root: fixture.root)
        let project = try await SampleProject.make(in: library.media)
        let saved = try library.create(project)
        let reopened = try library.open(saved.url).project
        #expect(reopened.clips.count == 4)
        #expect(reopened.clips.first?.endTransform != nil)
        #expect(reopened.totalDuration == 12)
        #expect(reopened.mediaPool.allSatisfy { FileManager.default.fileExists(atPath: library.media.appending(path: $0.relativePath).path) })
        let images = reopened.mediaPool.filter { $0.kind == .image }
        #expect(images.count == 3)
        #expect(images.allSatisfy { $0.width >= 2160 && $0.height >= 1215 })
    }
}
