import Foundation
import Testing
@testable import ClipShadows

@Suite(.serialized, .hangGuard)
@MainActor
struct AutosaveTests {
    /// Report the worst main actor scheduling gap without asserting a machine-specific time.
    @Test func largeTimelineResponsiveness() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let store = EditorStore(root: fixture.root, previewEnabled: false)
        let source = try fixture.tone("Source", duration: 1)
        var project = ClipProject()
        project.mediaPool = [source] + (0..<1000).map { index in
            var asset = source
            asset.id = UUID()
            asset.relativePath = "unused-\(index).wav"
            return asset
        }
        for _ in 0..<1000 { project.append(source, on: .audioMusic) }
        #expect(project.clips.count == 1000)
        store.makeProject(project)
        let library = try #require(store.library)
        let clock = ContinuousClock()
        for i in 1...3 {
            store.edit("Rename", preview: false) { $0.name = "Benchmark \(i)" }
            let start = clock.now
            var last = start
            var gap = Duration.zero
            while store.hasUnsavedChanges && start.duration(to: clock.now) < .seconds(10) {
                try await Task.sleep(for: .milliseconds(2))
                let now = clock.now
                gap = max(gap, last.duration(to: now))
                last = now
            }
            print("Autosave 1000 cuts + 1000 unused assets, run \(i): peak main actor gap \(gap), elapsed including debounce \(start.duration(to: last))")
            #expect(!store.hasUnsavedChanges)
            #expect(try library.current()?.project.name == store.project.name)
        }
    }

    @Test func flushDrainsInFlightCreationBeforeSwitching() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let editor = EditorStore(root: fixture.root, previewEnabled: false)
        let library = try #require(editor.library)
        editor.edit("First", preview: false) { $0.name = "First" }
        editor.autosave()
        #expect(editor.hasUnsavedChanges)
        editor.edit("Second", preview: false) { $0.name = "Second" }
        editor.newProject(named: "Other", canvas: .square1x1, fps: .fps24)
        await Task.yield()
        #expect(editor.project.name == "Other")
        #expect(try library.current()?.project.name == "Other")
        let previous = try #require(try library.list().first { $0.name == "Second" })
        #expect(try library.open(library.backupURL(previous.url)).project.name == "First")
        #expect(!editor.hasUnsavedChanges)
        #expect(!editor.saveFailed)
    }

    @Test func repeatedAutosavesCoalesceAndPreserveNewestEdit() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let editor = EditorStore(root: fixture.root, previewEnabled: false)
        let library = try #require(editor.library)
        for i in 1...10 {
            editor.edit("Rename", preview: false) { $0.name = "Change \(i)" }
            editor.autosave()
        }
        for _ in 0..<500 where editor.hasUnsavedChanges { try await Task.sleep(for: .milliseconds(10)) }
        #expect(!editor.hasUnsavedChanges)
        let saved = try #require(try library.current())
        #expect(saved.project.name == "Change 10")
        #expect(try library.backup(of: saved).name == "Change 1")
        #expect(!editor.saveFailed)
    }

    @Test func conflictSurvivesBannerDismissalUntilSaveACopy() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let editor = EditorStore(root: fixture.root, previewEnabled: false)
        editor.saveProject()
        let library = try #require(editor.library)
        let initial = try #require(editor.revision)
        var external = initial.project
        external.name = "Someone else"
        _ = try library.save(external, replacing: initial)
        editor.edit("Rename", preview: false) { $0.name = "Mine" }
        editor.autosave()
        for _ in 0..<500 where !editor.saveFailed { try await Task.sleep(for: .milliseconds(10)) }
        editor.errorBanner = nil
        #expect(editor.saveFailed)
        #expect(editor.hasUnsavedChanges)
        editor.newProject(named: "Blocked", canvas: .square1x1, fps: .fps24)
        #expect(editor.project.name == "Mine")
        editor.duplicateProject()
        #expect(!editor.saveFailed)
        #expect(!editor.hasUnsavedChanges)
        #expect(try library.open(initial.url).project.name == "Someone else")
        #expect(try library.current()?.project.name == "Mine Copy")
    }

    @Test func directProjectCreationDrainsPendingSave() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let editor = EditorStore(root: fixture.root, previewEnabled: false)
        let library = try #require(editor.library)
        editor.edit("Rename", preview: false) { $0.name = "Before" }
        editor.autosave()
        var sample = ClipProject()
        sample.name = "Sample"
        editor.makeProject(sample)
        try await Task.sleep(for: .milliseconds(80))
        #expect(editor.revision?.project.id == sample.id)
        #expect(try library.current()?.project.id == sample.id)
        #expect(try library.list().count == 2)
    }

    @Test func pointerFailureKeepsCreatedRevisionForRetry() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let editor = EditorStore(root: fixture.root, previewEnabled: false)
        let library = try #require(editor.library)
        let pointer = library.directory.appending(path: "current.txt")
        try FileManager.default.createDirectory(at: pointer, withIntermediateDirectories: false)
        editor.edit("Rename", preview: false) { $0.name = "New" }
        editor.autosave()
        #expect(!editor.flush())
        #expect(editor.saveFailed)
        #expect(editor.revision != nil)
        try FileManager.default.removeItem(at: pointer)
        #expect(editor.flush())
        #expect(!editor.saveFailed)
        #expect(editor.errorBanner == nil)
        #expect(try library.current()?.project.name == "New")
        #expect(try library.list().count == 1)
    }
}
