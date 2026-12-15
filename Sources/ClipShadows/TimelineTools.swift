import SwiftUI

/// Keep starting actions and ongoing work visible without creating five empty
/// lanes, a scrolling ruler and disabled editing controls on a blank project.
struct EmptyTimeline: View {
    @EnvironmentObject private var store: EditorStore

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 16) {
                Text("Timeline").font(.headline).accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Add Caption", systemImage: "captions.bubble") { store.insertCaption() }
                    .help("Add a caption (⌘T)")
                Button("Import Subtitles…", systemImage: "text.badge.plus") {
                    store.showPage(.captions)
                    store.presentSubtitlePanel()
                }
                Button("Open Project…", systemImage: "folder") { store.sheet = .projects }
                    .help("Open a project (⌘O)")
            }
            .disabled(store.busy)
            .padding(.horizontal, 14).frame(height: 46)
            Divider()
            TimelineStatus()
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

struct TimelineTools: View {
    @EnvironmentObject private var store: EditorStore

    @AppStorage("timelineThumbnails") private var thumbnails = true
    @AppStorage("timelineWaveforms") private var waveforms = true

    var body: some View {
        // Narrow windows keep every tool but show symbols only and drop the zoom slider.
        ViewThatFits(in: .horizontal) {
            tools(compact: false)
            tools(compact: true).labelStyle(.iconOnly)
        }
        .buttonStyle(.borderless)
        .menuStyle(.borderlessButton)
        .tint(.primary)
        .font(.callout.weight(.medium))
        .padding(.horizontal, 14)
        .frame(height: 42)
    }

    private func tools(compact: Bool) -> some View {
        HStack(spacing: compact ? 8 : 14) {
            Button { store.splitSelectedOrPlayhead() } label: { Label("Split", systemImage: "scissors") }
                .disabled(!store.canSplit).help("Split at playhead (⌘B)")
            Menu {
                Button("Trim Start to Playhead") { store.trimToPlayhead(.start) }.disabled(!store.canSplit)
                Button("Trim End to Playhead") { store.trimToPlayhead(.end) }.disabled(!store.canSplit)
                Divider()
                Button("Close Track Gaps") { store.closeGaps() }.disabled(!store.canCloseGaps)
            } label: { Label("Trim", systemImage: "arrow.left.and.line.vertical.and.arrow.right") }.fixedSize()
            .disabled(!store.canSplit && !store.canCloseGaps)
            .help("Trim inside a shot or close gaps on the selected track")
            IconButton("Duplicate clip (⌘D)", "plus.square.on.square") { store.duplicateSelectedClip() }
                .disabled(store.selectedClip == nil)
            IconButton("Delete selection (Delete)", "trash") { store.deleteSelectedClip(ripple: false) }
                .disabled(!store.hasSelection)
            Divider().frame(height: 16)
            Button { store.insertCaption() } label: { Label("Caption", systemImage: "captions.bubble") }
                .help("Add caption (⌘T)")
            Menu {
                Button("Name Marker at Playhead…  ⇧M") { store.beginNamingMarker() }
                Button("Find in Timeline…  ⇧⌘F") { store.sheet = .moments }
            } label: {
                Label("Marker", systemImage: "bookmark")
            } primaryAction: {
                store.addMarker()
            }
            .fixedSize().help("Add marker (M), name a marker or search the timeline").disabled(!store.hasTimeline)
            Menu {
                Button("Detach Audio") { store.detachAudio() }.disabled(!store.canDetachAudio)
                Button("Find Silence…") { store.sheet = .silence }
                Button("Transcribe Clip…") { store.sheet = .transcribe }
            } label: { Label("Audio", systemImage: "waveform") }.fixedSize().disabled(!store.selectedHasAudio || store.busy)
            Menu {
                Button("Set Range Start (I)") { store.markIn() }
                Button("Set Range End (O)") { store.markOut() }
                Button("Mark Clip Range (X)") { store.markSelectedClip() }.disabled(store.selectedClip == nil)
                Button("Clear Range (⌥X)") { store.exportRange = nil }.disabled(store.exportRange == nil)
            } label: { Label("Range", systemImage: "selection.pin.in.out") }
            .fixedSize().disabled(!store.hasTimeline).help("Mark a range for export")
            Spacer()
            Menu {
                Toggle("Show Video Thumbnails", isOn: $thumbnails)
                Toggle("Show Audio Waveforms", isOn: $waveforms)
            } label: {
                Label("Timeline Appearance", systemImage: "slider.horizontal.3")
            }
            .labelStyle(.iconOnly).fixedSize().help("Timeline appearance")
            Toggle(isOn: $store.snapping) { Label("Snapping", systemImage: "arrow.right.and.line.vertical.and.arrow.left") }
                .toggleStyle(.button)
                .tint(.accentColor)
                .labelStyle(.iconOnly).help("Snap to clips, markers and playhead (N)")
            Divider().frame(height: 16)
            HStack(spacing: 3) {
                IconButton("Zoom out (⌘−)", "minus.magnifyingglass", size: 12) { store.setZoom(store.timelineZoom / 1.5) }
                if !compact {
                    Slider(value: Binding(get: { log2(max(store.timelineZoom, 0.0001)) },
                                          set: { store.setZoom(pow(2, $0)) }),
                           in: log2(min(1, store.fitZoom, store.timelineZoom))...log2(500))
                        .frame(width: 90).accessibilityLabel("Timeline zoom")
                        .accessibilityValue((store.timelineZoom / store.fitZoom).formatted(.percent.precision(.fractionLength(0))) + " of fit")
                }
                IconButton("Zoom in (⌘=)", "plus.magnifyingglass", size: 12) { store.setZoom(store.timelineZoom * 1.5) }
                IconButton("Zoom to fit (⇧Z)", "arrow.left.and.right.square", size: 14) { store.setZoom(store.fitZoom) }
            }
        }
    }
}

struct TimelineStatus: View {
    @EnvironmentObject private var store: EditorStore

    var body: some View {
        HStack(spacing: 8) {
            if store.isExporting {
                ProgressView(value: store.exportProgress).frame(width: 125)
                    .accessibilityLabel("Export progress")
                Text(store.exportStatus)
                Text(store.exportProgress.formatted(.percent.precision(.fractionLength(0)))).monospacedDigit()
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    if let remaining = store.exportRemaining { Text(remaining).monospacedDigit() }
                }
                Button("Cancel") { store.cancelExport() }.controlSize(.mini)
                    .keyboardShortcut(".", modifiers: [.command])
                    .help("Cancel the export (⌘.). No partial file is kept.")
            } else if store.isProcessingTool || store.isImporting {
                ProgressView().controlSize(.mini)
                Text(store.isImporting ? store.importStatus : store.toolStatus)
                if store.isProcessingTool {
                    Button("Cancel") { store.toolTask?.cancel() }.controlSize(.mini)
                }
            } else if store.saveFailed {
                Label("Unsaved changes", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.primary)
                Button("Retry Save") { store.saveProject() }.controlSize(.small)
                Button("Save a Copy") { store.duplicateProject() }.controlSize(.small).disabled(store.busy)
            } else if let message = store.statusBanner {
                Text(message).lineLimit(1)
                    .task(id: message) {
                        do { try await Task.sleep(for: .seconds(5)) } catch { return }
                        if store.statusBanner == message { store.statusBanner = nil }
                    }
            } else {
                Label(store.hasUnsavedChanges ? "Saving…" : store.revision == nil ? "New project" : "Saved",
                      systemImage: store.hasUnsavedChanges ? "clock" : "checkmark.circle")
                if let caption = store.selectedCaption {
                    Divider().frame(height: 12)
                    Text("Caption · \(caption.duration.durationText) · \(caption.text.prefix(80))").lineLimit(1)
                } else if let clip = store.selectedClip {
                    Divider().frame(height: 12)
                    Text("\(clip.name) · \(clip.timelineDuration.durationText)").lineLimit(1)
                }
            }
            if let range = store.exportRange, !store.busy {
                Divider().frame(height: 12)
                Text("Range  \(store.clock(range.lowerBound)) – \(store.clock(range.upperBound))")
                    .monospacedDigit().lineLimit(1).layoutPriority(1)
                IconButton("Clear range (⌥X)", "xmark.circle.fill", size: 12) { store.exportRange = nil }
            }
            if !store.lastExport.isEmpty, !store.isExporting {
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting(store.lastExport) }
                    .buttonStyle(.link)
            }
            Spacer()
            Text("\(store.project.clips.count) \(store.project.clips.count == 1 ? "clip" : "clips") · \(store.project.captions.count) \(store.project.captions.count == 1 ? "caption" : "captions")")
            Divider().frame(height: 12)
            IconButton("Keyboard shortcuts (⌘/)", "keyboard", size: 13) { store.sheet = .shortcuts }
        }
        .font(.callout).foregroundStyle(.secondary)
        .lineLimit(1)
        .padding(.horizontal, 14).frame(height: 30)
    }
}
