import Foundation
import Testing
@testable import ClipShadows

/// Staging left by a crash or force quit is removed at the next launch, and only staging the app owns.
@Suite(.serialized, .hangGuard)
struct CleanupTests {
    private func deadProcess() throws -> (pid: Int32, started: Int64) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/true")
        try process.run()
        let pid = process.processIdentifier
        let started = StagingLedger.startTime(of: pid) ?? 1
        process.waitUntilExit()
        return (pid, started)
    }

    private func write(_ entry: StagingLedger.Entry, to ledger: StagingLedger) throws {
        try FileManager.default.createDirectory(at: ledger.directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(entry).write(to: ledger.directory.appending(path: "\(UUID()).json"))
    }

    @Test func ownedNamesAreStrict() {
        let id = UUID().uuidString
        #expect(StagingLedger.isOwnedName(".clipshadows-\(id).mp4"))
        #expect(StagingLedger.isOwnedName(".package-\(id)"))
        #expect(StagingLedger.isOwnedName(".import-\(id).mov"))
        #expect(!StagingLedger.isOwnedName("Holiday.mp4"))
        #expect(!StagingLedger.isOwnedName(".clipshadows-not-a-uuid.mp4"))
        #expect(!StagingLedger.isOwnedName(".import-\(id).mov/extra"))
        #expect(!StagingLedger.isOwnedName(".import-\(id)-copy"))
        #expect(!StagingLedger.isOwnedName("\(id).mov"))
    }

    @Test func crashedStagingIsRemovedAndLiveStagingKept() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let library = try ProjectLibrary(root: fixture.root)
        let ledger = library.staging
        let movies = fixture.root.appending(path: "Movies", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: movies, withIntermediateDirectories: true)
        let fm = FileManager.default

        // A crashed export, a crashed package write and an import from a process that still runs.
        let crashedMovie = movies.appending(path: ".clipshadows-\(UUID()).mp4")
        let crashedPackage = movies.appending(path: ".package-\(UUID())", directoryHint: .isDirectory)
        let running = library.media.appending(path: ".import-\(UUID()).mov")
        try Data(repeating: 1, count: 4096).write(to: crashedMovie)
        try fm.createDirectory(at: crashedPackage.appending(path: "Media"), withIntermediateDirectories: true)
        try Data([1]).write(to: running)
        let dead = try deadProcess()
        try write(.init(path: crashedMovie.path, pid: dead.pid, started: dead.started, created: .now), to: ledger)
        try write(.init(path: crashedPackage.path, pid: dead.pid, started: dead.started, created: .now), to: ledger)
        #expect(ledger.register(running) != nil)

        // A record must never delete a file the user owns, even if it names one.
        let precious = movies.appending(path: "Holiday.mp4")
        try Data([7]).write(to: precious)
        try write(.init(path: precious.path, pid: dead.pid, started: dead.started, created: .now), to: ledger)
        // A recycled pid with a different start time is not the owner.
        let recycled = movies.appending(path: ".clipshadows-\(UUID()).mov")
        try Data([2]).write(to: recycled)
        try write(.init(path: recycled.path, pid: getpid(), started: StagingLedger.currentStart - 5, created: .now), to: ledger)

        let sweep = ledger.sweep(media: library.media)
        #expect(Set(sweep.removed.map(\.lastPathComponent))
                == Set([crashedMovie, crashedPackage, recycled].map(\.lastPathComponent)))
        #expect(sweep.kept == 1)
        #expect(!fm.fileExists(atPath: crashedMovie.path))
        #expect(!fm.fileExists(atPath: crashedPackage.path))
        #expect(!fm.fileExists(atPath: recycled.path))
        #expect(fm.fileExists(atPath: running.path))
        #expect(fm.fileExists(atPath: precious.path))
        #expect(try fm.contentsOfDirectory(atPath: ledger.directory.path).count == 1)
    }

    @Test func unregisteredImportsFromVersionOneAreRemovedOnlyWhenOld() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let library = try ProjectLibrary(root: fixture.root)
        let fm = FileManager.default
        let old = library.media.appending(path: ".import-\(UUID())", directoryHint: .isDirectory)
        let fresh = library.media.appending(path: ".import-\(UUID())", directoryHint: .isDirectory)
        let media = library.media.appending(path: "\(UUID()).mov")
        let hidden = library.media.appending(path: ".DS_Store")
        for folder in [old, fresh] { try fm.createDirectory(at: folder, withIntermediateDirectories: true) }
        try Data([1]).write(to: old.appending(path: "a.mov"))
        try Data([1]).write(to: fresh.appending(path: "b.mov"))
        try Data([1]).write(to: media)
        try Data([1]).write(to: hidden)
        let past = Date.now.addingTimeInterval(-7_200)
        for item in [old, old.appending(path: "a.mov"), media, hidden] {
            try fm.setAttributes([.modificationDate: past], ofItemAtPath: item.path)
        }
        let sweep = library.staging.sweep(media: library.media)
        #expect(sweep.removed.map(\.lastPathComponent) == [old.lastPathComponent])
        #expect(fm.fileExists(atPath: fresh.path))
        #expect(fm.fileExists(atPath: media.path))
        #expect(fm.fileExists(atPath: hidden.path))
    }

    @Test @MainActor func launchRemovesACrashedExport() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let library = try ProjectLibrary(root: fixture.root)
        let orphan = fixture.root.appending(path: ".clipshadows-\(UUID()).mp4")
        try Data(repeating: 0, count: 1024).write(to: orphan)
        let dead = try deadProcess()
        try write(.init(path: orphan.path, pid: dead.pid, started: dead.started, created: .now), to: library.staging)
        let editor = EditorStore(root: fixture.root, previewEnabled: false)
        let sweep = await editor.launchCleanup?.value
        #expect(sweep?.removed.map(\.lastPathComponent) == [orphan.lastPathComponent])
        #expect(!FileManager.default.fileExists(atPath: orphan.path))
    }

    @Test func finishedAndCancelledWorkLeavesNoStagingOrRecords() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let library = try ProjectLibrary(root: fixture.root)
        let red = try fixture.still("red", color: .red)
        var draft = ClipProject()
        draft.mediaPool = [red]
        draft.append(red)
        let project = draft
        let out = fixture.root.appending(path: "Out", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        try await HardwareExporter.export(project: project, resolveURL: fixture.resolver(project), codec: .h264,
                                          canvas: .square1x1, fps: .fps30, destinationURL: out.appending(path: "done.mp4"),
                                          ledger: library.staging) { _, _ in }
        let cancelled = Task {
            try await HardwareExporter.export(project: project, resolveURL: fixture.resolver(project), codec: .h264,
                                              canvas: .square1x1, fps: .fps30, destinationURL: out.appending(path: "stop.mp4"),
                                              ledger: library.staging) { progress, _ in
                if progress > 0.1 { withUnsafeCurrentTask { $0?.cancel() } }
            }
        }
        await #expect(throws: CancellationError.self) { try await cancelled.value }
        // Imports stage under a hidden name and rename when complete.
        let source = fixture.root.appending(path: red.relativePath)
        let imported = try await MediaImporter.copy(source, into: library.media, ledger: library.staging)
        let contents = try FileManager.default.contentsOfDirectory(atPath: out.path)
        #expect(contents == ["done.mp4"])
        #expect(try FileManager.default.contentsOfDirectory(atPath: library.media.path) == [imported.relativePath])
        #expect((try? FileManager.default.contentsOfDirectory(atPath: library.staging.directory.path)) ?? [] == [])
    }
}
