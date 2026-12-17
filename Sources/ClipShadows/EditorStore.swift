import AppKit
import AVFoundation
import Foundation

@MainActor
final class EditorStore: ObservableObject {
    @Published private(set) var project = ClipProject() {
        didSet {
            projectRevision &+= 1
            if project.mediaPool != oldValue.mediaPool { refreshMediaIndex() }
        }
    }
    private(set) var projectRevision = 0
    private var mediaIndex: [UUID: MediaAsset] = [:]
    @Published private(set) var revision: ProjectLibrary.Revision?
    @Published private(set) var hasUnsavedChanges = false
    @Published private(set) var saveFailed = false
    // Keep the clip for transcription and for returning to Edit. While a transcript
    // is open, only its visible caption selection can receive editing commands.
    @Published private var clipContextID: UUID?
    var selectedClipId: UUID? { page == .captions ? nil : clipContextID }
    @Published var selectedCaptionId: UUID?
    @Published var playhead = 0.0
    @Published var isPlaying = false
    /// Current J/K/L speed: negative plays backward, 0 is stopped.
    @Published var shuttleRate = 0.0
    var reverseTask: Task<Void, Never>?
    @Published var timelineZoom = 48.0
    @Published var snapping = true
    @Published var page = StudioPage.edit
    @Published var showLibrary = true
    @Published var showTimeline = true
    @Published var showInspector = true
    @Published var showIndex = false
    /// Consumed by the sidebar once Find (⌘F) has focused its search field.
    @Published var findRequest = false
    /// The last Find in Timeline query per project, kept for this session only. Not published,
    /// so typing does not redraw the editor.
    var momentQueries: [UUID: String] = [:]
    @Published var gradeMaster = false
    @Published var sheet: EditorSheet?
    @Published var addOnImport = true
    @Published var previewWidth = 1280
    @Published var fitZoom = 48.0
    @Published var isBuildingPreview = false
    @Published var isProcessingTool = false
    @Published var isImporting = false
    @Published var importStatus = ""
    @Published var silenceReview: SilenceReview?
    @Published var toolStatus = ""
    var toolTask: Task<Void, Never>?
    // A newer manual selection always wins over marks captured by Undo.
    private var markRevision = 0
    private var adjustingMarks = false
    @Published var exportRange: Range<Double>? {
        didSet { if !adjustingMarks { markRevision &+= 1 } }
    }

    func adjustMarks(_ marks: Range<Double>?) {
        adjustingMarks = true
        exportRange = marks
        adjustingMarks = false
    }
    @Published var isExporting = false
    @Published var lastExport: [URL] = []
    @Published var rememberMovieExports: Bool
    let exportHistory: ExportHistory
    var latestReceipt: ExportReceipt?
    var exportID: UUID?
    @Published var exportProgress = 0.0
    var exportStarted: Date?
    @Published var exportStatus = ""
    @Published var statusBanner: String?
    /// Setting a new message clears any recovery action. Set `errorRecovery` after the message.
    @Published var errorBanner: String? {
        didSet { if errorRecovery != nil { errorRecovery = nil } }
    }
    @Published var errorRecovery: ErrorRecovery?

    private(set) lazy var player = AVPlayer()
    let library: ProjectLibrary?
    let mediaDir: URL
    let previewEnabled: Bool
    var rebuildTask: Task<Void, Never>?
    var exportTask: Task<Void, Never>?
    var previewGeneration = 0
    var playerObservation: NSKeyValueObservation?
    var playbackObservers: PlaybackObservers?
    private var saveTask: Task<Void, Never>?
    private let saveQueue = DispatchQueue(label: "com.shadowfetch.clipshadows.save", qos: .userInitiated)
    private var saving: ProjectSave?
    private var editGeneration = 0
    private var lastSaveFailure: String?
    /// Removes staging left by a crash or force quit. Runs once per launch, off the main actor.
    private(set) var launchCleanup: Task<StagingLedger.Sweep, Never>?
    private(set) var undoManager = UndoManager()
    private var lastEdit: (key: String, date: Date)?

    init(root: URL = ProjectLocation.root(), previewEnabled: Bool = true, exportDefaults: UserDefaults = .standard) {
        let history = ExportHistory(defaults: exportDefaults)
        exportHistory = history
        rememberMovieExports = history.enabled
        self.previewEnabled = previewEnabled
        mediaDir = root.appending(path: "ClipData/media", directoryHint: .isDirectory)
        do {
            library = try ProjectLibrary(root: root)
        } catch {
            library = nil
            errorBanner = "Couldn’t open the library. \(error.localizedDescription)"
            return
        }
        if let library {
            let media = mediaDir
            launchCleanup = Task.detached(priority: .utility) {
                var sweep = library.staging.sweep(media: media)
                sweep.removed += library.removeInterruptedSaves()
                return sweep
            }
        }
        undoManager.groupsByEvent = false
        undoManager.levelsOfUndo = 100
        do {
            if let existing = try library?.current() {
                revision = existing
                project = existing.project
                restoreExportShortcut()
                clipContextID = project.clips.first?.id
            }
        } catch {
            errorBanner = "Couldn’t open the last project. Open Projects to check for a previous save."
            errorRecovery = .openProjects
        }
        refreshMediaIndex()
        if hasTimeline { schedulePreviewRebuild() }
    }

    func attachUndoManager(_ manager: UndoManager?) {
        guard let manager, manager !== undoManager else { return }
        undoManager = manager
        undoManager.levelsOfUndo = 100
    }

    private func refreshMediaIndex() {
        mediaIndex = Dictionary(project.mediaPool.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    func media(for id: UUID) -> MediaAsset? { mediaIndex[id] }

    func resolveMediaURL(for id: UUID) -> URL? {
        guard let asset = media(for: id) else { return nil }
        return ProjectLocation.mediaURL(asset.relativePath, in: mediaDir)
    }

    func resolver(for project: ClipProject) -> @Sendable (UUID) -> URL? {
        // Snapshot names only. The composition task checks the filesystem off the UI
        // thread and resolves each participating source once per build.
        let directory = mediaDir
        let used = Set(project.clips.lazy.map(\.mediaId))
        let paths = Dictionary(uniqueKeysWithValues: project.mediaPool.lazy
            .filter { used.contains($0.id) }.map { ($0.id, $0.relativePath) })
        return { id in
            paths[id].flatMap { ProjectLocation.mediaURL($0, in: directory) }
        }
    }

    // MARK: Project lifecycle

    private func snapshotForSave() -> ProjectSave {
        ProjectSave(project: project, base: revision, library: library, generation: editGeneration)
    }

    /// At most one write is active. An expired debounce while saving requests just the
    /// newest edit, after the current revision is available for conflict detection.
    func autosave() {
        saveTask?.cancel()
        saveTask = nil
        guard saving == nil, hasUnsavedChanges else { return }
        let attempt = snapshotForSave()
        saving = attempt
        saveQueue.async { [weak self] in
            let outcome = attempt.finish()
            DispatchQueue.main.async { [weak self] in
                guard let self, self.saving === attempt else { return }
                self.saving = nil
                self.applySave(outcome, generation: attempt.generation)
                if self.saveTask == nil && attempt.generation != self.editGeneration {
                    self.autosave()
                }
            }
        }
    }

    private func applySave(_ outcome: ProjectSave.Outcome, generation: Int) {
        if let written = outcome.revision { revision = written }
        if let failure = outcome.failure {
            lastSaveFailure = failure
            errorBanner = failure
            saveFailed = true
        } else {
            if let lastSaveFailure, errorBanner == lastSaveFailure { errorBanner = nil }
            lastSaveFailure = nil
            if saveFailed { saveFailed = false }
            if generation == editGeneration { hasUnsavedChanges = false }
        }
    }

    @discardableResult
    func flush() -> Bool {
        saveTask?.cancel()
        saveTask = nil
        if let pending = saving {
            saving = nil
            applySave(pending.finish(), generation: pending.generation)
            if pending.generation == editGeneration { return !hasUnsavedChanges }
        }
        guard hasUnsavedChanges else { return true }
        applySave(snapshotForSave().finish(), generation: editGeneration)
        return !hasUnsavedChanges
    }

    func saveProject() {
        if revision == nil { hasUnsavedChanges = true }
        if flush() { statusBanner = "Changes saved" }
    }

    func newProject(named name: String, canvas: CanvasPreset, fps: FrameRatePreset) {
        var fresh = ClipProject()
        fresh.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if fresh.name.isEmpty { fresh.name = "Untitled Project" }
        fresh.canvas = canvas
        fresh.fps = fps
        makeProject(fresh)
    }

    func duplicateProject() {
        // A copy must still be possible when the original changed on disk.
        let originalSaved = flush()
        var copy = project
        copy.id = UUID()
        copy.name += " Copy"
        copy.updatedAt = .now
        createAndActivate(copy)
        if self.project.id == copy.id && !originalSaved {
            statusBanner = "Saved a separate copy. The original file was left unchanged."
        }
    }

    func makeProject(_ project: ClipProject) {
        guard flush() else { return }
        createAndActivate(project)
    }

    private func createAndActivate(_ project: ClipProject) {
        guard let library else {
            errorBanner = "The library is unavailable. The project could not be created."
            return
        }
        do {
            try activate(library.create(project))
        } catch {
            errorBanner = "Couldn’t create the project. \(error.localizedDescription)"
        }
    }

    func openProject(_ url: URL, recovering: Bool = false) {
        guard let library, flush() else { return }
        do {
            if recovering {
                var copy = try library.recoveryProject(for: url)
                copy.id = UUID()
                copy.name += " Recovered"
                copy.updatedAt = .now
                makeProject(copy)
            } else {
                try activate(library.open(url))
            }
        } catch {
            errorBanner = "Couldn’t open the project. \(error.localizedDescription)"
        }
    }

    private func activate(_ saved: ProjectLibrary.Revision) throws {
        try library?.activate(saved)
        saveTask?.cancel()
        pause()
        playbackObservers?.player.replaceCurrentItem(with: nil)
        undoManager.removeAllActions(withTarget: self)
        lastEdit = nil
        revision = saved
        project = saved.project
        timelineZoom = fitZoom
        page = .edit
        clipContextID = project.clips.first?.id
        selectedCaptionId = nil
        restoreExportShortcut()
        exportRange = nil
        playhead = 0
        hasUnsavedChanges = false
        saveFailed = false
        lastSaveFailure = nil
        errorBanner = nil
        statusBanner = nil
        schedulePreviewRebuild()
    }

    // MARK: One reversible operation per edit

    private struct Snapshot {
        let project: ClipProject
        let clip: UUID?
        let cue: UUID?
        let inTranscript: Bool
        let playhead: Double
        let marks: Range<Double>?
        let markRevision: Int
    }

    private var snapshot: Snapshot {
        Snapshot(project: project, clip: clipContextID, cue: selectedCaptionId,
                 inTranscript: page == .captions, playhead: playhead, marks: exportRange, markRevision: markRevision)
    }

    private func record(_ state: Snapshot, name: String) {
        let group = !undoManager.groupsByEvent && !undoManager.isUndoing && !undoManager.isRedoing
        if group { undoManager.beginUndoGrouping() }
        undoManager.registerUndo(withTarget: self) { store in
            MainActor.assumeIsolated {
                store.record(store.snapshot, name: name)
                store.lastEdit = nil
                store.project = state.project
                store.clipContextID = state.clip
                store.selectedCaptionId = state.cue
                if state.inTranscript {
                    store.page = .captions
                    store.showInspector = true
                    store.showLibrary = true
                } else if store.page == .captions {
                    store.page = .edit
                }
                store.playhead = state.playhead
                if state.markRevision == store.markRevision, state.marks != store.exportRange {
                    store.adjustMarks(state.marks)
                }
                store.changed(preview: true)
            }
        }
        undoManager.setActionName(name)
        if group { undoManager.endUndoGrouping() }
    }

    func edit(_ name: String, merge: String? = nil, preview: Bool = true, _ change: (inout ClipProject) -> Void) {
        let before = snapshot
        let previousPage = page
        var edited = project
        change(&edited)
        guard edited != before.project else { return }
        guard edited.totalDuration <= ClipProject.maximumDuration else {
            // Some edit closures select a newly appended clip before committing the draft.
            clipContextID = before.clip
            selectedCaptionId = before.cue
            page = previousPage
            playhead = before.playhead
            errorBanner = "This edit would exceed the 31-day project limit."
            return
        }
        if let merge, let lastEdit, lastEdit.key == merge, Date.now.timeIntervalSince(lastEdit.date) < 0.6 {
            // Preserve the first value across typing or dragging a slider.
        } else {
            record(before, name: name)
        }
        lastEdit = merge.map { ($0, Date.now) }
        project = edited
        changed(preview: preview)
    }

    private func changed(preview: Bool) {
        project.updatedAt = .now
        editGeneration += 1
        hasUnsavedChanges = true
        playhead = min(playhead, project.totalDuration)
        boundSelection()
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(350)) } catch { return }
            guard !Task.isCancelled else { return }
            self?.autosave()
        }
        if preview { schedulePreviewRebuild() }
    }

    var transcriptionClip: TimelineClip? {
        guard let id = selectedCaption?.linkedClipID ?? clipContextID,
              let clip = project.clips.first(where: { $0.id == id }),
              media(for: clip.mediaId)?.hasAudio == true else { return nil }
        return clip
    }

    var selectedClip: TimelineClip? {
        get {
            guard let selectedClipId else { return nil }
            return project.clips.first { $0.id == selectedClipId }
        }
        set {
            guard let clip = newValue, let old = selectedClip, clip.id == old.id else { return }
            edit("Adjust Clip", merge: clip.mergeKey(from: old)) { $0.updateClip(clip) }
            if clip.speed != old.speed, selectedClip?.speed == old.speed {
                errorBanner = "That speed would extend the timeline beyond 31 days."
            }
        }
    }

    var selectedCaption: CaptionCue? {
        get {
            guard let selectedCaptionId else { return nil }
            return project.captions.first { $0.id == selectedCaptionId }
        }
        set {
            guard var cue = newValue, cue.id == selectedCaptionId,
                  let index = project.captions.firstIndex(where: { $0.id == cue.id }) else { return }
            guard cue.startTime.isFinite, cue.endTime.isFinite else { return }
            let limit = ClipProject.maximumDuration
            let old = project.captions[index]
            if cue.startTime != old.startTime && cue.endTime != old.endTime {
                // A drag changes both edges together. Preserve its span at the boundary.
                let duration = min(limit, max(project.frameDuration, cue.duration))
                cue.startTime = min(limit - duration, max(0, cue.startTime))
                cue.endTime = min(limit, cue.startTime + duration)
            } else if cue.startTime != old.startTime || cue.endTime != old.endTime {
                cue.startTime = min(limit - project.frameDuration, max(0, cue.startTime))
                cue.endTime = min(limit, max(cue.startTime + project.frameDuration, cue.endTime))
            }
            edit("Edit Caption", merge: cue.mergeKey(from: project.captions[index])) {
                $0.captions[index] = cue
                $0.captions.sort { $0.startTime < $1.startTime }
            }
        }
    }

    func selectClip(_ id: UUID?) {
        clipContextID = id
        selectedCaptionId = nil
        if id != nil && page == .captions { page = .edit }
    }

    func selectCaption(_ id: UUID?) {
        selectedCaptionId = id
        if id != nil { page = .captions }
    }

    // MARK: Timeline commands

    func appendToTimeline(media: MediaAsset, trackOverride: TrackKind? = nil) {
        edit("Add Clip") { project in
            let clip = project.append(media, on: trackOverride, near: playhead)
            selectClip(clip.id)
        }
    }

    func splitSelectedOrPlayhead() {
        guard let target = splitTarget else {
            statusBanner = "Move the playhead inside a clip to split it."
            return
        }
        edit("Split Clip") { selectClip($0.split(target.id, at: playhead)) }
    }

    func trimToPlayhead(_ edge: TrimEdge) {
        guard let clip = splitTarget else { return }
        edit("Trim Clip") {
            $0.trim(clip.id, edge: edge, to: playhead)
            selectClip(clip.id)
        }
    }

    func deleteSelectedClip(ripple: Bool = true) {
        if let selectedCaption { deleteCaption(selectedCaption); return }
        guard let clip = selectedClip else { return }
        edit(ripple ? "Ripple Delete" : "Delete Clip") {
            $0.removeClip(clip.id, ripple: ripple)
            selectClip(nil)
        }
    }

    func duplicateSelectedClip() {
        guard let original = selectedClip else { return }
        var copy = original
        copy.timelineStart = project.clips.filter { $0.track == copy.track }.map(\.timelineEnd).max() ?? 0
        copy.id = UUID()
        edit("Duplicate Clip") { draft in
            draft.clips.append(copy)
            let delta = copy.timelineStart - original.timelineStart
            for var cue in draft.captions where cue.linkedClipID == original.id {
                cue.id = UUID()
                cue.linkedClipID = copy.id
                cue.startTime += delta
                cue.endTime += delta
                draft.captions.append(cue)
            }
            draft.captions.sort { $0.startTime < $1.startTime }
            selectClip(copy.id)
        }
    }

    func addManualCaption(text: String = "New caption", style: CaptionStyle = .cleanBox) {
        let start = min(project.frame(playhead), ClipProject.maximumDuration - project.frameDuration)
        let end = min(start + 3, ClipProject.maximumDuration)
        let cue = CaptionCue(id: UUID(), text: text, startTime: start,
                             endTime: project.totalDuration > start ? min(end, project.totalDuration) : end, style: style)
        edit("Add Caption") {
            $0.captions.append(cue)
            $0.captions.sort { $0.startTime < $1.startTime }
            selectCaption(cue.id)
        }
    }

    func applyStyleToAllCaptions(_ style: CaptionStyle) {
        edit("Style All Captions") { project in
            for i in project.captions.indices { project.captions[i].style = style }
        }
    }

    func deleteCaption(_ cue: CaptionCue) {
        edit("Delete Caption") {
            $0.captions.removeAll { $0.id == cue.id }
            if selectedCaptionId == cue.id { selectedCaptionId = nil }
        }
    }

    func addMarker() {
        edit("Add Marker", preview: false) { $0.addMarker(at: playhead) }
    }
}

extension ClipProject {
    @discardableResult
    mutating func append(_ asset: MediaAsset, on lane: TrackKind? = nil, near time: Double = 0) -> TimelineClip {
        let track = lane ?? (asset.kind == .audio ? .audioVoice : .videoMain)
        let end = clips.filter { $0.track == track }.map(\.timelineEnd).max() ?? 0
        var clip = TimelineClip(id: UUID(), mediaId: asset.id, name: asset.name, track: track,
                                timelineStart: end, sourceStart: 0, sourceEnd: asset.duration)
        if track == .videoOverlay {
            clip.timelineStart = freeStart(for: clip, near: frame(time))
            clip.transform = ClipTransform(scale: 0.33, panX: 0.60, panY: 0.60, fillMode: .aspectFit)
            clip.muted = true
        }
        clips.append(clip)
        return clip
    }
}

/// The next step offered beside a problem.
enum ErrorRecovery: Equatable, Sendable {
    case exportAgain
    case openProjects
    case openSpeechSettings

    var title: String {
        switch self {
        case .exportAgain: "Export Again…"
        case .openProjects: "Open Projects…"
        case .openSpeechSettings: "Open Privacy Settings"
        }
    }
}

extension EditorStore {
    func recover(_ recovery: ErrorRecovery) {
        errorBanner = nil
        switch recovery {
        case .exportAgain: if hasTimeline { sheet = .export }
        case .openProjects: sheet = .projects
        case .openSpeechSettings:
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_SpeechRecognition") {
                NSWorkspace.shared.open(url)
            }
        }
    }
}
