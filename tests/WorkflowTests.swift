import CoreImage
import Foundation
import Testing
@testable import ClipShadows

/// The five core jobs, driven through the store calls behind each menu command and sheet.
/// A step is one key press, click, typed entry or panel confirmation. The editor delivers a
/// ProRes master, so the export job needs that format.
@Suite(.serialized, .hangGuard)
struct WorkflowTests {
    struct Sample {
        let job: String
        let user: String
        let steps: Int
        let milliseconds: Double
    }

    /// The sheet's starting choices for this project.
    @MainActor private static func sheetChoices(_ project: ClipProject, _ defaults: UserDefaults) -> ExportChoices {
        ExportChoices.initial(for: project, defaults: defaults)
    }

    /// What pressing Export… in the sheet does with the choices.
    @MainActor private static func pressExport(_ choices: ExportChoices, _ project: ClipProject, _ defaults: UserDefaults) {
        choices.remember(for: project, in: defaults)
    }

    /// A pop-up menu takes two steps (open, choose). A toggle or segment takes one.
    static func steps(from start: ExportChoices, to goal: ExportChoices) -> Int {
        (start.codec == goal.codec ? 0 : 2) + (start.batch == goal.batch ? 0 : 1)
            + (start.burn == goal.burn ? 0 : 1) + (start.sidecar == goal.sidecar ? 0 : 1)
    }

    private static func elapsed(_ start: ContinuousClock.Instant) -> Double {
        let d = ContinuousClock.now - start
        return Double(d.components.seconds) * 1000 + Double(d.components.attoseconds) / 1e15
    }

    @Test func exportSheetStartsFromTheLastChoices() throws {
        let suite = "cs-choices-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var hd = ClipProject()
        hd.canvas = .hd1080p16x9
        var uhd = ClipProject()
        uhd.canvas = .uhd4K16x9
        #expect(ExportChoices.initial(for: hd, defaults: defaults) == ExportChoices(codec: .h264))
        #expect(ExportChoices.initial(for: uhd, defaults: defaults) == ExportChoices(codec: .hevc))
        let master = ExportChoices(codec: .proRes422HQ, batch: false, burn: false, sidecar: true)
        master.remember(for: hd, in: defaults)
        #expect(Self.steps(from: ExportChoices.initial(for: hd, defaults: defaults), to: master) == 0)
        #expect(ExportChoices.initial(for: uhd, defaults: defaults) == master)
        // A standard format follows the canvas of the next project.
        ExportChoices(codec: .hevc).remember(for: uhd, in: defaults)
        #expect(ExportChoices.initial(for: hd, defaults: defaults) == ExportChoices(codec: .h264))
        defaults.set("Retired format", forKey: "exportCodec")
        #expect(ExportChoices.initial(for: uhd, defaults: defaults).codec == .hevc)
    }

    /// Times and counts the five jobs for a first launch and a relaunch. Set CS_WORKFLOW_BENCH=1 to run.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["CS_WORKFLOW_BENCH"] == "1"))
    @MainActor func fiveCoreJobs() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let suite = "cs-workflow-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let home = fixture.root.appending(path: "Home", directoryHint: .isDirectory)
        let exports = fixture.root.appending(path: "Exports", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: exports, withIntermediateDirectories: true)
        let source = try await fixture.video("Interview", color: CIColor(red: 0.2, green: 0.4, blue: 0.6), frames: 300)
        let sourceURL = fixture.root.appending(path: source.relativePath)
        var samples: [Sample] = []

        for user in ["new", "returning"] {
            let marker = user == "new" ? 2.0 : 6.0
            let name = user == "new" ? "Reaction" : "Second take"
            let cut = user == "new" ? 4.0 : 7.0 // The relaunch cuts a part of the shot that is still whole.

            // Start an edit. A relaunch reopens the last project.
            var start = ContinuousClock.now
            let store = EditorStore(root: home, previewEnabled: false)
            var steps = 0
            if user == "new" {
                steps += 3 // ⌘I, choose the file, Import
                await store.importFiles([sourceURL], addToTimeline: true)
            }
            #expect(store.hasTimeline)
            samples.append(Sample(job: "Start an edit", user: user, steps: steps, milliseconds: Self.elapsed(start)))

            // Mark and name a frame: click the frame, ⇧M, type the name, Return.
            start = .now
            store.seek(to: marker)
            store.beginNamingMarker()
            guard case .nameMarker(let draft)? = store.sheet else {
                Issue.record("The marker sheet did not open")
                return
            }
            store.commitMarker(draft, name: name)
            store.sheet = nil
            #expect(store.project.markers.contains { $0.time == marker && $0.name == name })
            samples.append(Sample(job: "Mark and name a frame", user: user, steps: 4, milliseconds: Self.elapsed(start)))

            // Find that frame during review: ⇧⌘F, type, Return.
            store.seek(to: 0)
            start = .now
            store.sheet = .moments
            let index = try await MomentIndex.prepare(store.project)
            let hits = try await index.search(name.lowercased())
            let hit = try #require(hits.first)
            store.jump(to: hit)
            store.sheet = nil
            #expect(store.playhead == marker)
            samples.append(Sample(job: "Find that frame", user: user, steps: 3, milliseconds: Self.elapsed(start)))

            // Refine and undo a cut: click, ⌘B, click, ⌥], ⌘Z.
            start = .now
            let clips = store.project.clips.count
            store.seek(to: cut)
            store.splitSelectedOrPlayhead()
            #expect(store.project.clips.count == clips + 1, "split at \(cut) s from \(clips) clips")
            store.seek(to: cut + 1)
            let before = store.project.clips
            store.trimToPlayhead(.end)
            #expect(store.project.clips != before)
            store.undoManager.undo()
            #expect(store.project.clips == before)
            samples.append(Sample(job: "Refine and undo a cut", user: user, steps: 5, milliseconds: Self.elapsed(start)))

            // Export the chosen range: click, I, click, O, ⌘E, sheet choices, Export…, Save.
            start = .now
            store.seek(to: 1)
            store.markIn()
            store.seek(to: 3)
            store.markOut()
            store.sheet = .export
            let initial = Self.sheetChoices(store.project, defaults)
            var goal = initial
            goal.codec = .proRes422HQ
            Self.pressExport(goal, store.project, defaults)
            store.sheet = nil
            let range = try #require(store.exportRange)
            samples.append(Sample(job: "Export the chosen range", user: user, steps: 7 + Self.steps(from: initial, to: goal),
                                  milliseconds: Self.elapsed(start)))

            start = .now
            let output = exports.appending(path: "\(user).mov")
            try await HardwareExporter.export(project: store.project, resolveURL: store.resolver(for: store.project),
                                              codec: goal.codec, canvas: store.project.canvas, fps: store.project.fps,
                                              destinationURL: output, range: range, ledger: nil) { _, _ in }
            #expect(FileManager.default.fileExists(atPath: output.path))
            samples.append(Sample(job: "Render the range", user: user, steps: 0, milliseconds: Self.elapsed(start)))
            store.saveProject()
            #expect(!store.hasUnsavedChanges)
        }
        for sample in samples {
            print("WORKFLOW|\(sample.job)|\(sample.user)|\(sample.steps)|"
                  + String(format: "%.1f", sample.milliseconds))
        }
    }
}
