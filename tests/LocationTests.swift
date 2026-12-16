import Foundation
import Testing
@testable import ClipShadows

@Suite(.hangGuard)
struct LocationTests {
    @Test func portableDefaults() {
        let base = URL(filePath: "/example", directoryHint: .isDirectory)
        let bundle = base.appending(path: "ClipShadows.app")
        #expect(ProjectLocation.root(environment: [:], bundle: bundle, support: base).path == "/example/ClipShadows")
        #expect(ProjectLocation.root(environment: ["CLIPSHADOWS_ROOT": "/alternate"]).path == "/alternate")
    }

    @Test func safeFileNames() {
        let base = URL(filePath: "/example", directoryHint: .isDirectory)
        #expect(ProjectLocation.mediaURL("../other", in: base) == nil)
        #expect(ProjectLocation.mediaURL("/", in: base) == nil)
        #expect(ProjectLocation.mediaURL(".", in: base) == nil)
        #expect(ProjectLocation.mediaURL("日.mov", in: base)?.lastPathComponent == "日.mov")
        #expect(ProjectLocation.filename(" .. ") == "Untitled")
        #expect(!ProjectLocation.filename("a/b:c").contains("/"))
        #expect(ProjectLocation.filename(String(repeating: "🎬", count: 100)).utf8.count <= 160)
    }
}
