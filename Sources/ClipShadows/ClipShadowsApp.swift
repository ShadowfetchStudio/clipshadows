import AppKit
import SwiftUI
import UniformTypeIdentifiers

@main
struct ClipShadowsApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var store = EditorStore()

    var body: some Scene {
        Window("ClipShadows", id: "editor") {
            ClipShadowsRootView()
                .environmentObject(store)
                .onAppear { delegate.store = store }
        }
        .windowToolbarStyle(.unified)
        .defaultSize(width: 1340, height: 840)
        .windowResizability(.contentMinSize)
        .commands { EditorCommands(store: store) }

        Settings {
            EditorSettings()
                .environmentObject(store)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    weak var store: EditorStore?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate()
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let store else { return .terminateNow }
        if !store.flush() {
            let alert = NSAlert()
            alert.messageText = "Changes couldn’t be saved"
            alert.informativeText = "Keep editing and use Save a Copy to preserve the changes, or quit without saving."
            alert.addButton(withTitle: "Keep Editing")
            alert.addButton(withTitle: "Quit Without Saving")
            if alert.runModal() == .alertFirstButtonReturn { return .terminateCancel }
        }
        if store.busy {
            let alert = NSAlert()
            alert.messageText = "Work is still in progress"
            alert.informativeText = "Quitting will interrupt the current task."
            alert.addButton(withTitle: "Keep Working")
            alert.addButton(withTitle: "Quit")
            if alert.runModal() == .alertFirstButtonReturn { return .terminateCancel }
            store.cancelExport()
            store.toolTask?.cancel()
        }
        return .terminateNow
    }
}

struct ClipShadowsRootView: View {
    @EnvironmentObject private var store: EditorStore
    @Environment(\.undoManager) private var undoManager
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("appendImports") private var appendImports = true
    @AppStorage("previewWidth") private var previewWidth = 1280
    @AppStorage("snapEdits") private var snapEdits = true
    @AppStorage("editorAppearance") private var appearance = EditorAppearance.system
    @State private var isDropTargeted = false
    @FocusState private var timelineFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private var panelBackground: AnyShapeStyle {
        reduceTransparency ? AnyShapeStyle(Color(nsColor: .windowBackgroundColor)) : AnyShapeStyle(.regularMaterial)
    }

    @SceneStorage("showLibrary") private var savedLibrary = true
    @SceneStorage("showInspector") private var savedInspector = true

    var body: some View {
        VSplitView {
            HSplitView {
                if store.showLibrary {
                    LibraryPane()
                        .frame(minWidth: 220, idealWidth: 258, maxWidth: 390, maxHeight: .infinity)
                        .background(panelBackground)
                        .accessibilityElement(children: .contain)
                        .accessibilityLabel("Library")
                }
                ViewerPane()
                    .frame(minWidth: 320, maxWidth: .infinity, maxHeight: .infinity)
                    .layoutPriority(1)
                if store.showInspector {
                    InspectorPane()
                        .frame(minWidth: 276, idealWidth: 300, maxWidth: 400, maxHeight: .infinity, alignment: .top)
                        .background(Color(nsColor: .windowBackgroundColor))
                        .accessibilityElement(children: .contain)
                        .accessibilityLabel("Inspector")
                }
            }
            .frame(minHeight: 292, idealHeight: 500, maxHeight: .infinity)
            .layoutPriority(1)
            if store.showTimeline && !store.hasTimeline {
                EmptyTimeline()
            } else if store.showTimeline {
                MultiTrackTimelineView()
                    .frame(minHeight: 264, idealHeight: 306, maxHeight: 520)
                    .focusable()
                    .focusEffectDisabled()
                    .focused($timelineFocused)
                    .overlay(alignment: .top) {
                        if timelineFocused {
                            Rectangle().fill(Color(nsColor: .keyboardFocusIndicatorColor))
                                .frame(height: 2).allowsHitTesting(false).accessibilityHidden(true)
                        }
                    }
                    .simultaneousGesture(TapGesture().onEnded { timelineFocused = true })
            } else {
                TimelineStatus().fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(minWidth: 1040, minHeight: 620)
        .preferredColorScheme(appearance.scheme)
        .defaultFocus($timelineFocused, true)
        .navigationTitle(store.project.name)
        .navigationSubtitle("\(store.project.canvas.title) · \(store.project.fps.label)")
        .toolbar { editorToolbar }
        .overlay(alignment: .top) { feedback }
        .animation(reduceMotion ? nil : .snappy, value: store.errorBanner)
        .onOpenURL { url in
            if url.isFileURL, url.pathExtension.lowercased() == ProjectPackage.fileExtension {
                store.openPackage(url)
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            let files = urls.filter(\.isFileURL)
            guard !files.isEmpty, !store.isImporting else { return false }
            if let package = files.first(where: { $0.pathExtension.lowercased() == ProjectPackage.fileExtension }) {
                guard files.count == 1 else {
                    store.errorBanner = "Drop a single project package to open a copy."
                    return false
                }
                store.openPackage(package)
                return true
            }
            let subs = files.filter { ["srt", "vtt"].contains($0.pathExtension.lowercased()) }
            if let sub = subs.first {
                guard files.count == 1 else {
                    store.errorBanner = "Drop one subtitle file at a time, separately from media."
                    return false
                }
                store.showPage(.captions)
                store.importSubtitles(sub)
            } else {
                Task { await store.importFiles(files, addToTimeline: appendImports) }
            }
            return true
        } isTargeted: { isDropTargeted = $0 }
        .overlay {
            if isDropTargeted {
                RoundedRectangle(cornerRadius: 12)
                    .fill(.tint.opacity(0.10))
                    .stroke(.tint, style: StrokeStyle(lineWidth: 3, dash: [8, 5]))
                    .padding(8)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .onAppear {
            store.attachUndoManager(undoManager)
            store.showLibrary = savedLibrary
            store.showInspector = savedInspector
        }
        .onChange(of: store.showLibrary) { _, value in savedLibrary = value }
        .onChange(of: store.showInspector) { _, value in savedInspector = value }
        .task {
            await Task.yield()
            timelineFocused = true
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { store.flush() }
        }
        .onDisappear { store.pause(); store.flush() }
        .onChange(of: appendImports, initial: true) { _, value in store.addOnImport = value }
        .onChange(of: snapEdits, initial: true) { _, value in store.snapping = value }
        .onChange(of: store.snapping) { _, value in snapEdits = value }
        .onChange(of: previewWidth, initial: true) { _, value in
            if store.previewWidth != value { store.previewWidth = value; store.schedulePreviewRebuild() }
        }
        .onChange(of: store.selectedClipId) { _, id in
            if id != nil { timelineFocused = true }
        }
        .onChange(of: store.project.id) { _, _ in
            store.showTimeline = true
            store.page = .edit
            store.showIndex = false
            timelineFocused = true
        }
        .sheet(item: $store.sheet) { choice in
            WorkspaceSheet(choice: choice).environmentObject(store)
        }
        .sheet(item: $store.silenceReview) { review in
            SilenceReviewSheet(review: review).environmentObject(store)
        }
    }

    @ToolbarContentBuilder
    private var editorToolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .navigation) {
            Button { store.showLibrary.toggle() } label: {
                Label(store.showLibrary ? "Hide Library" : "Show Library", systemImage: "sidebar.left")
            }
            .help("Show or hide the library (⌥⌘1)")
            Button { store.sheet = .projects } label: { Label("Projects", systemImage: "folder") }
                .disabled(store.busy).help("Open a project (⌘O)")
        }
        ToolbarItem(placement: .principal) {
            Picker("Workspace", selection: Binding(get: { store.page }, set: { store.showPage($0) })) {
                ForEach(StudioPage.allCases) { tab in
                    Text(tab.rawValue).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .help("Edit, Color or Captions (⌘1, ⌘2, ⌘3)")
        }
        ToolbarItemGroup(placement: .primaryAction) {
            Button { store.presentImportMediaPanel(addToTimeline: store.addOnImport) } label: {
                Label("Import", systemImage: "square.and.arrow.down")
            }
            .help("Import media (⌘I)")
            .disabled(store.isImporting)
            Button { store.showTimeline.toggle() } label: {
                Label(store.showTimeline ? "Hide Timeline" : "Show Timeline", systemImage: "rectangle.bottomthird.inset.filled")
            }
            .help("Show or hide the timeline (⌥⌘3)")
            Button { store.showInspector.toggle() } label: {
                Label(store.showInspector ? "Hide Inspector" : "Show Inspector", systemImage: "sidebar.right")
            }
            .help("Show or hide the inspector (⌥⌘2)")
        }
        ToolbarItem(placement: .primaryAction) {
            Button { store.sheet = .export } label: {
                Label("Export", systemImage: "square.and.arrow.up").labelStyle(.titleAndIcon)
            }
            .buttonStyle(.borderedProminent)
            .help(store.hasTimeline ? "Export movie (⌘E)" : "Add a clip or caption to export a movie")
            .disabled(!store.hasTimeline || store.isExporting)
        }
    }

    @ViewBuilder
    private var feedback: some View {
        if let message = store.errorBanner {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .symbolRenderingMode(.multicolor)
                    .accessibilityHidden(true)
                Text(message).textSelection(.enabled).lineLimit(5)
                    .fixedSize(horizontal: false, vertical: true)
                if let recovery = store.errorRecovery {
                    Button(recovery.title) { store.recover(recovery) }
                        .controlSize(.small)
                }
                Button { store.errorBanner = nil } label: {
                    Image(systemName: "xmark").imageScale(.small)
                }
                .buttonStyle(.borderless)
                .keyboardShortcut(.cancelAction)
                .accessibilityLabel("Dismiss")
                .help("Dismiss")
            }
            .padding(.horizontal, 16).padding(.vertical, 8)
            .frame(maxWidth: 520)
            .background(panelBackground, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.separator))
            .padding(.top, 8)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Problem")
            .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
        }
    }
}

enum EditorAppearance: String, CaseIterable, Identifiable {
    case system = "System"
    case light = "Light"
    case dark = "Dark"

    var id: String { rawValue }
    var scheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

struct EditorSettings: View {
    @AppStorage("editorAppearance") private var appearance = EditorAppearance.system
    @AppStorage("appendImports") private var append = true
    @AppStorage("snapEdits") private var snap = true
    @AppStorage("previewWidth") private var preview = 1280
    @EnvironmentObject private var store: EditorStore

    var body: some View {
        TabView {
            Tab("General", systemImage: "gearshape") {
                Form {
                    Section {
                        Picker("Appearance", selection: $appearance) {
                            ForEach(EditorAppearance.allCases) { theme in Text(theme.rawValue).tag(theme) }
                        }
                    } footer: {
                        Text("System follows the appearance chosen in System Settings.")
                    }
                    Section {
                        Picker("Preview quality", selection: $preview) {
                            Text("Performance (720p)").tag(1280)
                            Text("Detail (1080p)").tag(1920)
                        }
                    } footer: {
                        Text("Affects the viewer only. Exported movies always use the full export size.")
                    }
                }
                .formStyle(.grouped)
            }
            Tab("Editing", systemImage: "timeline.selection") {
                Form {
                    Section {
                        Toggle("Add imported media to the timeline", isOn: $append)
                        Toggle("Snap edits to clips, markers and the playhead", isOn: $snap)
                    } footer: {
                        Text("Press N in the timeline to turn snapping on or off while you work.")
                    }
                }
                .formStyle(.grouped)
            }
            Tab("Library", systemImage: "books.vertical") {
                LibrarySettings()
            }
        }
        .frame(width: 520, height: 330)
        .preferredColorScheme(appearance.scheme)
    }
}

struct LibrarySettings: View {
    @EnvironmentObject private var store: EditorStore

    var body: some View {
        Form {
            Section {
                LabeledContent("Location") {
                    Text(store.library?.directory.path(percentEncoded: false) ?? "Unavailable")
                        .textSelection(.enabled)
                        .truncationMode(.middle)
                        .lineLimit(2)
                }
                Button("Show Library in Finder") {
                    if let folder = store.library?.directory { NSWorkspace.shared.activateFileViewerSelecting([folder]) }
                }
                .disabled(store.library == nil)
            } footer: {
                Text("Back up this folder to keep your projects and imported media. ClipShadows clears unfinished work files at launch.")
            }
            Section {
                Toggle("Remember latest movie exports", isOn: Binding(
                    get: { store.rememberMovieExports },
                    set: { store.setRememberMovieExports($0) }))
            } footer: {
                Text("Keep output paths for up to 20 projects on this Mac. Turning this off clears the shortcuts and leaves your files in place.")
            }
        }
        .formStyle(.grouped)
    }
}
