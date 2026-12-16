import Foundation
import Testing
@testable import ClipShadows

@Suite(.hangGuard)
struct TimelineTests {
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
}
