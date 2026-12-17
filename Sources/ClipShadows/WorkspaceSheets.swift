import AppKit
import SwiftUI

struct WorkspaceSheet: View {
    let choice: EditorSheet
    @EnvironmentObject private var store: EditorStore
    var body: some View {
        switch choice {
        case .create, .details: ProjectForm(project: store.project, creating: choice == .create)
        case .projects: ProjectBrowser()
        case .export: ExportSheet(project: store.project)
        case .silence, .transcribe: AudioToolSheet(transcribe: choice == .transcribe)
        case .moments: MomentSearchSheet(project: store.project, query: store.momentQuery(for: store.project.id))
        case .nameMarker(let draft): MarkerNameSheet(draft: draft)
        case .shortcuts: ShortcutSheet()
        }
    }
}

struct SheetHeader: View {
    let symbol: String
    let title: String
    var detail: String?
    var body: some View {
        HStack(spacing: 13) {
            Image(systemName: symbol).font(.title.weight(.medium)).foregroundStyle(.tint).accessibilityHidden(true)
                .frame(width: 34)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.title2.weight(.semibold))
                if let detail { Text(detail).font(.callout).foregroundStyle(.secondary).lineLimit(2) }
            }
            Spacer(minLength: 0)
        }
    }
}

private struct ProjectForm: View {
    @EnvironmentObject private var store: EditorStore
    @Environment(\.dismiss) private var dismiss
    let creating: Bool
    @State private var name: String
    @State private var canvas: CanvasPreset
    @State private var fps: FrameRatePreset

    init(project: ClipProject, creating: Bool) {
        self.creating = creating
        _name = State(initialValue: creating ? "" : project.name)
        _canvas = State(initialValue: project.canvas)
        _fps = State(initialValue: project.fps)
    }

    var body: some View {
        VStack(spacing: 22) {
            SheetHeader(symbol: "film.stack", title: creating ? "New Project" : "Project Settings")
            Form {
                TextField("Name", text: $name, prompt: Text("Untitled Project"))
                Picker("Canvas", selection: $canvas) {
                    ForEach(CanvasPreset.allCases) { option in
                        Text("\(option.title) · \(option.dimensions)").tag(option)
                    }
                }
                Picker("Frame rate", selection: $fps) {
                    ForEach(FrameRatePreset.allCases) { fps in Text(fps.label).tag(fps) }
                }.pickerStyle(.segmented)
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(creating ? "Create" : "Done") {
                    let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
                    if creating {
                        store.newProject(named: title, canvas: canvas, fps: fps)
                    } else {
                        store.edit("Project Settings", preview: canvas != store.project.canvas || fps != store.project.fps) {
                            $0.name = title.isEmpty ? "Untitled Project" : title
                            $0.canvas = canvas
                            $0.fps = fps
                        }
                    }
                    dismiss()
                }.keyboardShortcut(.defaultAction)
            }
        }.padding(24).frame(width: 438)
    }
}

private struct ProjectBrowser: View {
    @EnvironmentObject private var store: EditorStore
    @Environment(\.dismiss) private var dismiss
    @State private var entries: [ProjectLibrary.Entry] = []
    @State private var selection: URL?
    @State private var search = ""

    private var filtered: [ProjectLibrary.Entry] {
        entries.filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) }
    }
    private var selected: ProjectLibrary.Entry? { filtered.first { $0.id == selection } }
    @State private var loading = true
    @State private var failure: String?
    @State private var retry = 0
    @State private var focusSearch = true

    private var searchFeedback: String? {
        guard !loading, failure == nil else { return nil }
        let rows = filtered
        guard let i = rows.firstIndex(where: { $0.id == selection }) else {
            return entries.isEmpty ? "No saved projects" : "No matches"
        }
        let entry = rows[i]
        let action = entry.needsRecovery ? "Recover Copy" : (entry.isReadable ? "Open" : "No readable save")
        return "\(i + 1) of \(rows.count), \(entry.name), \(action)"
    }

    var body: some View {
        VStack(spacing: 14) {
            SheetHeader(symbol: "folder", title: "Projects", detail: "Open an edit or recover its previous save as a copy.")
            FilterField(prompt: "Search projects", text: $search, request: $focusSearch, command: navigate, feedback: searchFeedback)
            ScrollViewReader { proxy in
                List(selection: $selection) {
                    ForEach(filtered) { entry in
                        HStack(spacing: 12) {
                            Image(systemName: entry.isReadable ? "film" : "exclamationmark.triangle")
                                .font(.title3)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(entry.name).font(.headline).lineLimit(1)
                                if entry.isReadable || entry.needsRecovery {
                                    HStack(spacing: 6) {
                                        if entry.needsRecovery {
                                            Text("Previous save").fontWeight(.medium).foregroundStyle(.primary)
                                        }
                                        Text(entry.date.formatted(date: .abbreviated, time: .shortened))
                                        Text("·").accessibilityHidden(true)
                                        Text(entry.duration.durationText).monospacedDigit()
                                    }.font(.callout).foregroundStyle(.secondary)
                                } else {
                                    Text("No readable save found").font(.callout).foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            if entry.url == store.revision?.url { Text("Current").font(.caption) }
                        }
                        .padding(.vertical, 5).contentShape(Rectangle()).tag(entry.url).id(entry.url)
                        .accessibilityElement(children: .combine)
                    }
                }
                .onSubmit { open(selected?.needsRecovery == true) }
                .onChange(of: selection) { _, url in
                    if let url { proxy.scrollTo(url) }
                }
            }
            .overlay {
                if loading {
                    ProgressView("Reading projects…").controlSize(.small)
                } else if let failure {
                    VStack(spacing: 10) {
                        Label("Couldn’t Read Projects", systemImage: "exclamationmark.triangle").font(.headline)
                        Text(failure).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        Button("Try Again") { retry += 1 }
                    }.padding()
                } else if !entries.isEmpty && filtered.isEmpty { NoMatches() }
                else if entries.isEmpty {
                    LibraryPlaceholder(symbol: "film.stack", title: "No saved projects", detail: "Create a project or import media to get started.")
                }
            }
            .frame(height: 235)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            HStack {
                Button("New Project…") { store.sheet = .create }
                if selected?.isReadable == true && selected?.canRecover == true {
                    Button("Recover Copy") { open(true) }.help("Open the previous save as a separate project")
                }
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(selected?.needsRecovery == true ? "Recover Copy" : "Open") {
                    open(selected?.needsRecovery == true)
                }
                .keyboardShortcut(.defaultAction)
                .disabled(selected?.isReadable != true && selected?.needsRecovery != true)
            }
        }
        .padding(22).frame(width: 540)
        .task(id: retry) {
            loading = true
            failure = nil
            guard store.flush(), let library = store.library else {
                loading = false
                failure = store.errorBanner ?? "Check access to the library and try again."
                return
            }
            let scan = Task.detached(priority: .userInitiated) { try library.list() }
            do {
                let files = try await withTaskCancellationHandler {
                    try await scan.value
                } onCancel: { scan.cancel() }
                try Task.checkCancellation()
                entries = files
                selection = store.revision?.url
                if selected == nil { selection = filtered.first?.url }
            } catch is CancellationError {
                return
            } catch {
                failure = error.localizedDescription
            }
            loading = false
        }
        .onChange(of: search) { _, _ in
            if selected == nil { selection = filtered.first?.url }
        }
    }

    private func navigate(_ action: Selector) -> Bool {
        switch action {
        case #selector(NSResponder.insertNewline(_:)):
            open(selected?.needsRecovery == true)
        case #selector(NSResponder.moveUp(_:)), #selector(NSResponder.moveDown(_:)):
            let rows = filtered
            guard !rows.isEmpty else { return true }
            let delta = action == #selector(NSResponder.moveUp(_:)) ? -1 : 1
            let current = rows.firstIndex { $0.url == selection } ?? 0
            selection = rows[min(rows.count - 1, max(0, current + delta))].url
        default: return false
        }
        return true
    }

    private func open(_ recover: Bool) {
        guard let selection = selected?.url, recover ? selected?.canRecover == true : selected?.isReadable == true else { return }
        store.openProject(selection, recovering: recover)
        dismiss()
    }
}

private struct ExportSheet: View {
    @EnvironmentObject private var store: EditorStore
    @Environment(\.dismiss) private var dismiss
    @State private var canvas: CanvasPreset
    @State private var fps: FrameRatePreset
    @State private var codec: ExportCodecPreset
    @State private var batch: Bool
    @State private var burn: Bool
    @State private var sidecar: Bool
    @State private var useRange = true

    private var range: Range<Double>? { useRange ? store.exportRange : nil }

    init(project: ClipProject) {
        let choices = ExportChoices.initial(for: project)
        _canvas = State(initialValue: project.canvas)
        _fps = State(initialValue: project.fps)
        _codec = State(initialValue: choices.codec)
        _batch = State(initialValue: choices.batch)
        _burn = State(initialValue: choices.burn)
        _sidecar = State(initialValue: choices.sidecar)
    }

    var body: some View {
        let delivery = ExportWindow(project: store.project, range: range, fps: fps)
        let bytes = delivery.estimatedBytes(codec: codec, canvas: canvas, batch: batch)
        let space = ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
        let frames = delivery.frameCount == 1 ? "1 frame" : "\(delivery.frameCount.formatted()) frames"
        return VStack(alignment: .leading, spacing: 16) {
            SheetHeader(symbol: "square.and.arrow.up", title: "Export Movie",
                        detail: store.project.name)
            Picker("Output", selection: $batch) {
                Text("Single Movie").tag(false)
                Text("Landscape + Vertical").tag(true)
            }.pickerStyle(.segmented).labelsHidden()
            Form {
                if let selection = store.exportRange {
                    let marks = ExportRange.snap(selection, fps: fps.rawValue, duration: store.project.totalDuration) ?? selection
                    Picker("Range", selection: $useRange) {
                        Text("Entire Project").tag(false)
                        Text("\(TimecodeFormatter.format(marks.lowerBound, fps: fps.rawValue)) – \(TimecodeFormatter.format(marks.upperBound, fps: fps.rawValue))").tag(true)
                    }
                }
                if batch {
                    LabeledContent("Landscape", value: "3840 × 2160 · HEVC")
                    LabeledContent("Vertical", value: "1080 × 1920 · H.264")
                } else {
                    Picker("Canvas", selection: $canvas) {
                        ForEach(CanvasPreset.allCases) { preset in
                            Text("\(preset.title) · \(preset.dimensions)").tag(preset)
                        }
                    }
                    Picker("Format", selection: $codec) {
                        ForEach(ExportCodecPreset.allCases) { codec in
                            Text("\(codec.title) · \(codec.fileExtension.uppercased())").tag(codec)
                        }
                    }
                }
                Picker("Frame rate", selection: $fps) {
                    ForEach(FrameRatePreset.allCases) { f in Text(f.label).tag(f) }
                }.pickerStyle(.segmented)
                if delivery.hasCaptions {
                    Toggle("Burn captions into the picture", isOn: $burn)
                    Toggle("Also save a separate SRT file", isOn: $sidecar)
                }
            }
            HStack {
                Text("\(delivery.duration.durationText) · \(frames)")
                Spacer()
                Text("Estimated space: \(space)")
                    .help("Planning estimate for the selected movie files. Actual sizes vary with content.")
            }
            .font(.callout.monospacedDigit())
            .accessibilityElement(children: .combine)
            if batch || canvas.aspectRatio != store.project.canvas.aspectRatio {
                Label("A different aspect ratio can change the crop. The project settings stay the same.",
                      systemImage: "crop").font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Text(delivery.hasAudio ? "Stereo mix · 48 kHz" : "Silent stereo track · 48 kHz").font(.callout).foregroundStyle(.secondary)
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(batch ? "Choose Folder…" : "Export…") {
                    let requestedRange = range
                    ExportChoices(codec: codec, batch: batch, burn: burn, sidecar: sidecar).remember(for: store.project)
                    dismiss()
                    Task { @MainActor in
                        await Task.yield()
                        if batch { store.batchExportYouTubeAndSocial(fps: fps, burnCaptions: burn, sidecar: sidecar, range: requestedRange) }
                        else { store.exportMovie(codec: codec, canvas: canvas, fps: fps, burnCaptions: burn, sidecar: sidecar, range: requestedRange) }
                    }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(store.isExporting || (!burn && store.project.clips.isEmpty))
            }
        }.padding(24).frame(width: 480)
    }
}

private struct AudioToolSheet: View {
    @EnvironmentObject private var store: EditorStore
    @Environment(\.dismiss) private var dismiss
    let transcribe: Bool
    @State private var threshold = -36.0
    @State private var duration = 0.55
    @AppStorage("speechLocale") private var locale = "en-US"
    @AppStorage("wordsPerCue") private var words = 4

    var body: some View {
        VStack(spacing: 18) {
            SheetHeader(symbol: transcribe ? "captions.bubble" : "waveform", title: transcribe ? "Transcribe Clip" : "Find Silence",
                        detail: (transcribe ? store.transcriptionClip : store.selectedClip)?.name)
            if transcribe {
                Form {
                    Picker("Language", selection: $locale) {
                        ForEach(["en-US", "en-GB", "es-ES", "es-MX", "fr-FR", "de-DE", "it-IT", "pt-BR", "ja-JP", "zh-CN", "ko-KR"], id: \.self) { id in
                            Text(Locale.current.localizedString(forIdentifier: id) ?? id).tag(id)
                        }
                    }
                    Stepper("Up to \(words) words per caption", value: $words, in: 1...12)
                }
                Text("Speech stays on this Mac. Requires offline recognition for the language you choose. Transcribing again replaces generated captions linked to this clip.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            } else {
                Adjustment("Threshold", value: $threshold, range: -60 ... -15, reset: -36, format: .number("%.0f dB"), step: 1)
                Adjustment("Min. pause", value: $duration, range: 0.25...3, reset: 0.55, format: .number("%.2f s"), step: 0.05)
                Text("Review the cuts before applying them. A short margin at each cut protects the edges of words.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(transcribe ? "Transcribe" : "Analyze") {
                    dismiss()
                    if transcribe {
                        store.generateAutoCaptions(wordsPerCue: words, locale: locale)
                        store.showPage(.captions)
                    } else {
                        store.removeDeadAirOnSelectedClip(thresholdDb: threshold, minSilence: duration)
                    }
                }.keyboardShortcut(.defaultAction)
                    .disabled(store.busy || (transcribe ? store.transcriptionClip == nil : !store.selectedHasAudio))
            }
        }.padding(22).frame(width: 432)
    }
}

struct SilenceReviewSheet: View {
    @EnvironmentObject private var store: EditorStore
    @Environment(\.dismiss) private var dismiss
    let review: SilenceReview

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            SheetHeader(symbol: "waveform", title: "Remove \(review.removed.durationText) of silence?", detail: review.clip.name)
            Canvas { context, size in
                let scale = size.width / review.clip.sourceDuration
                for span in review.ranges {
                    let rect = CGRect(x: (span.start - review.clip.sourceStart) * scale, y: 0,
                                      width: span.duration * scale, height: size.height)
                    context.fill(Path(roundedRect: rect, cornerRadius: 3), with: .color(.green))
                }
            }.frame(height: 24).background(.quaternary, in: RoundedRectangle(cornerRadius: 3))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Silence preview, \(review.ranges.count) \(review.ranges.count == 1 ? "section" : "sections") kept, \(review.removed.durationText) removed")
            Text("\(review.ranges.count == 1 ? "1 green section" : "The \(review.ranges.count) green sections") will stay. Later clips on \(review.clip.track.title) move earlier. Other tracks keep their positions.")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Remove Silence") { store.applySilenceReview(review) }.keyboardShortcut(.defaultAction)
            }
        }.padding(22).frame(width: 420)
    }
}

private struct ShortcutSheet: View {
    @Environment(\.dismiss) private var dismiss
    let rows = [
        ("Save or save a copy", "⌘S  ⇧⌘S"),
        ("Import media", "⌘I"), ("Play or pause", "Space"), ("Play backward, stop, forward", "J  K  L"),
        ("Step one frame", "←  →"), ("Go to start or end", "⌘←  ⌘→"),
        ("Split at playhead", "⌘B"), ("Trim start or end", "⌥[  ⌥]"), ("Duplicate clip", "⌘D"),
        ("Move clip earlier or later", "⌥⌘←  ⌥⌘→"),
        ("Mark in or out", "I  O"), ("Mark clip under playhead", "X"), ("Clear export range", "⌥X"),
        ("Delete selection", "Delete"), ("Delete and close the gap", "⌘Delete"),
        ("Add marker", "M"), ("Name marker at playhead", "⇧M"), ("Jump to marker", "⌥←  ⌥→"),
        ("Toggle snapping", "N"), ("Zoom in or out", "⌘=  ⌘−  or pinch"), ("Zoom to fit", "⇧Z"),
        ("Find in timeline", "⇧⌘F"), ("Find in the sidebar", "⌘F"), ("Add caption", "⌘T"),
        ("Edit, color or captions", "⌘1  ⌘2  ⌘3"), ("Library or inspector", "⌥⌘1  ⌥⌘2"),
        ("Show or hide timeline", "⌥⌘3"),
        ("Undo or redo", "⌘Z  ⇧⌘Z"), ("Export or cancel export", "⌘E  ⌘.")
    ]

    var body: some View {
        VStack(spacing: 16) {
            SheetHeader(symbol: "keyboard", title: "Keyboard Shortcuts")
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(rows, id: \.0) { item in
                        HStack(spacing: 16) {
                            Text(item.0)
                            Spacer()
                            Text(item.1).font(.body.weight(.medium))
                        }
                        .padding(.vertical, 6)
                        .accessibilityElement(children: .combine)
                        Divider()
                    }
                }.padding(.trailing, 12)
            }
            .frame(height: 380)
            HStack { Spacer(); Button("Done") { dismiss() }.keyboardShortcut(.defaultAction) }
        }.padding(22).frame(width: 424)
    }
}
