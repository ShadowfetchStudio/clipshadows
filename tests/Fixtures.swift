import Foundation
@testable import ClipShadows

/// Each test owns its temporary directory. Never touch the user's real library.
struct Fixture {
    let root: URL
    init() throws {
        _ = CooperativePool.processLimit
        let parent = ProcessInfo.processInfo.environment["CS_TEST_ROOT"].map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.temporaryDirectory
        root = parent.appending(path: "cs-test-\(UUID())", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }
    func cleanUp() { try? FileManager.default.removeItem(at: root) }

    static func project(count: Int = 2) -> ClipProject {
        var project = ClipProject()
        let media = MediaAsset(id: UUID(), name: "Sample", relativePath: "sample.mov", kind: .video,
                               duration: 10, width: 640, height: 360, fps: 30, hasAudio: true, addedAt: .now)
        project.mediaPool = [media]
        for i in 0..<count {
            project.clips.append(TimelineClip(id: UUID(), mediaId: media.id, name: media.name, track: .videoMain,
                                              timelineStart: 5 * Double(i), sourceStart: 2, sourceEnd: 7))
        }
        return project
    }
}
