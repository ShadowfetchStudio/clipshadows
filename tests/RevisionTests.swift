import Darwin
import Foundation
import Testing
@testable import ClipShadows

@Suite(.hangGuard)
struct RevisionTests {
    @Test func writerContentionLeavesBothFilesUntouched() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let library = try ProjectLibrary(root: fixture.root)
        let first = try library.create(Fixture.project())
        var p = first.project
        p.name = "Second"
        let second = try library.save(p, replacing: first)
        let fd = Darwin.open(second.url.path, O_RDONLY | O_EXLOCK | O_NONBLOCK)
        try #require(fd >= 0)
        defer { close(fd) }
        p.name = "Third"
        #expect(throws: EditorError.self) { try library.save(p, replacing: second) }
        #expect(try library.open(first.url).project.name == "Second")
        #expect(try library.backup(of: second).name == first.project.name)
    }

    @Test func simultaneousWritersCannotBothCommit() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let library = try ProjectLibrary(root: fixture.root)
        for round in 0..<10 {
            let base = try library.create(Fixture.project(count: 25))
            let winners = await withTaskGroup(of: String?.self) { group in
                for i in 0..<8 {
                    group.addTask {
                        var p = base.project
                        p.name = "\(round)-\(i)"
                        return (try? library.save(p, replacing: base))?.project.name
                    }
                }
                var names: [String] = []
                for await name in group { if let name { names.append(name) } }
                return names
            }
            let latest = try library.open(base.url)
            try #require(winners == [latest.project.name])
            #expect(try library.backup(of: latest).name == base.project.name)
        }
    }

    @Test func projectSwitchDoesNotRewriteAnUnchangedPointer() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let library = try ProjectLibrary(root: fixture.root)
        let revision = try library.create(Fixture.project())
        try library.activate(revision)
        let pointer = library.directory.appending(path: "current.txt")
        let old = try FileManager.default.attributesOfItem(atPath: pointer.path)[.systemFileNumber] as? NSNumber
        try library.activate(revision)
        #expect(try FileManager.default.attributesOfItem(atPath: pointer.path)[.systemFileNumber] as? NSNumber == old)
    }
}
