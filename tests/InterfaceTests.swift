import AppKit
import AVKit
import SwiftUI
import Testing
@testable import ClipShadows

/// Editing controls, feedback and accessibility of the main window.
@Suite(.serialized, .hangGuard)
struct InterfaceTests {
    @Test func shuttleSpeedsDoubleAndReverse() {
        var rate = 0.0
        var forward: [Double] = []
        for _ in 0..<5 { rate = EditorStore.shuttle(from: rate, forward: true); forward.append(rate) }
        #expect(forward == [1, 2, 4, 8, 8])
        #expect(EditorStore.shuttle(from: 4, forward: false) == -1)
        #expect(EditorStore.shuttle(from: -1, forward: false) == -2)
        #expect(EditorStore.shuttle(from: -8, forward: false) == -8)
        #expect(EditorStore.shuttle(from: -2, forward: true) == 1)
    }

    @Test @MainActor func jklDriveTheStoreAndKStops() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let editor = EditorStore(root: fixture.root, previewEnabled: false)
        editor.edit("Setup") { $0 = Fixture.project() }
        editor.seek(to: 0)
        editor.shuttle(forward: false)
        #expect(!editor.isPlaying && editor.shuttleRate == 0, "nothing plays backward from the start")
        editor.seek(to: 4)
        editor.shuttle(forward: true)
        editor.shuttle(forward: true)
        #expect(editor.isPlaying && editor.shuttleRate == 2)
        editor.shuttle(forward: false)
        #expect(editor.shuttleRate == -1)
        editor.pause()
        #expect(!editor.isPlaying && editor.shuttleRate == 0)
        editor.togglePlay()
        #expect(editor.isPlaying && editor.shuttleRate == 1)
        editor.stepFrame(delta: 1)
        #expect(!editor.isPlaying && abs(editor.playhead - (4 + 1.0 / 30)) < 1e-9)
    }

    @Test func exportTimeRemainingIsPlain() {
        #expect(EditorStore.remainingText(progress: 0.02, elapsed: 10) == nil)
        #expect(EditorStore.remainingText(progress: 0.5, elapsed: 0.5) == nil)
        #expect(EditorStore.remainingText(progress: 0.9, elapsed: 9) == "Almost done")
        let seconds = EditorStore.remainingText(progress: 0.5, elapsed: 21)
        #expect(seconds?.hasPrefix("About 20 sec") == true, "\(seconds ?? "nil")")
        let minutes = EditorStore.remainingText(progress: 0.25, elapsed: 100)
        #expect(minutes?.hasPrefix("About 5 min") == true, "\(minutes ?? "nil")")
    }

    @Test @MainActor func problemsOfferTheNextStepOnlyWhileTheyApply() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let editor = EditorStore(root: fixture.root, previewEnabled: false)
        editor.edit("Setup") { $0 = Fixture.project() }
        editor.errorBanner = "Export failed."
        editor.errorRecovery = .exportAgain
        editor.errorBanner = "Another problem."
        #expect(editor.errorRecovery == nil)
        editor.errorBanner = "Export failed."
        editor.errorRecovery = .exportAgain
        editor.recover(.exportAgain)
        #expect(editor.errorBanner == nil && editor.sheet == .export)
    }

    @Test @MainActor func deniedPermissionOffersTheSettingsPane() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let editor = EditorStore(root: fixture.root, previewEnabled: false)
        editor.beginTool("Transcribing…") {
            throw EditorError("ClipShadows needs permission to recognize speech.", recovery: .openSpeechSettings)
        }
        await editor.toolTask?.value
        #expect(editor.errorBanner == "ClipShadows needs permission to recognize speech.")
        #expect(editor.errorRecovery == .openSpeechSettings)
        #expect(ErrorRecovery.openSpeechSettings.title == "Open Privacy Settings")
    }

    // MARK: Accessibility and rendering

    @MainActor private func host<V: View>(_ view: V, size: CGSize, dark: Bool = false) -> (NSWindow, NSView) {
        let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: 40, y: 40), size: size),
                              styleMask: [.titled, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        window.isReleasedWhenClosed = false
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        let hosting = NSHostingView(rootView: view)
        window.contentView = hosting
        window.orderFrontRegardless()
        hosting.layoutSubtreeIfNeeded()
        return (window, hosting)
    }

    /// Spin the main run loop so SwiftUI and AppKit finish layout, as the app's event loop would.
    @MainActor private func spin(_ seconds: Double) {
        RunLoop.main.run(until: .now.addingTimeInterval(seconds))
    }

    @MainActor private func settle(_ seconds: Double = 0.4) async {
        let end = Date.now.addingTimeInterval(seconds)
        while Date.now < end {
            spin(0.02)
            await Task.yield()
        }
    }

    /// Icon-only buttons must carry a spoken name. IconButton always sets one from its title,
    /// so check every other button whose label is just a symbol, and every IconButton title.
    @Test func iconOnlyControlsHaveAccessibleNames() throws {
        let sources = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Sources/ClipShadows")
        let files = try FileManager.default.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" }
        #expect(files.count > 20)
        let iconOnly = try Regex(#"label:\s*\{\s*Image\(systemName:[^}]*\}"#)
        let iconButton = try Regex(#"IconButton\(\s*("[^"]*"|[^,]+),"#)
        var checked = 0
        for file in files {
            let text = try String(contentsOf: file, encoding: .utf8)
            for match in text.matches(of: iconOnly) {
                let after = text[match.range.upperBound...].prefix(260)
                #expect(after.contains(".accessibilityLabel(") || after.contains(".help("),
                        "\(file.lastPathComponent): icon-only button without a name near \(text[match.range].prefix(60))")
                checked += 1
            }
            for match in text.matches(of: iconButton) {
                let title = String(text[match.range]).dropFirst("IconButton(".count).dropLast()
                #expect(title != "\"\"", "\(file.lastPathComponent): empty IconButton title")
                checked += 1
            }
        }
        #expect(checked >= 25, "checked \(checked)")
    }

    /// A misspelled or unavailable symbol renders as nothing, leaving an empty control.
    @Test func everySymbolNameExists() throws {
        let sources = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Sources/ClipShadows")
        let literal = try Regex(#"(?:systemImage|systemName): "([a-z0-9.]+)"|IconButton\([^,\n]+, "([a-z0-9.]+)""#)
        var names = Set<String>()
        for file in try FileManager.default.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
        where file.pathExtension == "swift" {
            let text = try String(contentsOf: file, encoding: .utf8)
            for match in text.matches(of: literal) {
                for index in 1..<match.output.count {
                    if let name = match.output[index].substring { names.insert(String(name)) }
                }
            }
        }
        #expect(names.count > 30)
        for name in names.sorted() {
            #expect(NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil, "missing symbol \(name)")
        }
    }

    @Test func clipsAnnounceStateThatColorShows() {
        var clip = Fixture.project(count: 1).clips[0]
        let clock = { (t: Double) in TimecodeFormatter.format(t, fps: 30) }
        #expect(clip.accessibilityDescription(clock: clock) == "Video, Sample, 00:00:00:00, 5.0 s")
        clip.speed = 2
        clip.muted = true
        clip.endTransform = ClipTransform(scale: 2)
        let spoken = clip.accessibilityDescription(clock: clock)
        #expect(spoken.hasSuffix("2.5 s, 2× speed, muted, animated"), "\(spoken)")
    }

    @Test @MainActor func momentSearchKeyboardCommit() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let editor = EditorStore(root: fixture.root, previewEnabled: false)
        editor.makeProject(Fixture.project())
        let (window, view) = host(WorkspaceSheet(choice: .moments).environmentObject(editor),
                                  size: CGSize(width: 600, height: 454))
        defer { window.close() }
        func field(_ view: NSView) -> NSSearchField? {
            if let search = view as? NSSearchField { return search }
            for child in view.subviews {
                if let found = field(child) { return found }
            }
            return nil
        }
        await settle()
        let search = try #require(field(view))
        let input = try #require(search.currentEditor() as? NSTextView)
        search.stringValue = "sample"
        NotificationCenter.default.post(name: NSControl.textDidChangeNotification, object: search)
        await settle(0.15)
        input.doCommand(by: #selector(NSResponder.moveDown(_:)))
        await settle(0.1)
        #expect(editor.playhead == 0)
        #expect(search.accessibilityHelp()?.contains("2 of 2") == true)
        #expect(search.accessibilityHelp()?.contains("00:00:05:00") == true)
        input.doCommand(by: #selector(NSResponder.insertNewline(_:)))
        await settle(0.1)
        #expect(editor.playhead == 5)
    }

    /// Reopening Find in Timeline shows the last query for this project, selected so that typing
    /// replaces it. Another project starts empty.
    @Test @MainActor func momentSearchRemembersTheSelectedLastQuery() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let editor = EditorStore(root: fixture.root, previewEnabled: false)
        editor.makeProject(Fixture.project())
        let first = editor.project.id
        func field(_ view: NSView) -> NSSearchField? {
            if let search = view as? NSSearchField { return search }
            for child in view.subviews {
                if let found = field(child) { return found }
            }
            return nil
        }
        func open() async throws -> (NSWindow, NSSearchField, NSTextView) {
            let (window, view) = host(WorkspaceSheet(choice: .moments).environmentObject(editor),
                                      size: CGSize(width: 600, height: 454))
            await settle()
            let search = try #require(field(view))
            let input = try #require(search.currentEditor() as? NSTextView)
            return (window, search, input)
        }
        var (window, search, input) = try await open()
        #expect(search.stringValue.isEmpty)
        input.insertText("sample take", replacementRange: input.selectedRange())
        await settle(0.15)
        #expect(editor.momentQuery(for: first) == "sample take")
        window.close()

        (window, search, input) = try await open()
        #expect(search.stringValue == "sample take")
        #expect(input.selectedRange() == NSRange(location: 0, length: 11), "the whole query is selected")
        input.insertText("s", replacementRange: input.selectedRange())
        await settle(0.15)
        #expect(search.stringValue == "s", "typing replaces the remembered query")
        #expect(editor.momentQuery(for: first) == "s")
        window.close()

        editor.makeProject(Fixture.project())
        (window, search, _) = try await open()
        #expect(search.stringValue.isEmpty, "each project keeps its own query")
        window.close()
        #expect(editor.momentQuery(for: first) == "s")
    }

    @Test @MainActor func recoverUsingProjectSearchAndReturn() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let editor = EditorStore(root: fixture.root, previewEnabled: false)
        editor.makeProject(Fixture.project())
        let library = try #require(editor.library)
        var previous = Fixture.project()
        previous.name = "High tide"
        let saved = try library.create(previous)
        previous.name = "New tide"
        _ = try library.save(previous, replacing: saved)
        try FileManager.default.removeItem(at: saved.url)
        let (window, view) = host(WorkspaceSheet(choice: .projects).environmentObject(editor),
                                  size: CGSize(width: 540, height: 440))
        defer { window.close() }
        await settle()
        func find(_ view: NSView) -> NSSearchField? {
            if let field = view as? NSSearchField { return field }
            return view.subviews.lazy.compactMap { find($0) }.first
        }
        let field = try #require(find(view))
        let input = try #require(field.currentEditor() as? NSTextView)
        field.stringValue = "high tide"
        NotificationCenter.default.post(name: NSControl.textDidChangeNotification, object: field)
        await settle(0.2)
        #expect(field.accessibilityHelp()?.contains("Recover Copy") == true)
        input.doCommand(by: #selector(NSResponder.insertNewline(_:)))
        await settle(0.15)
        #expect(editor.project.name == "High tide Recovered")
        #expect(editor.project.id != previous.id)
    }

    @Test @MainActor func findSurvivesAHiddenSidebarAndNoMatches() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let editor = EditorStore(root: fixture.root, previewEnabled: false)
        editor.edit("Setup") { $0 = Fixture.project() }
        let (window, view) = host(ClipShadowsRootView().environmentObject(editor),
                                  size: CGSize(width: 1040, height: 620))
        defer { window.close() }
        func descendant<T: NSView>(_ type: T.Type, in root: NSView) -> T? {
            if let found = root as? T { return found }
            for child in root.subviews {
                if let found = descendant(type, in: child) { return found }
            }
            return nil
        }
        await settle()
        editor.showLibrary = false
        await settle(0.15)
        editor.showLibrary = true
        editor.findRequest = true
        await settle()
        let search = try #require(descendant(NSSearchField.self, in: view))
        #expect(search.currentEditor() != nil)
        #expect(descendant(NSTableView.self, in: view) != nil)
        search.stringValue = "unknown-cut"
        NotificationCenter.default.post(name: NSControl.textDidChangeNotification, object: search)
        await settle(0.2)
        #expect(descendant(NSSearchField.self, in: view) === search)
        #expect(search.stringValue == "unknown-cut")
        #expect(descendant(NSTableView.self, in: view) == nil)
        search.stringValue = ""
        NotificationCenter.default.post(name: NSControl.textDidChangeNotification, object: search)
        await settle(0.2)
        #expect(descendant(NSTableView.self, in: view) != nil)
        #expect(editor.fitZoom * max(1, editor.project.totalDuration) >= 850)
        let before = editor.project
        editor.seek(to: 4)
        editor.setZoom(180)
        editor.showTimeline = false
        await settle(0.2)
        editor.showTimeline = true
        await settle(0.2)
        #expect(editor.timelineZoom == 180)
        #expect(editor.project == before)
        #expect(editor.playhead == 4)
        editor.seek(to: 0)
        editor.showTimeline = false
        await settle(0.2)
        editor.showTimeline = true
        await settle(0.2)
        #expect(editor.timelineZoom == 180, "Panel visibility must preserve manual zoom at frame zero")
    }

    /// Renders the main window, settings and the export sheet in light and dark appearances.
    /// Set CLIPSHADOWS_SCREENSHOT_DIR to an unused folder to keep the PNG files.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["CLIPSHADOWS_SCREENSHOT_DIR"] != nil))
    @MainActor func renderReviewScreenshots() async throws {
        let output = URL(fileURLWithPath: try #require(ProcessInfo.processInfo.environment["CLIPSHADOWS_SCREENSHOT_DIR"]))
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let editor = EditorStore(root: fixture.root, previewEnabled: false)
        let empty = EditorStore(root: fixture.root.appending(path: "Empty"), previewEnabled: false)
        let sample = try await SampleProject.make(in: editor.mediaDir)
        editor.makeProject(sample)
        editor.selectClip(editor.project.clips.dropFirst().first?.id)
        editor.seek(to: 5)
        editor.exportRange = 4..<8
        // AppKit cacheDisplay omits AVPlayer's separate video surface. Supply the very
        // same frame from the composition, inside the test window only.
        let timeline = try await CompositionBuilder.build(project: sample, resolveURL: editor.resolver(for: sample))
        let generator = AVAssetImageGenerator(asset: timeline.composition)
        generator.videoComposition = timeline.videoComposition
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        let still = try await generator.image(at: CompositionBuilder.time(editor.playhead)).image
        func showFrame(in view: NSView) -> Bool {
            if let monitor = view as? AVPlayerView {
                let image = NSImageView(frame: monitor.bounds)
                image.image = NSImage(cgImage: still, size: .zero)
                image.imageScaling = .scaleProportionallyUpOrDown
                monitor.addSubview(image)
                return true
            }
            return view.subviews.contains { showFrame(in: $0) }
        }
        let library = try #require(editor.library)
        var previous = Fixture.project()
        previous.name = "Evening on the lake"
        let saved = try library.create(previous)
        previous.name = "Later edit"
        _ = try library.save(previous, replacing: saved)
        try FileManager.default.removeItem(at: saved.url)
        editor.lastExport = [fixture.root.appending(path: "Sample.mov")]
        let views: [(String, AnyView, CGSize)] = [
            ("projects", AnyView(WorkspaceSheet(choice: .projects).environmentObject(editor)), CGSize(width: 540, height: 440)),
            ("settings-export-privacy", AnyView(LibrarySettings().environmentObject(editor)), CGSize(width: 520, height: 330)),
            ("main-minimum", AnyView(ClipShadowsRootView().environmentObject(editor)), CGSize(width: 1040, height: 620)),
            ("contrast-editor", AnyView(ClipShadowsRootView().environmentObject(editor)), CGSize(width: 1040, height: 620)),
            ("contrast-search", AnyView(MomentSearchSheet(project: sample, query: "valley").environmentObject(editor)),
             CGSize(width: 600, height: 454)),
            ("main-standard", AnyView(ClipShadowsRootView().environmentObject(editor)), CGSize(width: 1340, height: 840)),
            ("main-empty", AnyView(ClipShadowsRootView().environmentObject(empty)), CGSize(width: 1100, height: 700)),
            ("settings", AnyView(EditorSettings().environmentObject(editor)), CGSize(width: 520, height: 330)),
            ("match", AnyView(MomentSearchSheet(project: sample, query: "valley").environmentObject(editor)), CGSize(width: 600, height: 454)),
            ("moments", AnyView(WorkspaceSheet(choice: .moments).environmentObject(editor)), CGSize(width: 600, height: 454)),
            ("export-sheet", AnyView(WorkspaceSheet(choice: .export).environmentObject(editor)), CGSize(width: 480, height: 470)),
            ("shortcuts", AnyView(WorkspaceSheet(choice: .shortcuts).environmentObject(editor)), CGSize(width: 450, height: 650))
        ]
        for (name, view, size) in views {
            for dark in [false, true] {
                let (window, hosting) = host(view, size: size, dark: dark)
                if name.hasPrefix("contrast-") {
                    window.appearance = NSAppearance(named: dark ? .accessibilityHighContrastDarkAqua : .accessibilityHighContrastAqua)
                }
                await settle(0.8)
                if name == "main-minimum" || name == "main-standard" || name == "contrast-editor" {
                    #expect(showFrame(in: hosting))
                }
                let frame = window.contentView?.superview ?? hosting
                // WindowServer draws the glass toolbar separately. Compare the content
                // area only, excluding the inactive title bar and its unrendered controls.
                let content = frame.convert(window.contentLayoutRect, from: nil).intersection(frame.bounds)
                let bitmap = try #require(frame.bitmapImageRepForCachingDisplay(in: content))
                frame.cacheDisplay(in: content, to: bitmap)
                let png = try #require(bitmap.representation(using: .png, properties: [:]))
                try png.write(to: output.appending(path: "\(name)-\(dark ? "dark" : "light").png"))
                window.close()
            }
        }
    }
}
