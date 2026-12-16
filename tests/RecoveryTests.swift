import Foundation
import Testing
@testable import ClipShadows

@Suite(.hangGuard)
struct RecoveryTests {
    @Test @MainActor func missingPrimaryCanBeFoundAndRecoveredWithoutChangingTheOriginal() throws {
        let f = try Fixture()
        defer { f.cleanUp() }
        let lib = try ProjectLibrary(root: f.root)
        var p = Fixture.project()
        p.name = "Lake walk"
        let initial = try lib.create(p)
        p.name = "Revised"
        let saved = try lib.save(p, replacing: initial)
        try lib.activate(saved)
        let previous = lib.backupURL(saved.url)
        let bytes = try Data(contentsOf: previous)
        try FileManager.default.removeItem(at: saved.url)
        let store = EditorStore(root: f.root, previewEnabled: false)
        #expect(store.errorRecovery == .openProjects)
        let row = try #require(try lib.list().first)
        #expect(row.url == saved.url && !row.isReadable && row.name == "Lake walk")
        store.openProject(row.url, recovering: true)
        #expect(store.project.name == "Lake walk Recovered")
        #expect(store.project.id != initial.project.id)
        #expect(try Data(contentsOf: previous) == bytes)
        #expect(!FileManager.default.fileExists(atPath: saved.url.path))
    }

    @Test func brokenPrimaryUsesPreviousTitleAndDuration() throws {
        let f = try Fixture()
        defer { f.cleanUp() }
        let lib = try ProjectLibrary(root: f.root)
        var p = Fixture.project()
        p.name = "Lost coast"
        let a = try lib.create(p)
        p.name = "Second"
        _ = try lib.save(p, replacing: a)
        try Data("bad".utf8).write(to: a.url)
        let row = try #require(try lib.list().first)
        #expect(row.name == "Lost coast" && row.duration == 10 && !row.isReadable)
    }

    @Test func badRecoveryAndInaccessibleLibraryAreDistinct() throws {
        let f = try Fixture()
        defer { f.cleanUp() }
        let lib = try ProjectLibrary(root: f.root)
        let initial = try lib.create(Fixture.project())
        let backup = lib.backupURL(initial.url)
        try ProjectLibrary.encoded(Fixture.project()).write(to: backup)
        #expect(try lib.list().first?.canRecover == false)
        #expect(throws: EditorError.self) { try lib.recoveryProject(for: initial.url) }
        try FileManager.default.removeItem(at: backup)
        try FileManager.default.createSymbolicLink(at: backup, withDestinationURL: initial.url)
        #expect(try lib.list().first?.canRecover == false)
        let folder = initial.url.deletingLastPathComponent()
        try FileManager.default.moveItem(at: folder, to: f.root.appending(path: "Detached"))
        #expect(throws: (any Error).self) { try lib.list() }
    }
}
