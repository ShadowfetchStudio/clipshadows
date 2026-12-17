import Foundation
import Testing
@testable import ClipShadows

@Suite(.serialized, .hangGuard) @MainActor
struct ExportHistoryTests {
    @Test func restoreOnlyTheOriginalFilesAndKeepProjectsSeparate() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let suite = "ExportHistory-" + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let editor = EditorStore(root: fixture.root, previewEnabled: false, exportDefaults: defaults)
        editor.makeProject(ClipProject())
        let first = try #require(editor.revision)
        let movie = fixture.root.appending(path: "First take #1.mov")
        let title = fixture.root.appending(path: "First take #1.srt")
        try Data([1, 2, 3]).write(to: movie)
        try Data([4, 5, 6]).write(to: title)
        await editor.rememberMovies([movie, title], for: first.project.id)
        let receipt = try #require(editor.latestReceipt)
        #expect(receipt.unchangedFiles() == [movie, title])
        editor.makeProject(ClipProject())
        #expect(editor.lastExport.isEmpty)
        await editor.rememberMovies([movie, title], for: first.project.id)
        #expect(editor.lastExport.isEmpty)
        editor.openProject(first.url)
        #expect(editor.lastExport == [movie, title])
        try Data([7, 8, 9]).write(to: movie, options: .atomic)
        #expect(receipt.unchangedFiles() == [title])
        let moved = fixture.root.appending(path: "moved.srt")
        try FileManager.default.moveItem(at: title, to: moved)
        try FileManager.default.createSymbolicLink(at: title, withDestinationURL: moved)
        #expect(receipt.unchangedFiles().isEmpty)
        #expect(try Data(contentsOf: movie) == Data([7, 8, 9]))
        #expect(try Data(contentsOf: moved) == Data([4, 5, 6]))
        #expect(!String(decoding: try Data(contentsOf: first.url), as: UTF8.self).contains("First take"))
        editor.setRememberMovieExports(false)
        #expect(editor.lastExport.isEmpty)
        let reopened = EditorStore(root: fixture.root, previewEnabled: false, exportDefaults: defaults)
        #expect(!reopened.rememberMovieExports)
        reopened.setRememberMovieExports(true)
        reopened.restoreExportShortcut()
        #expect(reopened.lastExport.isEmpty)
    }

    @Test func boundedHistoryNeverMixesLibrariesOrRevivesForgottenOutputs() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let suite = "BoundedHistory-" + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let history = ExportHistory(defaults: defaults)
        let movie = fixture.root.appending(path: "export.mov")
        try Data([1]).write(to: movie)
        let ids = (0..<21).map { _ in UUID() }
        for id in ids {
            let receipt = try #require(ExportReceipt(projectID: id, library: fixture.root, outputs: [movie]))
            history.remember(receipt)
            history.remember(receipt)
        }
        #expect(history.latest(for: ids[0], in: fixture.root) == nil)
        #expect(history.latest(for: ids[1], in: fixture.root)?.urls == [movie])
        #expect(history.latest(for: ids[20], in: fixture.root.appending(path: "other")) == nil)
        history.setEnabled(false)
        let last = try #require(ExportReceipt(projectID: ids[20], library: fixture.root, outputs: [movie]))
        history.remember(last)
        history.setEnabled(true)
        #expect(history.latest(for: ids[20], in: fixture.root) == nil)
    }
}
