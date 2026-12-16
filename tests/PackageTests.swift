import Foundation
import Testing
@testable import ClipShadows

@Suite(.hangGuard)
struct PackageTests {
    private let fm = FileManager.default

    @Test func packageIncludesOnlyUsedSourcesAndOpensIndependentCopies() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let sender = try ProjectLibrary(root: fixture.root.appending(path: "sender"))
        let receiver = try ProjectLibrary(root: fixture.root.appending(path: "receiver"))
        var source = try await SampleProject.make(in: sender.media)
        let unused = try fixture.tone("Unused")
        try fm.copyItem(at: fixture.root.appending(path: unused.relativePath),
                        to: sender.media.appending(path: unused.relativePath))
        source.mediaPool.append(unused)
        let project = source
        let target = fixture.root.appending(path: "Example.clipshadows")
        try await ProjectPackage.write(project, from: sender, to: target)
        let media = target.appending(path: "Media")
        #expect(try fm.contentsOfDirectory(atPath: media.path).count == 4)
        let manifest = try String(contentsOf: target.appending(path: "project.json"), encoding: .utf8)
        #expect(!manifest.contains(unused.name) && !manifest.contains(fixture.root.path))
        let first = try await ProjectPackage.read(target, into: receiver)
        #expect(first.project.id != source.id)
        #expect(first.project.name == source.name)
        #expect(first.project.clips == source.clips)
        #expect(first.project.captions == source.captions)
        #expect(first.project.markers == source.markers)
        #expect(first.project.mediaPool.map(\.name) == source.mediaPool.prefix(4).map(\.name))
        let second = try await ProjectPackage.read(target, into: receiver)
        #expect(second.project.id != first.project.id)
        #expect(try receiver.list().count == 2)
        for (a, b) in zip(first.project.mediaPool, second.project.mediaPool) {
            #expect(a.relativePath != b.relativePath)
            #expect(try Data(contentsOf: receiver.media.appending(path: a.relativePath)) ==
                    Data(contentsOf: receiver.media.appending(path: b.relativePath)))
        }
        await #expect(throws: (any Error).self) { try await ProjectPackage.write(project, from: sender, to: target) }
        #expect(try String(contentsOf: target.appending(path: "project.json"), encoding: .utf8) == manifest)
    }

    @Test func invalidOrMissingSourcesDoNotPublishPartialProjects() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let library = try ProjectLibrary(root: fixture.root)
        let receiver = try ProjectLibrary(root: fixture.root.appending(path: "receiver"))
        let project = try await SampleProject.make(in: library.media)
        let url = fixture.root.appending(path: "Moved.clipshadows")
        try await ProjectPackage.write(project, from: library, to: url)
        let manifest = try library.open(url.appending(path: "project.json")).project
        let media = url.appending(path: "Media")
        let file = media.appending(path: try #require(manifest.mediaPool.last).relativePath)
        let backup = fixture.root.appending(path: "outside.wav")
        try fm.moveItem(at: file, to: backup)
        await #expect(throws: (any Error).self) { try await ProjectPackage.read(url, into: receiver) }
        try fm.createSymbolicLink(at: file, withDestinationURL: backup)
        await #expect(throws: (any Error).self) { try await ProjectPackage.read(url, into: receiver) }
        try fm.removeItem(at: file)
        try Data("broken".utf8).write(to: file)
        await #expect(throws: (any Error).self) { try await ProjectPackage.read(url, into: receiver) }
        #expect(try receiver.list().isEmpty)
        #expect(try fm.contentsOfDirectory(atPath: receiver.media.path).isEmpty)
    }

    @Test func cancelledOrOfflineExportLeavesTheDestinationEmpty() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let library = try ProjectLibrary(root: fixture.root)
        let project = try await SampleProject.make(in: library.media)
        let folder = fixture.root.appending(path: "Export")
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: "Sample.clipshadows")
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            try await ProjectPackage.write(project, from: library, to: url)
        }
        await #expect(throws: CancellationError.self) { try await task.value }
        let audio = try #require(project.mediaPool.last)
        try fm.removeItem(at: library.media.appending(path: audio.relativePath))
        await #expect(throws: (any Error).self) { try await ProjectPackage.write(project, from: library, to: url) }
        #expect(try fm.contentsOfDirectory(atPath: folder.path).isEmpty)
    }

    @Test func titleOnlyPackagesNeedNoMedia() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let library = try ProjectLibrary(root: fixture.root)
        var p = ClipProject()
        p.captions = [CaptionCue(id: UUID(), text: "A title", startTime: 0, endTime: 2)]
        let url = fixture.root.appending(path: "Title.clipshadows")
        try await ProjectPackage.write(p, from: library, to: url)
        let saved = try await ProjectPackage.read(url, into: library)
        #expect(saved.project.captions == p.captions)
        #expect(saved.project.mediaPool.isEmpty)
    }

    @Test @MainActor func openingAPackagePreservesTheActiveEditAndActivatesACopy() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let editor = EditorStore(root: fixture.root, previewEnabled: false)
        let library = try #require(editor.library)
        let sample = try await SampleProject.make(in: library.media)
        let file = fixture.root.appending(path: "Alpine Light.clipshadows")
        try await ProjectPackage.write(sample, from: library, to: file)
        editor.newProject(named: "Pending", canvas: .portrait4x5, fps: .fps60)
        let original = try #require(editor.revision?.url)
        editor.edit("Rename") { $0.name = "Preserved" }
        editor.openPackage(file)
        await editor.toolTask?.value
        #expect(editor.errorBanner == nil)
        #expect(editor.project.id != sample.id)
        #expect(editor.project.clips == sample.clips)
        #expect(editor.project.name == sample.name)
        #expect(try library.current()?.project.id == editor.project.id)
        #expect(try library.open(original).project.name == "Preserved")
        #expect(!editor.undoManager.canUndo)
        #expect(!editor.busy)
    }
}
