import AVFoundation
import Foundation
import Testing
@testable import ClipShadows

/// Exports explain what went wrong in plain words and never leave a partial file behind.
@Suite(.serialized, .hangGuard)
struct ReliabilityTests {
    private func project(_ fixture: Fixture, seconds: Double = 2) throws -> ClipProject {
        var still = try fixture.still("red", color: .red)
        still.duration = seconds
        var draft = ClipProject()
        draft.mediaPool = [still]
        draft.append(still)
        return draft
    }

    @Test func destinationRemovedDuringExportIsExplainedAndLeavesNothing() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let library = try ProjectLibrary(root: fixture.root)
        let p = try project(fixture, seconds: 3)
        let folder = fixture.root.appending(path: "Drive", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: "Movie.mp4")
        do {
            try await HardwareExporter.export(project: p, resolveURL: fixture.resolver(p), codec: .h264, canvas: .hd1080p16x9,
                                              fps: .fps30, destinationURL: url, ledger: library.staging) { progress, _ in
                if progress > 0.3, FileManager.default.fileExists(atPath: folder.path) {
                    try? FileManager.default.removeItem(at: folder)
                }
            }
            Issue.record("The export should fail when its folder disappears.")
        } catch let error as EditorError {
            let message = try #require(error.errorDescription)
            #expect(message.contains("“Drive” is no longer available"), "\(message)")
        }
        #expect(!FileManager.default.fileExists(atPath: folder.path))
        let leftovers = try FileManager.default.contentsOfDirectory(atPath: fixture.root.path).filter { $0.hasPrefix(".clipshadows-") }
        #expect(leftovers.isEmpty)
        // The folder may be a disconnected volume. Keep only its retry record until it returns.
        let records = try FileManager.default.contentsOfDirectory(at: library.staging.directory, includingPropertiesForKeys: nil)
        let record = try #require(records.count == 1 ? records.first : nil)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        var entry = try decoder.decode(StagingLedger.Entry.self, from: Data(contentsOf: record))
        #expect(StagingLedger.isOwnedName(URL(fileURLWithPath: entry.path).lastPathComponent))
        entry.started -= 1 // simulate a subsequent launch
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(entry).write(to: record)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        _ = library.staging.sweep(media: library.media)
        #expect(!FileManager.default.fileExists(atPath: record.path))
    }

    @Test func failuresAreExplainedInPlainWords() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let url = fixture.root.appending(path: "Movie.mp4")
        let full = [
            NSError(domain: NSCocoaErrorDomain, code: NSFileWriteOutOfSpaceError),
            NSError(domain: AVFoundationErrorDomain, code: AVError.Code.diskFull.rawValue),
            NSError(domain: AVFoundationErrorDomain, code: -11800,
                    userInfo: [NSUnderlyingErrorKey: NSError(domain: NSPOSIXErrorDomain, code: Int(ENOSPC))])
        ]
        for error in full {
            let message = try #require(ExportFailure.explain(error, destination: url).errorDescription)
            #expect(message.hasPrefix("There isn’t enough free space on “"), "\(message)")
            #expect(message.contains("No partial file was left behind"))
        }
        let denied = ExportFailure.explain(NSError(domain: NSPOSIXErrorDomain, code: Int(EACCES)), destination: url)
        #expect(denied.errorDescription?.hasPrefix("ClipShadows can’t write to") == true)
        let gone = ExportFailure.explain(NSError(domain: NSCocoaErrorDomain, code: NSFileNoSuchFileError),
                                         destination: fixture.root.appending(path: "Missing/Movie.mp4"))
        #expect(gone.errorDescription?.contains("“Missing” is no longer available") == true)
        // Our own messages pass through unchanged, and unknown failures keep their detail.
        #expect(ExportFailure.explain(EditorError("Exact."), destination: url) == EditorError("Exact."))
        let other = ExportFailure.explain(NSError(domain: "Test", code: 1, userInfo: [NSLocalizedDescriptionKey: "Odd."]),
                                          destination: url)
        #expect(other.errorDescription == "The movie couldn’t be finished. Odd.")
    }

    @Test func spaceIsCheckedBeforeEncoding() async throws {
        let estimate = ExportFailure.estimatedBytes(codec: .h264, canvas: .hd1080p16x9, fps: .fps30, seconds: 60)
        #expect(estimate > 100_000_000 && estimate < 120_000_000)
        #expect(ExportFailure.estimatedBytes(codec: .proRes422HQ, canvas: .uhd4K16x9, fps: .fps30, seconds: 1)
                > ExportFailure.estimatedBytes(codec: .hevc, canvas: .uhd4K16x9, fps: .fps30, seconds: 1) * 10)
        let folder = FileManager.default.temporaryDirectory
        #expect(throws: Never.self) { try ExportFailure.checkSpace(at: folder, needs: 10, available: 1_000) }
        #expect {
            try ExportFailure.checkSpace(at: folder, needs: 2_000_000_000, available: 1_000_000)
        } throws: { error in
            (error as? EditorError)?.errorDescription?.contains("This movie needs about 2 GB") == true
        }
    }

    /// Mounts a new 4 MB HFS+ image for `body`. Where `hdiutil attach` is refused, as on some
    /// hosts, `diskutil image attach` is tried. Never writes unless the tiny volume mounted.
    private func withSmallVolume(_ fixture: Fixture, _ body: (URL) async throws -> Void) async throws {
        let image = fixture.root.appending(path: "small.dmg")
        let mount = fixture.root.appending(path: "Small", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: mount, withIntermediateDirectories: true)
        func run(_ tool: String, _ arguments: [String]) -> Bool {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: tool)
            process.arguments = arguments
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            guard (try? process.run()) != nil else { return false }
            process.waitUntilExit()
            return process.terminationStatus == 0
        }
        try #require(run("/usr/bin/hdiutil", ["create", "-size", "4m", "-fs", "HFS+", "-volname", "CSFull", image.path]))
        let attached = run("/usr/bin/hdiutil", ["attach", "-nobrowse", "-mountpoint", mount.path, image.path])
            || run("/usr/sbin/diskutil", ["image", "attach", "--mountOptions", "nobrowse", "--mountPoint", mount.path, image.path])
        try #require(attached, "Neither hdiutil nor diskutil could attach the test image.")
        defer {
            if !run("/usr/bin/hdiutil", ["detach", "-force", mount.path]) { _ = run("/usr/sbin/diskutil", ["eject", mount.path]) }
        }
        let info = try mount.resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeNameKey])
        try #require(info.volumeName == "CSFull")
        let capacity = try #require(info.volumeTotalCapacity)
        try #require(capacity > 0 && capacity <= 5 * 1024 * 1024)
        try await body(mount)
    }

    /// Fills a real 4 MB disk image, so it runs only with CLIPSHADOWS_DISK_TESTS=1.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["CLIPSHADOWS_DISK_TESTS"] == "1"))
    func fullDiskIsExplainedAndLeavesNothing() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        try await withSmallVolume(fixture) { mount in
            let p = try project(fixture, seconds: 4)
            let url = mount.appending(path: "Movie.mov")
            // The estimate refuses first.
            await #expect(throws: EditorError.self) {
                try await HardwareExporter.export(project: p, resolveURL: fixture.resolver(p), codec: .proRes422HQ,
                                                  canvas: .hd1080p16x9, fps: .fps30, destinationURL: url) { _, _ in }
            }
            // Without the estimate the disk fills during encoding. A flat generated frame compresses so
            // well that four seconds of ProRes can fit in 4 MB, so leave only 1 MB free first.
            let free = try #require(try mount.resourceValues(forKeys: [.volumeAvailableCapacityKey]).volumeAvailableCapacity)
            let filler = mount.appending(path: "filler")
            try Data(count: max(0, free - 1_000_000)).write(to: filler)
            defer { try? FileManager.default.removeItem(at: filler) }
            do {
                try await ExportFailure.$skipsSpaceCheck.withValue(true) {
                    try await HardwareExporter.export(project: p, resolveURL: fixture.resolver(p), codec: .proRes422HQ,
                                                      canvas: .hd1080p16x9, fps: .fps30, destinationURL: url) { _, _ in }
                }
                Issue.record("A 4 MB disk cannot hold four seconds of ProRes.")
            } catch let error as EditorError {
                #expect(error.errorDescription?.contains("There isn’t enough free space on “CSFull”") == true,
                        "\(error.errorDescription ?? "")")
            }
            let left = try FileManager.default.contentsOfDirectory(atPath: mount.path).filter { !$0.hasPrefix(".fseventsd") && !$0.hasPrefix(".Trashes") && $0 != ".HFS+ Private Directory Data\r" && !$0.hasPrefix(".journal") && $0 != ".autodiskmounted" && $0 != "filler" }
            #expect(left.isEmpty, "\(left)")
        }
    }

    /// Save a Copy, package import and new projects create a project file. On a full volume that
    /// used to leave an empty project, listed as unreadable. CLIPSHADOWS_DISK_TESTS=1.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["CLIPSHADOWS_DISK_TESTS"] == "1"))
    func fullDiskCopyLeavesNoPartialProject() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        try await withSmallVolume(fixture) { mount in
            let library = try ProjectLibrary(root: mount)
            var project = Fixture.project(count: 1)
            for _ in 0..<4_000 { project.append(project.mediaPool[0]) }
            let free = try #require(try mount.resourceValues(forKeys: [.volumeAvailableCapacityKey]).volumeAvailableCapacity)
            let filler = mount.appending(path: "filler")
            try Data(count: max(0, free - 256 * 1024)).write(to: filler)
            #expect(throws: (any Error).self) { try library.create(project) }
            #expect(try library.list().isEmpty)
            let projects = try FileManager.default.contentsOfDirectory(atPath: mount.appending(path: "ClipData/Projects").path)
            #expect(projects.isEmpty, "\(projects)")
        }
    }
}
