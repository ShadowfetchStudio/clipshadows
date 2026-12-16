import Foundation
import Testing
@testable import ClipShadows

@Suite(.hangGuard)
struct LibraryTests {
    @Test func oldProjectsAndMultipleVersions() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let library = try ProjectLibrary(root: fixture.root)
        var original = Fixture.project()
        let url = library.legacyURL
        var json = try #require(JSONSerialization.jsonObject(with: ProjectLibrary.encoded(original)) as? [String: Any])
        json["markers"] = nil
        json["formatVersion"] = nil
        try JSONSerialization.data(withJSONObject: json).write(to: url)
        let initial = try library.open(url)
        #expect(initial.project.id == original.id)
        #expect(initial.project.markers.isEmpty)
        original.name = "Second revision"
        var revision = try library.save(original, replacing: initial)
        #expect(try library.open(url).project.name == original.name)
        #expect(try library.backup(of: revision).name == initial.project.name)
        let other = try library.create(ClipProject())
        try library.activate(other)
        #expect(try library.current()?.project.id == other.project.id)
        #expect(try library.list().count == 2)
        original.name = "Third revision"
        revision = try library.save(original, replacing: revision)
        #expect(try library.backup(of: revision).name == "Second revision")
    }

    @Test func externalChangesArePreserved() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let library = try ProjectLibrary(root: fixture.root)
        let revision = try library.create(Fixture.project())
        let bad = Data("{truncated".utf8)
        try bad.write(to: revision.url)
        #expect(throws: (any Error).self) { try library.save(revision.project, replacing: revision) }
        #expect(try Data(contentsOf: revision.url) == bad)
        #expect(throws: (any Error).self) { try library.open(revision.url) }
    }

    @Test func rejectsUnsafeOrFutureProjects() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let library = try ProjectLibrary(root: fixture.root)
        var project = Fixture.project()
        project.mediaPool[0].relativePath = "../escape"
        #expect(throws: (any Error).self) { try library.create(project) }
        project = Fixture.project()
        project.clips.append(project.clips[0])
        #expect(throws: (any Error).self) { try library.create(project) }
        project = Fixture.project()
        project.formatVersion = 100
        #expect(throws: (any Error).self) { try library.create(project) }
        project = Fixture.project()
        project.clips[0].speed = 0
        #expect(throws: (any Error).self) { try library.create(project) }
    }
}
