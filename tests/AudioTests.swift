import AVFoundation
import Foundation
import Testing
@testable import ClipShadows

@Suite(.hangGuard)
struct AudioTests {
    @Test func waveformAndSilenceRespectSourceTime() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let tone = try fixture.tone("spoken", duration: 3, silence: 1..<1.6)
        let url = fixture.root.appending(path: tone.relativePath)
        let analysis = try await AudioAnalysis.scan(url, start: 0.2, end: 2.8, threshold: -36, minimumPause: 0.55)
        #expect(analysis.peaks.count > 40 && analysis.peaks.count <= 4096)
        #expect((analysis.peaks.max() ?? 0) > 0.4)
        #expect(analysis.peaks.min() == 0)
        try #require(analysis.ranges.count == 2)
        #expect(abs(analysis.ranges[0].start - 0.2) < 0.001)
        #expect(abs(analysis.ranges[0].end - 1.08) < 0.051)
        #expect(abs(analysis.ranges[1].start - 1.52) < 0.051)
        #expect(abs(analysis.ranges[1].end - 2.8) < 0.001)
    }

    @Test func silentOrShortPausesAreSafe() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        for gap in [0.0..<2.0, 0.5..<0.9] {
            let track = try fixture.tone("sample-\(gap.lowerBound)", silence: gap)
            let result = try await AudioAnalysis.scan(fixture.root.appending(path: track.relativePath), start: 0, end: 2)
            #expect(result.ranges == [AudioSpan(start: 0, end: 2)])
        }
    }

    @Test @MainActor func reviewIsReversibleAndRejectsStaleResults() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let editor = EditorStore(root: fixture.root, previewEnabled: false)
        editor.edit("Set up") { $0 = Fixture.project() }
        let clip = editor.project.clips[0]
        let review = SilenceReview(clip: clip, ranges: [.init(start: 2, end: 3), .init(start: 5, end: 7)])
        #expect(review.removed == 2)
        editor.applySilenceReview(review)
        #expect(editor.project.clips.count == 3)
        #expect(editor.project.clips.first(where: { $0.sourceEnd == 7 && $0.sourceStart == 2 })?.timelineStart == 3)
        let snapshot = editor.project
        editor.applySilenceReview(review)
        #expect(editor.project == snapshot)
        editor.undoManager.undo()
        #expect(editor.project.clips.first == clip)
    }

    @Test func generatedTimelineThumbnail() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let source = try await fixture.video("blue", color: .blue, frames: 6)
        let image = try await MediaPreviews.shared.thumbnail(for: source, url: fixture.root.appending(path: source.relativePath))
        #expect(image.width <= 320 && image.height <= 320)
    }
}
