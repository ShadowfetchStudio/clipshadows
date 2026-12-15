import AVKit
import SwiftUI

struct ProgramMonitor: NSViewRepresentable {
    let player: AVPlayer
    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.controlsStyle = .none
        view.allowsVideoFrameAnalysis = false
        view.player = player
        view.videoGravity = .resizeAspect
        view.setAccessibilityLabel("Project preview")
        return view
    }
    func updateNSView(_ view: AVPlayerView, context: Context) {
        if view.player !== player { view.player = player }
    }
}

struct ViewerPane: View {
    @EnvironmentObject private var store: EditorStore
    @State private var showTimecode = false
    @State private var timecode = ""
    @State private var invalidTimecode = false

    var body: some View {
        VStack(spacing: 0) {
            viewerHeader
            GeometryReader { geo in
                let aspect = store.project.canvas.aspectRatio
                let width = max(1, min(geo.size.width - 16, (geo.size.height - 16) * aspect))
                ZStack {
                    if store.hasTimeline {
                        // The picture itself sits on black, as in any video player.
                        ZStack {
                            Color.black
                            if store.previewEnabled && !store.isBuildingPreview && !store.canPlayPreview {
                                VStack(spacing: 10) {
                                    Label("Preview Unavailable", systemImage: "film")
                                        .font(.headline).foregroundStyle(.white)
                                    Button("Retry Preview") { store.schedulePreviewRebuild() }
                                        .buttonStyle(.borderedProminent)
                                }
                            } else {
                                ProgramMonitor(player: store.player)
                                SafeZoneGuide(overlay: store.project.safeZone).allowsHitTesting(false)
                            }
                        }
                        .frame(width: width, height: width / aspect)
                        .clipped()
                        .overlay(Rectangle().strokeBorder(.separator))
                    } else {
                        emptyViewer
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .background(store.hasTimeline ? Color(white: 0.085) : Color(nsColor: .controlBackgroundColor))
            if store.hasTimeline { transport }
        }
    }

    private var viewerHeader: some View {
        HStack(spacing: 8) {
            Menu {
                Picker("Canvas", selection: Binding(get: { store.project.canvas }, set: { value in
                    store.edit("Change Canvas") { $0.canvas = value }
                })) {
                    ForEach(CanvasPreset.allCases) { format in
                        Text("\(format.title) · \(format.dimensions)").tag(format)
                    }
                }
                Divider()
                Picker("Frame rate", selection: Binding(get: { store.project.fps }, set: { value in
                    store.edit("Change Frame Rate") { $0.fps = value }
                })) {
                    ForEach(FrameRatePreset.allCases) { fps in Text(fps.label).tag(fps) }
                }
                Divider()
                Button("Project Settings…") { store.sheet = .details }
            } label: {
                Label(store.project.canvas.dimensions, systemImage: store.project.canvas.symbol)
                    .font(.callout.monospacedDigit())
            }
            .menuStyle(.borderlessButton).fixedSize().help("Canvas and frame rate")
            Spacer(minLength: 0)
            if store.isBuildingPreview { ProgressView().controlSize(.mini).help("Preparing preview") }
            Menu {
                Picker("Viewer guides", selection: Binding(get: { store.project.safeZone }, set: { value in
                    store.edit("Change Viewer Guides", preview: false) { $0.safeZone = value }
                })) {
                    ForEach(SafeZoneOverlay.allCases) { zone in Text(zone.rawValue).tag(zone) }
                }
            } label: {
                Label("Guides", systemImage: "viewfinder")
                    .foregroundStyle(store.project.safeZone == .none ? Color.primary : Color.accentColor)
            }
            .menuStyle(.borderlessButton).fixedSize().help("Safe areas appear in the viewer only")
        }
        .padding(.horizontal, 14)
        .frame(height: 38)
    }

    private var emptyViewer: some View {
        let noMedia = store.project.mediaPool.isEmpty
        return VStack(spacing: 10) {
            Image(systemName: noMedia ? "rectangle.stack.badge.play" : "film.stack")
                .font(.largeTitle).foregroundStyle(.secondary).accessibilityHidden(true)
            Text(noMedia ? "Start a Movie" : "Add a Clip")
                .font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader)
            Text(noMedia ? "Drop video, photos or audio here."
                         : "Double-click a file in the library to add it to your timeline.")
                .foregroundStyle(.secondary).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                if noMedia {
                    Button("Try a Sample") { store.createSample() }
                        .disabled(store.busy)
                }
                Button("Import Media…") { store.presentImportMediaPanel(addToTimeline: store.addOnImport) }
                    .buttonStyle(.borderedProminent)
                    .disabled(store.isImporting)
            }
            .controlSize(.large).padding(.top, 6)
        }
        .padding(.horizontal, 20)
    }

    private var transport: some View {
        HStack(spacing: 4) {
            Button {
                timecode = store.clock(store.playhead)
                invalidTimecode = false
                showTimecode = true
            } label: {
                Text(store.clock(store.playhead)).font(.body.monospacedDigit().weight(.medium)).fixedSize()
            }
            .buttonStyle(.plain).help("Go to timecode")
            .accessibilityLabel("Playhead \(store.clock(store.playhead)). Go to timecode")
            .popover(isPresented: $showTimecode) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Go to Timecode").font(.headline)
                    TextField("00:00:00:00", text: $timecode).font(.body.monospaced()).onSubmit(goToTime)
                    if invalidTimecode { Label("Enter seconds or a valid timecode.", systemImage: "exclamationmark.triangle").font(.callout) }
                    HStack {
                        Spacer()
                        Button("Cancel") { showTimecode = false }.keyboardShortcut(.cancelAction)
                        Button("Go", action: goToTime).keyboardShortcut(.defaultAction)
                    }
                }.padding().frame(width: 234)
            }
            Spacer(minLength: 0)
            ViewThatFits(in: .horizontal) {
                playbackButtons(expanded: true).fixedSize()
                playbackButtons(expanded: false).fixedSize()
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 1) {
                if store.shuttleRate != 0 && store.shuttleRate != 1 {
                    Text(store.shuttleRate.formatted(.number.precision(.fractionLength(0))) + "×")
                        .font(.callout.monospacedDigit()).foregroundStyle(.secondary)
                        .accessibilityLabel("Playing at \(Int(store.shuttleRate)) times speed")
                }
                Text(store.clock(store.project.totalDuration))
                    .font(.callout.monospacedDigit()).foregroundStyle(.secondary)
                    .accessibilityLabel("Total duration \(store.clock(store.project.totalDuration))")
            }.fixedSize()
        }
        .disabled(!store.hasTimeline)
        .padding(.horizontal, 12).frame(height: 44)
    }

    private func playbackButtons(expanded: Bool) -> some View {
        HStack(spacing: expanded ? 6 : 2) {
            if expanded {
                IconButton("Start (⌘←)", "backward.end.fill", size: 12) { store.seek(to: 0) }
                IconButton("Play backward (J)", "backward.fill", size: 12) { store.shuttle(forward: false) }
                    .disabled(!store.canPlayPreview)
            }
            IconButton("Previous frame (←)", "backward.frame.fill") { store.stepFrame(delta: -1) }
            Button { store.togglePlay() } label: {
                Image(systemName: store.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                    .font(.title).frame(width: 32, height: 32).contentShape(Rectangle())
            }
            .accessibilityLabel(store.isPlaying ? "Pause" : "Play")
            .help(store.isPlaying ? "Pause (Space)" : "Play (Space)")
            .disabled(!store.canPlayPreview && !store.isPlaying)
            IconButton("Next frame (→)", "forward.frame.fill") { store.stepFrame(delta: 1) }
            if expanded {
                IconButton("Play forward, faster with each press (L)", "forward.fill", size: 12) { store.shuttle(forward: true) }
                    .disabled(!store.canPlayPreview)
                IconButton("End (⌘→)", "forward.end.fill", size: 12) { store.seek(to: store.project.totalDuration) }
            }
        }
        .buttonStyle(.borderless).tint(.primary)
    }

    private func goToTime() {
        guard let t = TimecodeFormatter.parse(timecode, fps: store.project.fps.rawValue), t <= store.project.totalDuration else {
            invalidTimecode = true
            return
        }
        store.pause()
        store.seek(to: t)
        showTimecode = false
    }
}

struct SafeZoneGuide: View {
    let overlay: SafeZoneOverlay

    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            func rect(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> Path {
                Path(CGRect(x: x * w, y: y * h, width: width * w, height: height * h))
            }
            let line = StrokeStyle(lineWidth: 1, dash: [6, 4])
            guard overlay != .none else { return }
            if overlay == .broadcast {
                context.stroke(rect(0.05, 0.05, 0.9, 0.9), with: .color(.yellow.opacity(0.75)), style: line)
                context.stroke(rect(0.10, 0.10, 0.8, 0.8), with: .color(.cyan.opacity(0.75)), style: line)
            } else {
                let bottom: CGFloat = overlay == .reels ? 0.26 : overlay == .tiktok ? 0.22 : 0.18
                let right: CGFloat = overlay == .shorts ? 0.20 : 0.17
                let top: CGFloat = overlay == .reels ? 0.14 : 0.10
                var mask = rect(0, 0, 1, 1)
                let area = rect(0.055, top, 1 - 0.055 - right, 1 - top - bottom)
                mask.addPath(area)
                context.fill(mask, with: .color(.black.opacity(0.32)), style: FillStyle(eoFill: true))
                context.stroke(area, with: .color(.white.opacity(0.85)), style: line)
            }
        }
        .accessibilityHidden(true)
    }
}
