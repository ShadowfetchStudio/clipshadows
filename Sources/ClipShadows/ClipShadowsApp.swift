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

    var body: some View {
        VSplitView {
            HSplitView {
                if store.showLibrary {
                    LibraryPane()
                        .frame(minWidth: 208, idealWidth: 258, maxWidth: 410, maxHeight: .infinity)
                        .background(.regularMaterial)
                }
                ViewerPane()
                    .frame(minWidth: 320, maxWidth: .infinity, maxHeight: .infinity)
                    .layoutPriority(1)
                if store.showInspector {
                    InspectorPane()
                        .frame(minWidth: 266, idealWidth: 302, maxWidth: 420, maxHeight: .infinity)
                        .background(Color(nsColor: .windowBackgroundColor))
                }
            }
            .frame(minHeight: 310, idealHeight: 520, maxHeight: .infinity)
            .layoutPriority(1)

            MultiTrackTimelineView()
                .frame(minHeight: 274, idealHeight: 312, maxHeight: 520)
                .focusable()
                .focusEffectDisabled()
                .focused($timelineFocused)
                .simultaneousGesture(TapGesture().onEnded { timelineFocused = true })
        }
        .frame(minWidth: 920, minHeight: 600)
        .preferredColorScheme(appearance.scheme)
        .defaultFocus($timelineFocused, true)
        .navigationTitle(store.project.name)
        .navigationSubtitle("\(store.project.canvas.title) · \(store.project.fps.label)")
        .toolbar { editorToolbar }
        .overlay(alignment: .top) { feedback }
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
                RoundedRectangle(cornerRadius: 14)
                    .fill(.tint.opacity(0.10))
                    .stroke(.tint, style: StrokeStyle(lineWidth: 3, dash: [8, 5]))
                    .padding(10)
                    .allowsHitTesting(false)
            }
        }
        .onAppear { store.attachUndoManager(undoManager) }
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
            Button { store.showLibrary.toggle() } label: { Label("Library", systemImage: "sidebar.left") }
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
            .labelsHidden()
            .pickerStyle(.segmented)
            .frame(width: 282)
        }
        ToolbarItemGroup(placement: .primaryAction) {
            Button { store.presentImportMediaPanel(addToTimeline: store.addOnImport) } label: {
                Label("Import", systemImage: "square.and.arrow.down")
            }
            .help("Import media (⌘I)")
            .disabled(store.isImporting)
            Button { store.showInspector.toggle() } label: {
                Label("Inspector", systemImage: "sidebar.right")
            }
            .help("Show or hide the inspector (⌥⌘2)")
            Button { store.sheet = .export } label: {
                Label("Export", systemImage: "square.and.arrow.up").labelStyle(.titleAndIcon)
            }
            .help("Export movie (⌘E)")
            .disabled(!store.hasTimeline || store.isExporting)
        }
    }

    @ViewBuilder
    private var feedback: some View {
        if let message = store.errorBanner {
            HStack(spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                Text(message).textSelection(.enabled).lineLimit(5)
                IconButton("Dismiss", "xmark", size: 11) { store.errorBanner = nil }
            }
            .padding(.horizontal, 14).padding(.vertical, 8)
            .frame(maxWidth: 500)
            .background(.thickMaterial, in: RoundedRectangle(cornerRadius: 13))
            .shadow(color: .black.opacity(0.2), radius: 10, y: 4)
            .padding(.top, 12)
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
        Form {
            Section("Editing") {
                Picker("Appearance", selection: $appearance) {
                    ForEach(EditorAppearance.allCases) { theme in Text(theme.rawValue).tag(theme) }
                }.pickerStyle(.segmented)
                Toggle("Add imports to the timeline", isOn: $append)
                Toggle("Snap edits to clips, markers and the playhead", isOn: $snap)
                Picker("Preview quality", selection: $preview) {
                    Text("Performance · 720p").tag(1280)
                    Text("Detail · 1080p").tag(1920)
                }
            }
            Section("Library") {
                Text("Projects and imported media stay on this Mac. Preview quality has no effect on exported movies.")
                    .foregroundStyle(.secondary)
                Button("Show Library in Finder") {
                    if let folder = store.library?.directory { NSWorkspace.shared.open(folder) }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 460, height: 340)
        .preferredColorScheme(appearance.scheme)
    }
}
