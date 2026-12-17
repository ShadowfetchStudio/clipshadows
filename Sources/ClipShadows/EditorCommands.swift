import SwiftUI

struct EditorCommands: Commands {
    @ObservedObject var store: EditorStore

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Project…") { store.sheet = .create }
                .keyboardShortcut("n").disabled(store.busy)
            Button("Open Project…") { store.sheet = .projects }
                .keyboardShortcut("o").disabled(store.busy)
            Button("Open Project Package…") { store.chooseProjectPackage() }
                .keyboardShortcut("o", modifiers: [.shift, .command]).disabled(store.busy)
            Button("Project Settings…") { store.sheet = .details }
                .keyboardShortcut("p", modifiers: [.command, .shift])
        }
        CommandGroup(replacing: .saveItem) {
            Button("Save") { store.saveProject() }.keyboardShortcut("s")
            Button("Save a Copy") { store.duplicateProject() }
                .keyboardShortcut("s", modifiers: [.command, .shift]).disabled(store.busy)
            Button("Save Project Package…") { store.choosePackageDestination() }
                .disabled(!store.hasTimeline || store.busy)
            Divider()
            Button("Import Media…") { store.presentImportMediaPanel(addToTimeline: store.addOnImport) }
                .keyboardShortcut("i").disabled(store.isImporting)
            Button("Import Subtitles…") { store.showPage(.captions); store.presentSubtitlePanel() }
                .keyboardShortcut("i", modifiers: [.command, .shift]).disabled(store.isProcessingTool)
            Divider()
            Button("Export Movie…") { store.sheet = .export }
                .keyboardShortcut("e").disabled(!store.hasTimeline || store.isExporting || store.sheet != nil)
            Button("Show Last Export in Finder") { store.revealLastExport() }
                .disabled(store.lastExport.isEmpty || store.isExporting || store.sheet != nil)
            Menu("Export Subtitles") {
                ForEach(SubtitleFile.Format.allCases) { format in
                    Button("\(format.name)…") { store.exportSRTSubtitles(format: format) }
                }
                if let range = store.exportRange {
                    Divider()
                    ForEach(SubtitleFile.Format.allCases) { format in
                        Button("\(format.name) for Range…") { store.exportSRTSubtitles(format: format, range: range) }
                            .disabled(store.project.captions(in: range).isEmpty)
                    }
                }
            }.disabled(store.project.captions.isEmpty)
        }
        CommandGroup(after: .pasteboard) {
            Divider()
            Button("Find…") {
                store.showLibrary = true
                store.findRequest = true
            }
            .keyboardShortcut("f")
            Button("Find in Timeline…") { store.sheet = .moments }
                .keyboardShortcut("f", modifiers: [.shift, .command]).disabled(!store.hasTimeline)
        }
        CommandGroup(after: .toolbar) {
            Button(store.showLibrary ? "Hide Library" : "Show Library") { store.showLibrary.toggle() }
                .keyboardShortcut("1", modifiers: [.option, .command])
            Button(store.showInspector ? "Hide Inspector" : "Show Inspector") { store.showInspector.toggle() }
                .keyboardShortcut("2", modifiers: [.option, .command])
            Button(store.showTimeline ? "Hide Timeline" : "Show Timeline") { store.showTimeline.toggle() }
                .keyboardShortcut("3", modifiers: [.option, .command])
            Divider()
            Menu("Workspace Size") {
                Button("Compact") { resize(width: 1040, height: 620) }
                Button("Standard") { resize(width: 1340, height: 840) }
            }
            Button("Edit") { store.showPage(.edit) }.keyboardShortcut("1")
            Button("Color") { store.showPage(.color) }.keyboardShortcut("2")
            Button("Captions") { store.showPage(.captions) }.keyboardShortcut("3")
            Divider()
            Button("Zoom In") { store.setZoom(store.timelineZoom * 1.5) }.keyboardShortcut("=")
            Button("Zoom Out") { store.setZoom(store.timelineZoom / 1.5) }.keyboardShortcut("-")
            Button("Zoom to Fit") { store.setZoom(store.fitZoom) }.keyboardShortcut("z", modifiers: [.shift])
        }
        CommandMenu("Timeline") {
            Group {
                Button(store.isPlaying ? "Pause" : "Play") { store.togglePlay() }.keyboardShortcut(.space, modifiers: [])
                    .disabled(!store.canPlayPreview && !store.isPlaying)
                Button("Play Backward") { store.shuttle(forward: false) }.keyboardShortcut("j", modifiers: [])
                    .disabled(!store.canPlayPreview)
                Button("Stop") { store.pause() }.keyboardShortcut("k", modifiers: [])
                Button("Play Forward") { store.shuttle(forward: true) }.keyboardShortcut("l", modifiers: [])
                    .disabled(!store.canPlayPreview)
                Button("Previous Frame") { store.stepFrame(delta: -1) }.keyboardShortcut(.leftArrow, modifiers: [])
                Button("Next Frame") { store.stepFrame(delta: 1) }.keyboardShortcut(.rightArrow, modifiers: [])
                Button("Go to Start") { store.seek(to: 0) }.keyboardShortcut(.leftArrow, modifiers: [.command])
                Button("Go to End") { store.seek(to: store.project.totalDuration) }.keyboardShortcut(.rightArrow, modifiers: [.command])
            }.disabled(!store.hasTimeline)
            Divider()
            Group {
                Button("Split at Playhead") { store.splitSelectedOrPlayhead() }.keyboardShortcut("b")
                Button("Trim Start to Playhead") { store.trimToPlayhead(.start) }.keyboardShortcut("[", modifiers: [.option])
                Button("Trim End to Playhead") { store.trimToPlayhead(.end) }.keyboardShortcut("]", modifiers: [.option])
            }.disabled(!store.canSplit)
            Button("Move Clip Earlier") { store.reorderSelected(forward: false) }
                .keyboardShortcut(.leftArrow, modifiers: [.option, .command]).disabled(!store.canReorder(forward: false))
            Button("Move Clip Later") { store.reorderSelected(forward: true) }
                .keyboardShortcut(.rightArrow, modifiers: [.option, .command]).disabled(!store.canReorder(forward: true))
            Button("Duplicate Clip") { store.duplicateSelectedClip() }.keyboardShortcut("d").disabled(store.selectedClip == nil)
            Button("Delete Selection") { store.deleteSelectedClip(ripple: false) }
                .keyboardShortcut(.delete, modifiers: []).disabled(!store.hasSelection)
            Button("Ripple Delete") { store.deleteSelectedClip() }
                .keyboardShortcut(.delete, modifiers: [.command]).disabled(!store.hasSelection)
            Button("Close Track Gaps") { store.closeGaps() }.disabled(!store.canCloseGaps)
            Divider()
            Toggle("Snapping", isOn: $store.snapping).keyboardShortcut("n", modifiers: [])
            Button("Add Marker") { store.addMarker() }.keyboardShortcut("m", modifiers: []).disabled(!store.hasTimeline)
            Button("Name Marker at Playhead…") { store.beginNamingMarker() }
                .keyboardShortcut("m", modifiers: [.shift]).disabled(!store.hasTimeline)
            Button("Previous Marker") { store.moveToMarker(forward: false) }.keyboardShortcut(.leftArrow, modifiers: [.option])
            Button("Next Marker") { store.moveToMarker(forward: true) }.keyboardShortcut(.rightArrow, modifiers: [.option])
            Divider()
            Group {
                Button("Set Range Start") { store.markIn() }.keyboardShortcut("i", modifiers: [])
                Button("Set Range End") { store.markOut() }.keyboardShortcut("o", modifiers: [])
                Button("Mark Clip Range") { store.markClip() }
                    .keyboardShortcut("x", modifiers: []).disabled(store.clipRangeTarget == nil)
                Button("Clear Range") { store.exportRange = nil }
                    .keyboardShortcut("x", modifiers: [.option]).disabled(store.exportRange == nil)
            }.disabled(!store.hasTimeline)
            Divider()
            Button("Add Caption") { store.insertCaption() }.keyboardShortcut("t")
            Button("Detach Audio") { store.detachAudio() }.disabled(!store.canDetachAudio)
            Button("Transcribe Clip…") { store.sheet = .transcribe }.disabled(store.transcriptionClip == nil || store.busy)
            Button("Find Silence…") { store.sheet = .silence }.disabled(!store.selectedHasAudio || store.busy)
        }
        CommandGroup(replacing: .help) {
            Button("ClipShadows Keyboard Shortcuts") { store.sheet = .shortcuts }
                .keyboardShortcut("/", modifiers: [.command])
        }
    }

    private func resize(width: CGFloat, height: CGFloat) {
        guard let window = NSApp.keyWindow, let screen = window.screen else { return }
        let bounds = screen.visibleFrame
        let size = CGSize(width: min(width, bounds.width), height: min(height, bounds.height))
        let target = CGRect(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2,
                            width: size.width, height: size.height)
        window.setFrame(target, display: true, animate: !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
    }
}
