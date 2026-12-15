import AppKit
import SwiftUI
import UniformTypeIdentifiers

@main
struct ClipShadowsApp: App {
    @StateObject private var store = EditorStore()

    init() {
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate(ignoringOtherApps: true)
    }

    var body: some Scene {
        WindowGroup("ClipShadows") {
            ClipShadowsRootView()
                .environmentObject(store)
                .preferredColorScheme(.dark)
                .frame(minWidth: 1220, minHeight: 780)
        }
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Import Media (4K Video / Audio)…") {
                    store.presentImportMediaPanel()
                }
                .keyboardShortcut("i", modifiers: [.command])
            }
            CommandMenu("Timeline") {
                Button("Play / Pause") { store.togglePlay() }
                    .keyboardShortcut(.space, modifiers: [])
                Button("Split Clip at Playhead") { store.splitSelectedOrPlayhead() }
                    .keyboardShortcut("b", modifiers: [.command])
                Button("Ripple Delete Selected Clip") { store.deleteSelectedClip(ripple: true) }
                    .keyboardShortcut(.delete, modifiers: [.command])
                Divider()
                Button("Remove Dead Air (Jump Cuts)") { store.removeDeadAirOnSelectedClip() }
                Button("Generate Auto-Captions") { store.generateAutoCaptions() }
            }
        }
    }
}

struct ClipShadowsRootView: View {
    @EnvironmentObject var store: EditorStore
    @Environment(\.undoManager) private var undoManager
    @State private var page: StudioPage = .edit
    @State private var isDropTargeted = false
    @State private var gradeMaster = false
    @State private var exportCodec: ExportCodecPreset = .hevc
    @State private var exportCanvas: CanvasPreset = .uhd4K16x9
    @State private var exportFPS: FrameRatePreset = .fps30
    @State private var captionStylePreset: CaptionStyle = .viralPop

    var body: some View {
        ZStack {
            CSTheme.bg.ignoresSafeArea()

            VStack(spacing: 0) {
                topStudioBar
                Divider().overlay(CSTheme.border)

                if let err = store.errorBanner {
                    banner(text: err, color: CSTheme.accent) { store.errorBanner = nil }
                } else if let msg = store.statusBanner {
                    banner(text: msg, color: CSTheme.good) { store.statusBanner = nil }
                }

                // Upper Workspace: Left Panel + Center 4K Program Monitor + Right Inspector
                HStack(spacing: 0) {
                    leftLibraryPanel
                        .frame(width: 265)
                        .background(CSTheme.panel)
                        .overlay(alignment: .trailing) {
                            Rectangle().fill(CSTheme.border).frame(width: 1)
                        }

                    centerMonitorPanel
                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                    rightInspectorPanel
                        .frame(width: 310)
                        .background(CSTheme.panel)
                        .overlay(alignment: .leading) {
                            Rectangle().fill(CSTheme.border).frame(width: 1)
                        }
                }
                .frame(maxHeight: .infinity)

                Divider().overlay(CSTheme.border)

                // Lower Multi-Track NLE Timeline
                MultiTrackTimelineView()
                    .frame(height: 245)
            }
        }
        .onAppear { store.attachUndoManager(undoManager) }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in store.flush() }
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
            handleDrop(providers)
        }
        .overlay {
            if isDropTargeted {
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(CSTheme.accent, style: StrokeStyle(lineWidth: 3, dash: [8]))
                    .background(CSTheme.accent.opacity(0.08))
                    .overlay {
                        VStack(spacing: 10) {
                            Image(systemName: "film.stack")
                                .font(.system(size: 46))
                                .foregroundStyle(CSTheme.accent)
                            Text("Drop 4K Video, WAV, or MP3 to import into ClipShadows")
                                .font(.headline)
                        }
                    }
                    .padding(14)
            }
        }
    }

    // MARK: - Top Studio Bar

    private var topStudioBar: some View {
        HStack(spacing: 14) {
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(LinearGradient(colors: [Color(red: 0.14, green: 0.17, blue: 0.24), Color(red: 0.06, green: 0.07, blue: 0.10)], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 30, height: 30)
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(CSTheme.accent.opacity(0.55), lineWidth: 1))
                    Text("C")
                        .font(.system(size: 16, weight: .black, design: .rounded))
                        .foregroundStyle(LinearGradient(colors: [.white, CSTheme.silver], startPoint: .top, endPoint: .bottom))
                }
                TextField("Project Name", text: Binding(
                    get: { store.project.name },
                    set: { value in store.edit("Rename Project", preview: false) { $0.name = value } }
                ))
                .textFieldStyle(.plain)
                .font(.system(size: 13.5, weight: .bold))
                .frame(width: 150)
            }

            Divider().frame(height: 18)

            // DaVinci Resolve-style Page Switcher
            HStack(spacing: 4) {
                ForEach(StudioPage.allCases) { p in
                    Button {
                        page = p
                        if p == .deliver {
                            exportCanvas = store.project.canvas
                            exportFPS = store.project.fps
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: p.icon)
                                .font(.system(size: 11.5, weight: .semibold))
                            Text(p.rawValue)
                                .font(.system(size: 12.5, weight: .semibold))
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(page == p ? CSTheme.accent.opacity(0.2) : Color.clear)
                        .foregroundStyle(page == p ? CSTheme.accent : .secondary)
                        .clipShape(RoundedRectangle(cornerRadius: 7))
                        .overlay(
                            RoundedRectangle(cornerRadius: 7)
                                .stroke(page == p ? CSTheme.accent.opacity(0.5) : Color.clear, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

            Spacer()

            // Instant CapCut Canvas / FPS / Safe-Zone Switchers
            HStack(spacing: 8) {
                Picker("Canvas", selection: Binding(
                    get: { store.project.canvas },
                    set: { value in store.edit("Change Canvas", preview: true) { $0.canvas = value } }
                )) {
                    ForEach(CanvasPreset.allCases) { preset in
                        Text(preset.shortLabel).tag(preset)
                    }
                }
                .labelsHidden()
                .frame(width: 108)

                Picker("FPS", selection: Binding(
                    get: { store.project.fps },
                    set: { value in store.edit("Change Frame Rate", preview: true) { $0.fps = value } }
                )) {
                    ForEach(FrameRatePreset.allCases) { f in
                        Text(f.label).tag(f)
                    }
                }
                .labelsHidden()
                .frame(width: 72)

                Picker("Safe Zone", selection: Binding(
                    get: { store.project.safeZone },
                    set: { value in store.edit("Change Guides", preview: false) { $0.safeZone = value } }
                )) {
                    ForEach(SafeZoneOverlay.allCases) { sz in
                        Text(sz.rawValue).tag(sz)
                    }
                }
                .labelsHidden()
                .frame(width: 120)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
        .background(CSTheme.panel)
    }

    // MARK: - Left Panel (Media Pool / Color Looks / Caption Templates)

    private var leftLibraryPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(leftPanelTitle)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.secondary)
                    .tracking(0.8)
                Spacer()
                if page == .edit || page == .deliver {
                    Button {
                        store.presentImportMediaPanel()
                    } label: {
                        Label("Import", systemImage: "plus")
                            .font(.system(size: 11, weight: .bold))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(CSTheme.accent)
                            .foregroundStyle(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)

            if page == .color {
                ScrollView {
                    VStack(spacing: 8) {
                        ForEach(ColorLookPreset.allCases) { look in
                            Button {
                                applyLook(look)
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(look.rawValue)
                                            .font(.system(size: 12.5, weight: .semibold))
                                        Text(gradeMaster ? "Apply to Master Grade" : "Apply to Selected Clip")
                                            .font(.system(size: 10))
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: "wand.and.stars")
                                        .foregroundStyle(CSTheme.accent)
                                }
                                .padding(10)
                                .background(CSTheme.card)
                                .clipShape(RoundedRectangle(cornerRadius: 9))
                                .overlay(RoundedRectangle(cornerRadius: 9).stroke(CSTheme.border, lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 12)
                }
            } else if page == .captions {
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        Button {
                            store.generateAutoCaptions(style: captionStylePreset)
                        } label: {
                            HStack {
                                Image(systemName: "sparkles")
                                Text(store.isProcessingTool ? "Transcribing…" : "Auto-Caption Timeline")
                                    .font(.system(size: 12.5, weight: .bold))
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(CSTheme.accent)
                            .foregroundStyle(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                        .buttonStyle(.plain)
                        .disabled(store.project.clips.isEmpty || store.isProcessingTool)

                        Text("CAPCUT STYLE TEMPLATES")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.secondary)
                            .padding(.top, 4)

                        ForEach(CaptionStyle.allCases) { style in
                            Button {
                                captionStylePreset = style
                                store.applyStyleToAllCaptions(style)
                            } label: {
                                HStack {
                                    Text(style.rawValue)
                                        .font(.system(size: 12, weight: .semibold))
                                    Spacer()
                                    if captionStylePreset == style {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundStyle(CSTheme.accent)
                                    }
                                }
                                .padding(10)
                                .background(captionStylePreset == style ? CSTheme.card : CSTheme.bg)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(captionStylePreset == style ? CSTheme.accent : CSTheme.border, lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }

                        Divider().overlay(CSTheme.border).padding(.vertical, 4)

                        Button {
                            store.exportSRTSubtitles()
                        } label: {
                            Label("Export .SRT Subtitles…", systemImage: "doc.text")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .disabled(store.project.captions.isEmpty)
                    }
                    .padding(.horizontal, 12)
                }
            } else {
                // Media Pool
                if store.project.mediaPool.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "film.stack")
                            .font(.system(size: 28))
                            .foregroundStyle(.secondary)
                        Text("Media Pool Empty")
                            .font(.system(size: 13, weight: .semibold))
                        Text("Drop 4K MP4/MOV clips, VoiceShadows WAVs, or MP3 music here.")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(20)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 8) {
                            ForEach(store.project.mediaPool) { asset in
                                HStack(spacing: 8) {
                                    Image(systemName: asset.kind == .video ? "film.fill" : "waveform")
                                        .foregroundStyle(asset.kind == .video ? CSTheme.videoTrack : CSTheme.voiceTrack)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(asset.name)
                                            .font(.system(size: 12, weight: .semibold))
                                            .lineLimit(1)
                                        Text("\(asset.resolutionLabel) · \(String(format: "%.1fs", asset.duration))")
                                            .font(.system(size: 10, design: .monospaced))
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Button {
                                        store.appendToTimeline(media: asset)
                                    } label: {
                                        Image(systemName: "plus.circle.fill")
                                            .font(.system(size: 16))
                                            .foregroundStyle(CSTheme.silver)
                                    }
                                    .buttonStyle(.plain)
                                    .help("Append to Timeline")
                                }
                                .padding(9)
                                .background(CSTheme.card)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(CSTheme.border, lineWidth: 1))
                                .contextMenu {
                                    if asset.kind == .audio {
                                        Button("Add to Voice Track (A1)") { store.appendToTimeline(media: asset, trackOverride: .audioVoice) }
                                        Button("Add to Music Track (A2)") { store.appendToTimeline(media: asset, trackOverride: .audioMusic) }
                                    } else {
                                        Button("Append to Main Video (V1)") { store.appendToTimeline(media: asset, trackOverride: .videoMain) }
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 12)
                    }
                }
            }
        }
    }

    private var leftPanelTitle: String {
        switch page {
        case .edit, .deliver: return "MEDIA POOL (\(store.project.mediaPool.count))"
        case .color: return "CINEMA LUT LOOKS"
        case .captions: return "CAPCUT CAPTIONS"
        }
    }

    // MARK: - Center 4K Program Monitor & Transport Deck

    private var centerMonitorPanel: some View {
        VStack(spacing: 0) {
            GeometryReader { geo in
                let maxW = max(120, geo.size.width - 36)
                let maxH = max(120, geo.size.height - 24)
                let aspect = store.project.canvas.aspectRatio
                let fitW = min(maxW, maxH * aspect)
                let fitH = fitW / aspect

                ZStack {
                    Color.black.opacity(0.65)
                    ZStack {
                        ProgramMonitorView(player: store.player)
                        SafeZoneGuideView(overlay: store.project.safeZone)
                        if store.project.clips.isEmpty {
                            VStack(spacing: 10) {
                                Image(systemName: "play.rectangle.on.rectangle")
                                    .font(.system(size: 38))
                                    .foregroundStyle(.secondary)
                                Text("ClipShadows 4K Program Monitor")
                                    .font(.system(size: 15, weight: .bold))
                                Text("\(Int(store.project.canvas.size.width))×\(Int(store.project.canvas.size.height)) · \(store.project.fps.label)")
                                    .font(.system(size: 12, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                Button("Import 4K Video or Audio…") {
                                    store.presentImportMediaPanel()
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(CSTheme.accent)
                            }
                        }
                    }
                    .frame(width: fitW, height: fitH)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(CSTheme.border, lineWidth: 1))
                    .shadow(color: .black.opacity(0.6), radius: 14)
                }
            }

            // Transport Controls Bar
            HStack(spacing: 14) {
                Text(TimecodeFormatter.format(store.playhead, fps: store.project.fps.rawValue))
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .foregroundStyle(CSTheme.accent)
                    .frame(width: 96, alignment: .leading)

                Spacer()

                HStack(spacing: 12) {
                    Button { store.seek(to: 0) } label: { Image(systemName: "backward.end.fill") }
                    Button { store.stepFrame(delta: -1) } label: { Image(systemName: "backward.frame.fill") }
                    Button { store.togglePlay() } label: {
                        Image(systemName: store.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                            .font(.system(size: 26))
                            .foregroundStyle(CSTheme.accent)
                    }
                    Button { store.stepFrame(delta: 1) } label: { Image(systemName: "forward.frame.fill") }
                }
                .buttonStyle(.plain)

                Spacer()

                HStack(spacing: 8) {
                    if store.isBuildingPreview {
                        ProgressView().controlSize(.mini)
                    }
                    Text(TimecodeFormatter.format(store.project.totalDuration, fps: store.project.fps.rawValue))
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
                .frame(width: 110, alignment: .trailing)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 8)
            .background(CSTheme.panel)
            .overlay(alignment: .top) {
                Rectangle().fill(CSTheme.border).frame(height: 1)
            }
        }
    }

    // MARK: - Right Inspector (Edit / Color / Captions / Deliver 4K)

    private var rightInspectorPanel: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                switch page {
                case .edit:
                    editInspector
                case .color:
                    colorInspector
                case .captions:
                    captionInspector
                case .deliver:
                    deliverInspector
                }
            }
            .padding(14)
        }
    }

    @ViewBuilder
    private var editInspector: some View {
        if let clip = store.selectedClip {
            let b = Binding<TimelineClip>(
                get: { store.selectedClip ?? clip },
                set: { store.selectedClip = $0 }
            )
            Text("CLIP INSPECTOR")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(CSTheme.accent)
                .tracking(0.8)

            Text(clip.name)
                .font(.system(size: 14, weight: .bold))

            inspectorGroup("Transform & Reframe") {
                Picker("Canvas Fit", selection: b.transform.fillMode) {
                    ForEach(FillMode.allCases) { m in Text(m.rawValue).tag(m) }
                }
                .font(.system(size: 12))

                sliderRow("Scale", value: b.transform.scale, range: 0.4...2.5, fmt: "%.2fx")
                sliderRow("Pan X", value: b.transform.panX, range: -1.0...1.0, fmt: "%.2f")
                sliderRow("Pan Y", value: b.transform.panY, range: -1.0...1.0, fmt: "%.2f")
                sliderRow("Rotation", value: b.transform.rotationDegrees, range: -180...180, fmt: "%.0f°")
                sliderRow("Opacity", value: b.transform.opacity, range: 0.0...1.0, fmt: "%.0f%%", multiplier: 100)
            }

            inspectorGroup("Retime & Transitions") {
                sliderRow("Speed", value: b.speed, range: 0.25...4.0, fmt: "%.2fx")
                Picker("Transition In", selection: b.transitionIn) {
                    ForEach(ClipTransition.allCases) { t in Text(t.rawValue).tag(t) }
                }
                .font(.system(size: 12))
                if clip.transitionIn != .cut {
                    sliderRow("Trans. Dur", value: b.transitionDuration, range: 0.15...1.5, fmt: "%.2fs")
                }
            }

            inspectorGroup("Audio Mix") {
                Toggle("Mute Clip Audio", isOn: b.muted)
                    .font(.system(size: 12))
                sliderRow("Volume", value: b.volume, range: 0.0...2.0, fmt: "%.0f%%", multiplier: 100)
                sliderRow("Fade In", value: b.fadeIn, range: 0.0...3.0, fmt: "%.2fs")
                sliderRow("Fade Out", value: b.fadeOut, range: 0.0...3.0, fmt: "%.2fs")
            }
        } else {
            Text("Select a clip on the timeline to inspect Transform, Speed, Transitions, and Audio.")
                .font(.system(size: 12.5))
                .foregroundStyle(.secondary)
                .padding(.top, 20)
        }
    }

    @ViewBuilder
    private var colorInspector: some View {
        let gradeBinding = Binding<ColorGrade>(
            get: {
                if gradeMaster || store.selectedClip == nil {
                    return store.project.masterGrade
                }
                return store.selectedClip?.grade ?? ColorGrade()
            },
            set: { newVal in
                if gradeMaster || store.selectedClip == nil {
                    store.edit("Adjust Color", merge: "master") { $0.masterGrade = newVal }
                } else if var c = store.selectedClip {
                    c.grade = newVal
                    store.selectedClip = c
                }
            }
        )

        HStack {
            Text("COLOR GRADING (METAL GPU)")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(CSTheme.accent)
                .tracking(0.8)
            Spacer()
            Button("Reset") {
                gradeBinding.wrappedValue = ColorGrade()
            }
            .buttonStyle(.bordered)
            .controlSize(.mini)
        }

        Picker("Target", selection: $gradeMaster) {
            Text("Selected Clip").tag(false)
            Text("Master Timeline").tag(true)
        }
        .pickerStyle(.segmented)

        Toggle("Bypass Grade (Before / After)", isOn: gradeBinding.bypass)
            .font(.system(size: 12, weight: .medium))

        inspectorGroup("Primary Wheels & Tone") {
            sliderRow("Exposure", value: gradeBinding.exposure, range: -2.0...2.0, fmt: "%+.2f EV")
            sliderRow("Contrast", value: gradeBinding.contrast, range: 0.5...1.6, fmt: "%.2f")
            sliderRow("Highlights", value: gradeBinding.highlights, range: 0.5...1.2, fmt: "%.2f")
            sliderRow("Shadows", value: gradeBinding.shadows, range: -0.3...0.3, fmt: "%+.2f")
        }

        inspectorGroup("Color Balance & Detail") {
            sliderRow("Temp (K)", value: gradeBinding.temperature, range: 3500...9500, fmt: "%.0f K")
            sliderRow("Tint", value: gradeBinding.tint, range: -50...50, fmt: "%+.0f")
            sliderRow("Saturation", value: gradeBinding.saturation, range: 0.0...2.0, fmt: "%.2f")
            sliderRow("Vibrance", value: gradeBinding.vibrance, range: -0.5...1.0, fmt: "%+.2f")
            sliderRow("Sharpness", value: gradeBinding.sharpness, range: 0.0...1.5, fmt: "%.2f")
            sliderRow("Vignette", value: gradeBinding.vignette, range: 0.0...1.0, fmt: "%.2f")
        }
    }

    @ViewBuilder
    private var captionInspector: some View {
        Text("CAPTION & TITLE INSPECTOR")
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(CSTheme.accent)
            .tracking(0.8)

        if let cue = store.selectedCaption {
            let b = Binding<CaptionCue>(
                get: { store.selectedCaption ?? cue },
                set: { store.selectedCaption = $0 }
            )
            inspectorGroup("Selected Caption Cue") {
                TextEditor(text: b.text)
                    .font(.system(size: 13, weight: .semibold))
                    .frame(height: 68)
                    .padding(6)
                    .background(CSTheme.bg)
                    .clipShape(RoundedRectangle(cornerRadius: 6))

                Picker("Style", selection: b.style) {
                    ForEach(CaptionStyle.allCases) { s in Text(s.rawValue).tag(s) }
                }
                .font(.system(size: 12))

                Toggle("ALL CAPS (Viral Style)", isOn: b.isUppercased)
                    .font(.system(size: 12))

                sliderRow("Font Size", value: b.fontSize, range: 24...96, fmt: "%.0f pt")
                sliderRow("Vertical Pos", value: b.yPosition, range: 0.12...0.90, fmt: "%.0f%%", multiplier: 100)

                HStack {
                    Text("In:").font(.system(size: 11)).foregroundStyle(.secondary)
                    TextField("0", value: b.startTime, format: .number.precision(.fractionLength(2)))
                        .textFieldStyle(.roundedBorder)
                    Text("Out:").font(.system(size: 11)).foregroundStyle(.secondary)
                    TextField("3", value: b.endTime, format: .number.precision(.fractionLength(2)))
                        .textFieldStyle(.roundedBorder)
                }

                Button("Delete Caption", role: .destructive) {
                    store.deleteCaption(cue)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        } else {
            Text("Click a caption block on Track T1 or click Auto-Caption Timeline to generate synced captions.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var deliverInspector: some View {
        Text("DELIVER 4K & SOCIAL EXPORT")
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(CSTheme.accent)
            .tracking(0.8)

        inspectorGroup("Quick One-Click Presets") {
            VStack(spacing: 7) {
                quickPresetButton("YouTube 4K UHD (HEVC · 16:9)", canvas: .uhd4K16x9, codec: .hevc, fps: .fps60)
                quickPresetButton("DaVinci Master (ProRes 422 HQ · 4K)", canvas: .uhd4K16x9, codec: .proRes422HQ, fps: .fps30)
                quickPresetButton("TikTok / Reels / Shorts (9:16 · 60fps)", canvas: .socialVertical9x16, codec: .h264, fps: .fps60)
                quickPresetButton("Instagram Feed Portrait (4:5 · H.264)", canvas: .portrait4x5, codec: .h264, fps: .fps30)
            }
        }

        inspectorGroup("Custom Hardware Export (VideoToolbox)") {
            Picker("Resolution", selection: $exportCanvas) {
                ForEach(CanvasPreset.allCases) { c in Text(c.rawValue).tag(c) }
            }
            .font(.system(size: 11.5))

            Picker("Codec", selection: $exportCodec) {
                ForEach(ExportCodecPreset.allCases) { c in Text(c.rawValue).tag(c) }
            }
            .font(.system(size: 11.5))

            Picker("Frame Rate", selection: $exportFPS) {
                ForEach(FrameRatePreset.allCases) { f in Text(f.label).tag(f) }
            }
            .font(.system(size: 11.5))

            if store.isExporting {
                ProgressView(value: store.exportProgress)
                    .tint(CSTheme.accent)
                Text(store.exportStatus)
                    .font(.system(size: 11.5))
                    .foregroundStyle(CSTheme.silver)
            } else {
                Button {
                    store.exportMovie(codec: exportCodec, canvas: exportCanvas, fps: exportFPS)
                } label: {
                    Label("Render & Export Video…", systemImage: "film.fill")
                        .font(.system(size: 13, weight: .bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(CSTheme.accent)
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
                .disabled(store.project.clips.isEmpty)

                Button {
                    store.batchExportYouTubeAndSocial(fps: exportFPS)
                } label: {
                    Label("Batch Export: 4K 16:9 + 9:16 Social", systemImage: "square.stack.3d.up.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.bordered)
                .disabled(store.project.clips.isEmpty)
            }
        }
    }

    // MARK: - Helpers

    private func quickPresetButton(_ title: String, canvas: CanvasPreset, codec: ExportCodecPreset, fps: FrameRatePreset) -> some View {
        Button {
            exportCanvas = canvas
            exportCodec = codec
            exportFPS = fps

        } label: {
            HStack {
                Text(title)
                    .font(.system(size: 11.5, weight: .semibold))
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
            .padding(8)
            .background(CSTheme.bg)
            .clipShape(RoundedRectangle(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7).stroke(CSTheme.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func applyLook(_ look: ColorLookPreset) {
        if gradeMaster || store.selectedClip == nil {
            store.edit("Apply Look") { $0.masterGrade = look.grade }
        } else if var c = store.selectedClip {
            c.grade = look.grade
            store.selectedClip = c
        }
        store.statusBanner = "Applied \(look.rawValue) look."
    }

    private func inspectorGroup<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(title.uppercased())
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.secondary)
                .tracking(0.6)
            content()
        }
        .padding(11)
        .background(CSTheme.card)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(CSTheme.border, lineWidth: 1))
    }

    private func sliderRow(_ label: String, value: Binding<Double>, range: ClosedRange<Double>, fmt: String, multiplier: Double = 1.0) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(label).font(.system(size: 11.5)).foregroundStyle(CSTheme.silver)
                Spacer()
                Text(String(format: fmt, value.wrappedValue * multiplier))
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            Slider(value: value, in: range)
                .controlSize(.small)
                .tint(CSTheme.accent)
        }
    }

    private func banner(text: String, color: Color, onDismiss: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(text).font(.system(size: 12, weight: .medium)).lineLimit(1)
            Spacer()
            Button(action: onDismiss) {
                Image(systemName: "xmark").font(.system(size: 10, weight: .bold))
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .background(color.opacity(0.12))
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        var handled = false
        for p in providers where p.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            handled = true
            p.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                guard let data = item as? Data, let url = URL(dataRepresentation: data, relativeTo: nil) else { return }
                let ext = url.pathExtension.lowercased()
                if ["mp4", "mov", "m4v", "wav", "mp3", "m4a", "aiff"].contains(ext) {
                    Task { @MainActor in
                        store.importMedia(from: url, autoAddToTimeline: true)
                    }
                }
            }
        }
        return handled
    }
}
