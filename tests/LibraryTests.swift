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

    /// A crash while creating a project (new, Save a Copy or package import) must never leave a
    /// partial project. StressTests/crashChild in copy mode reproduces the crash itself.
    @Test func createPublishesOnlyCompleteProjects() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let fm = FileManager.default
        let library = try ProjectLibrary(root: fixture.root)
        let project = Fixture.project()
        let revision = try library.create(project)
        let folder = revision.url.deletingLastPathComponent()
        #expect(try library.open(revision.url).project.id == project.id)
        #expect(try fm.contentsOfDirectory(atPath: folder.path) == [revision.url.lastPathComponent])

        // An existing file with the same name is never replaced, and nothing is left beside it.
        let other = Data("another file".utf8)
        try fm.removeItem(at: revision.url)
        try other.write(to: revision.url)
        #expect(throws: (any Error).self) { try library.create(project) }
        #expect(try Data(contentsOf: revision.url) == other)
        #expect(try fm.contentsOfDirectory(atPath: folder.path) == [revision.url.lastPathComponent])

        // The hidden copy a crash leaves behind is not listed and is removed once it is old.
        try fm.removeItem(at: revision.url)
        let leftover = revision.url.appendingPathExtension("sb-create-\(UUID().uuidString)")
        try Data("{\"partial".utf8).write(to: leftover)
        #expect(try library.list().isEmpty)
        try fm.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -7_200)], ofItemAtPath: leftover.path)
        #expect(library.removeInterruptedSaves().map(\.lastPathComponent) == [leftover.lastPathComponent])
        #expect(try fm.contentsOfDirectory(atPath: folder.path).isEmpty)
    }
}
