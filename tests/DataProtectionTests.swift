import Foundation
import Testing
@testable import ClipShadows

@Suite(.hangGuard)
struct DataProtectionTests {
    private func record(_ item: URL, in ledger: StagingLedger, pid: Int32 = getpid(),
                        started: Int64 = StagingLedger.currentStart - 1) throws -> URL {
        try FileManager.default.createDirectory(at: ledger.directory, withIntermediateDirectories: true)
        let entry = StagingLedger.Entry(path: item.path, pid: pid, started: started, created: .now)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let url = ledger.directory.appending(path: "\(UUID()).json")
        try encoder.encode(entry).write(to: url)
        return url
    }

    @Test func sweepLeavesUnrelatedEntriesAndUncertainOwnersAlone() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let library = try ProjectLibrary(root: fixture.root)
        let ledger = library.staging
        let fm = FileManager.default
        let running = library.media.appending(path: ".import-\(UUID()).mov")
        try Data([1]).write(to: running)
        let registration = try record(running, in: ledger, started: 0)
        let notes = ledger.directory.appending(path: "notes.json")
        let folder = ledger.directory.appending(path: "\(UUID()).json")
        try Data([2]).write(to: notes)
        try fm.createDirectory(at: folder, withIntermediateDirectories: false)
        let movieFolder = fixture.root.appending(path: ".clipshadows-\(UUID()).mov")
        try fm.createDirectory(at: movieFolder, withIntermediateDirectories: false)
        _ = try record(movieFolder, in: ledger)
        _ = ledger.sweep(media: library.media, unregisteredAge: 0)
        for url in [notes, folder, running, registration, movieFolder] {
            #expect(fm.fileExists(atPath: url.path), "\(url.lastPathComponent) should be preserved")
        }
    }

    @Test func unusualDestinationNamesDoNotPreventCleanup() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        for name in ["movie", "my.cut.mov", "movie.with-a-custom-extension"] {
            let destination = try ExportDestination(url: fixture.root.appending(path: name), replace: false)
            let cleanup = StagingLedger.cleanupAction(for: destination.staging, ledger: nil)
            try Data([1]).write(to: destination.staging)
            cleanup()
            #expect(!FileManager.default.fileExists(atPath: destination.staging.path))
        }
    }

    @Test func liveCleanupRefusesReplacedFolder() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let ledger = try ProjectLibrary(root: fixture.root).staging
        let fm = FileManager.default
        let folder = fixture.root.appending(path: "Destination")
        try fm.createDirectory(at: folder, withIntermediateDirectories: false)
        let file = folder.appending(path: ".clipshadows-\(UUID()).mov")
        let ticket = try #require(ledger.register(file))
        try fm.moveItem(at: folder, to: fixture.root.appending(path: "Original"))
        try fm.createDirectory(at: folder, withIntermediateDirectories: false)
        try Data([42]).write(to: file)
        ledger.finish(ticket)
        #expect(fm.fileExists(atPath: file.path))
    }

    @Test func inaccessibleParentKeepsTicketForNextLaunch() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let library = try ProjectLibrary(root: fixture.root)
        let ledger = library.staging
        let fm = FileManager.default
        let absent = fixture.root.appending(path: "Disconnected")
        let file = absent.appending(path: ".clipshadows-\(UUID()).mp4")
        let ticket = try record(file, in: ledger)
        _ = ledger.sweep(media: library.media)
        #expect(fm.fileExists(atPath: ticket.path))
        try fm.createDirectory(at: absent, withIntermediateDirectories: false)
        try Data([8]).write(to: file)
        _ = ledger.sweep(media: library.media)
        #expect(!fm.fileExists(atPath: ticket.path))
        #expect(!fm.fileExists(atPath: file.path))
    }

    @Test func linkedDestinationDoesNotRedirectDeletion() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let library = try ProjectLibrary(root: fixture.root)
        let fm = FileManager.default
        let link = fixture.root.appending(path: "Old destination")
        try fm.createSymbolicLink(at: link, withDestinationURL: library.media)
        let item = link.appending(path: ".clipshadows-\(UUID()).mp4")
        try Data([1]).write(to: item)
        let ticket = try record(item, in: library.staging)
        _ = library.staging.sweep(media: library.media)
        #expect(fm.fileExists(atPath: item.path))
        #expect(fm.fileExists(atPath: ticket.path))
    }

    @Test func linkedLedgerNeverRemovesForeignRecords() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let library = try ProjectLibrary(root: fixture.root)
        let foreign = StagingLedger(directory: fixture.root.appending(path: "Other"))
        let file = fixture.root.appending(path: ".clipshadows-\(UUID()).mp4")
        try Data([2]).write(to: file)
        let registration = try record(file, in: foreign)
        let fm = FileManager.default
        try fm.createSymbolicLink(at: library.staging.directory, withDestinationURL: foreign.directory)
        _ = library.staging.sweep(media: library.media)
        #expect(fm.fileExists(atPath: registration.path))
        #expect(fm.fileExists(atPath: file.path))
        #expect(library.staging.register(file) == nil)
    }

    @Test @MainActor func staleRelinkDoesNotLeaveAnUnreferencedCopy() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let store = EditorStore(root: fixture.root, previewEnabled: false)
        let original = try fixture.tone("original")
        let replacement = try fixture.tone("replacement")
        let url = fixture.root.appending(path: replacement.relativePath)
        await store.importFiles([fixture.root.appending(path: original.relativePath)], addToTimeline: true)
        let files = try FileManager.default.contentsOfDirectory(atPath: store.mediaDir.path)
        var stale = try #require(store.project.mediaPool.first)
        stale.name += " (changed)"
        await store.relink(stale, to: url)
        #expect(store.errorBanner != nil)
        #expect(try FileManager.default.contentsOfDirectory(atPath: store.mediaDir.path) == files)
        #expect(FileManager.default.fileExists(atPath: url.path))
    }

    @Test @MainActor func cancelledBatchDoesNotReportAnImportError() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let store = EditorStore(root: fixture.root, previewEnabled: false)
        let file = try fixture.tone("audio")
        let url = fixture.root.appending(path: file.relativePath)
        let task = Task { @MainActor in
            withUnsafeCurrentTask { $0?.cancel() }
            await store.importFiles([url, url], addToTimeline: true)
        }
        await task.value
        #expect(store.project.mediaPool.isEmpty)
        #expect(store.errorBanner == nil)
        #expect(store.statusBanner == "Import cancelled")
        #expect(!store.isImporting)
        #expect(try FileManager.default.contentsOfDirectory(atPath: store.mediaDir.path).isEmpty)
    }
}
