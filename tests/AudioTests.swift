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

    @Test func waveformScansAreBoundedAndSurviveWaiterCancellation() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let previews = MediaPreviews()
        let sounds = try (0..<12).map { try fixture.tone("bounded-\($0)", duration: 1.5) }
        try await withThrowingTaskGroup(of: [Float].self) { group in
            for sound in sounds {
                let url = fixture.root.appending(path: sound.relativePath)
                group.addTask { try await previews.waveform(for: sound, url: url) }
            }
            var count = 0
            for try await peaks in group {
                #expect((peaks.max() ?? 0) > 0.4)
                count += 1
            }
            #expect(count == sounds.count)
        }
        let peak = await previews.peakConcurrentScans
        #expect(peak >= 1 && peak <= MediaPreviews.maxConcurrentScans)

        // Two callers request the same uncached file; cancelling the first must not break the second.
        let shared = try fixture.tone("shared-cancel", duration: 2)
        let sharedURL = fixture.root.appending(path: shared.relativePath)
        let first = Task { try await previews.waveform(for: shared, url: sharedURL) }
        let second = Task { try await previews.waveform(for: shared, url: sharedURL) }
        first.cancel()
        let result = try await second.value
        #expect((result.max() ?? 0) > 0.4)
        _ = try? await first.value
    }
}
