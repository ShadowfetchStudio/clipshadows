import Foundation
import Testing
@testable import ClipShadows

@Suite(.hangGuard)
struct TimelineTests {
    /// Each clip's context menu enables Move Earlier and Move Later. Asking `neighbor(of:)` for
    /// every clip scanned the whole timeline per clip, so opening 5,000 clips took 18 seconds of
    /// layout. Track start bounds answer the same question for every clip in one pass.
    @Test func startBoundsAgreeWithNeighbors() {
        var rng = SplitMix(seed: 7)
        for round in 0..<40 {
            var project = Fixture.project(count: 0)
            for track in TrackKind.allCases {
                var time = 0.0
                for _ in 0..<Int(rng.next() % 6) {
                    time += Double(rng.next() % 4)
                    project.clips.append(TimelineClip(id: UUID(), mediaId: UUID(), name: "c", track: track,
                                                      timelineStart: time, sourceStart: 0, sourceEnd: 1))
                    time += 1
                }
            }
            project.clips.shuffle(using: &rng)
            let bounds = ClipProject.startBounds(of: project.clips)
            for clip in project.clips {
                let range = try! #require(bounds[clip.track])
                #expect((project.neighbor(of: clip, forward: false) != nil) == (clip.timelineStart > range.lowerBound), "round \(round)")
                #expect((project.neighbor(of: clip, forward: true) != nil) == (clip.timelineStart < range.upperBound), "round \(round)")
            }
        }
    }

    @Test func splitPreservesRetimeAndOutsideFades() throws {
        var project = Fixture.project()
        project.clips[0].speed = 2
        project.clips[0].fadeIn = 0.3
        project.clips[0].fadeOut = 0.2
        project.clips[0].transitionIn = .zoomPunch
        let id = project.clips[0].id
        #expect(project.split(id, at: 0) == nil)
        let splitID = project.split(id, at: 1.002)
        let right = try #require(splitID)
        #expect(project.clips[1].id == right)
        #expect(project.clips[1].sourceStart == 4)
        #expect(project.clips[0].fadeOut == 0)
        #expect(project.clips[1].fadeIn == 0)
        #expect(project.clips[1].transitionIn == .cut)
        #expect(project.clips[1].timelineEnd == 2.5)
    }

    @Test func trimAndRetimeRespectLaneAndGaps() {
        var project = Fixture.project(count: 3)
        project.clips[1].timelineStart = 5.5
        project.clips[2].track = .audioVoice
        var clip = project.clips[0]
        clip.speed = 0.5
        project.updateClip(clip)
        #expect(project.clips[1].timelineStart == 10.5)
        #expect(project.clips[2].timelineStart == 10)
        project.trim(clip.id, edge: .start, to: 2)
        #expect(project.clips[0].sourceStart == 3)
        #expect(project.clips[0].timelineStart == 2)
        project.trim(clip.id, edge: .end, to: 300)
        #expect(project.clips[0].timelineEnd <= project.clips[1].timelineStart)
        project.trim(clip.id, edge: .start, to: -5)
        #expect(project.clips[0].timelineStart == 0)
        project.removeClip(clip.id, ripple: true)
        #expect(project.clips[0].timelineStart == 0)
        #expect(project.clips[1].timelineStart == 10)
    }

    @Test func markerNavigationAndSnapping() {
        var project = Fixture.project()
        project.addMarker(at: 2.003)
        project.addMarker(at: 2)
        project.addMarker(at: 6.4)
        #expect(project.markers.count == 2)
        #expect(project.snap(1.95, threshold: 0.1) == 2)
        #expect(project.snap(4.96, threshold: 0.1) == 5)
        #expect(project.snap(4.84, threshold: 0.1) == 4.833333333333333)
        #expect(project.markerTime(from: 2, forward: true) == 6.4)
        #expect(project.markerTime(from: 2, forward: false) == nil)
        #expect(project.markerTime(from: 9, forward: false) == 6.4)
    }

    @Test func moveDoesNotOverwriteOtherClips() {
        var project = Fixture.project()
        let id = project.clips[0].id
        project.move(id, to: 3.2)
        #expect(project.clips[0].timelineStart == 0)
        project.move(id, to: 11.002)
        #expect(project.clips[0].timelineStart == 11)
        project.move(id, to: -100)
        #expect(project.clips[0].timelineStart == 0)
    }

    @Test func shortClipsAndTimecode() {
        var project = Fixture.project(count: 1)
        project.clips[0].sourceEnd = 2.04
        #expect(abs(project.totalDuration - 0.04) < 0.0001)
        #expect(TimecodeFormatter.format(.infinity) == "00:00:00:00")
        #expect(TimecodeFormatter.format(59.9999) == "00:01:00:00")
        #expect(TimecodeFormatter.parse("00:01:00:12", fps: 24) == 60.5)
        #expect(TimecodeFormatter.parse("1:60:00", fps: 30) == nil)
    }

    @Test func shiftFollowingKeepsLinkedCaptionsValid() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let library = try ProjectLibrary(root: fixture.root)
        var project = Fixture.project(count: 2)
        // A caption linked to clip 1 whose span falls before the negative shift must never
        // produce an inverted (endTime <= startTime) cue that fails project validation.
        let clip1 = project.clips[1]
        project.captions = [
            CaptionCue(id: UUID(), text: "Early", startTime: 0.5, endTime: 2.0, linkedClipID: clip1.id),
            CaptionCue(id: UUID(), text: "Partial", startTime: 4.0, endTime: 6.5, linkedClipID: clip1.id),
            CaptionCue(id: UUID(), text: "Normal", startTime: 6.0, endTime: 7.5, linkedClipID: clip1.id)
        ]
        project.removeClip(project.clips[0].id, ripple: true)
        try library.validate(project)
        #expect(project.captions.map(\.text) == ["Partial", "Normal"])
        #expect(project.captions[0].startTime == 0)
        #expect(abs(project.captions[0].endTime - 1.5) < 0.0001)
    }
}
