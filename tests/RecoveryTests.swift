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

    /// A save writes a hidden temporary file beside the project and renames it into place. Killing
    /// the app between the two left that file in the library for good, once per crash. Launch now
    /// removes such files after an hour, and leaves recent ones (another editor may be saving) and
    /// anything that is not a temporary copy of a library file.
    @Test @MainActor func launchRemovesSaveLeftoversFromACrash() async throws {
        let f = try Fixture()
        defer { f.cleanUp() }
        let lib = try ProjectLibrary(root: f.root)
        var p = Fixture.project()
        p.name = "Harbor"
        let saved = try lib.create(p)
        try lib.activate(saved)
        let projects = saved.url.deletingLastPathComponent()
        let data = projects.deletingLastPathComponent()
        let hourAgo = Date.now.addingTimeInterval(-3_700)
        func file(_ directory: URL, _ name: String, modified: Date) throws -> URL {
            let url = directory.appending(path: name)
            try Data("partial".utf8).write(to: url)
            try FileManager.default.setAttributes([.modificationDate: modified], ofItemAtPath: url.path)
            return url
        }
        let name = saved.url.lastPathComponent
        let stale = try [file(projects, name + ".previous.sb-299b4681-3AtOIU", modified: hourAgo),
                         file(projects, name + ".sb-0a1b2c3d-Zz09Qq", modified: hourAgo),
                         file(data, "current.txt.sb-1f2e3d4c-AbCdEf", modified: hourAgo)]
        let kept = try [file(projects, name + ".sb-5e6f7a8b-NewOne", modified: .now),
                        file(projects, "notes.txt.sb-299b4681-3AtOIU", modified: hourAgo),
                        file(projects, "Harbor.json.sb-299b4681-3AtOIU", modified: hourAgo),
                        file(data, "media.sb-299b4681-3AtOIU", modified: hourAgo)]
        let editor = EditorStore(root: f.root, previewEnabled: false)
        let sweep = try #require(await editor.launchCleanup?.value)
        #expect(Set(sweep.removed.map(\.lastPathComponent)) == Set(stale.map(\.lastPathComponent)))
        #expect(stale.allSatisfy { !FileManager.default.fileExists(atPath: $0.path) })
        #expect(kept.allSatisfy { FileManager.default.fileExists(atPath: $0.path) })
        #expect(editor.project.name == "Harbor" && editor.errorBanner == nil)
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
