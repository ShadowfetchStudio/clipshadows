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
                let width = max(1, min(geo.size.width - 32, (geo.size.height - 26) * aspect))
                ZStack {
                    if store.hasTimeline {
                        // The picture itself sits on black, as in any video player.
                        ZStack {
                            Color.black
                            ProgramMonitor(player: store.player)
                            SafeZoneGuide(overlay: store.project.safeZone).allowsHitTesting(false)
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
            transport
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
        .frame(height: 40)
    }

    private var emptyViewer: some View {
        ContentUnavailableView {
            Label(store.project.mediaPool.isEmpty ? "Start with a Clip" : "Your Timeline Is Empty",
                  systemImage: "rectangle.stack.badge.play")
        } description: {
            Text(store.project.mediaPool.isEmpty
                 ? "Drop movies, photos or audio into this window, or import them."
                 : "Double-click media in the library to add it to the timeline.")
        } actions: {
            Button("Import Media…") { store.presentImportMediaPanel(addToTimeline: true) }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(store.isImporting)
            if store.project.mediaPool.isEmpty {
                Button("Try a Sample") { store.createSample() }
                    .disabled(store.busy)
            }
        }
    }

    private var transport: some View {
        HStack(spacing: 4) {
            Button {
                timecode = store.clock(store.playhead)
                invalidTimecode = false
                showTimecode = true
            } label: {
                Text(store.clock(store.playhead)).font(.callout.monospacedDigit().weight(.medium))
            }
            .buttonStyle(.plain).help("Go to timecode")
            .accessibilityLabel("Playhead \(store.clock(store.playhead)). Go to timecode")
            .popover(isPresented: $showTimecode) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Go to Timecode").font(.headline)
                    TextField("00:00:00:00", text: $timecode).font(.body.monospaced()).onSubmit(goToTime)
                    if invalidTimecode { Text("Enter seconds or a valid timecode.").font(.caption).foregroundStyle(.red) }
                    HStack {
                        Spacer()
                        Button("Cancel") { showTimecode = false }.keyboardShortcut(.cancelAction)
                        Button("Go", action: goToTime).keyboardShortcut(.defaultAction)
                    }
                }.padding().frame(width: 234)
            }
            Spacer(minLength: 0)
            HStack(spacing: 4) {
                IconButton("Start (⌘←)", "backward.end.fill", size: 12) { store.seek(to: 0) }
                IconButton("Play backward (J)", "backward.fill", size: 12) { store.shuttle(forward: false) }
                    .disabled(!store.canPlayPreview)
                IconButton("Previous frame (←)", "backward.frame.fill") { store.stepFrame(delta: -1) }
                IconButton(store.isPlaying ? "Pause (Space)" : "Play (Space)",
                           store.isPlaying ? "pause.fill" : "play.fill", size: 21) { store.togglePlay() }
                    .disabled(!store.canPlayPreview && !store.isPlaying)
                    .frame(width: 30)
                IconButton("Next frame (→)", "forward.frame.fill") { store.stepFrame(delta: 1) }
                IconButton("Play forward, faster with each press (L)", "forward.fill", size: 12) { store.shuttle(forward: true) }
                    .disabled(!store.canPlayPreview)
                IconButton("End (⌘→)", "forward.end.fill", size: 12) { store.seek(to: store.project.totalDuration) }
            }.buttonStyle(.plain).tint(.primary)
            Spacer(minLength: 0)
            if store.shuttleRate != 0 && store.shuttleRate != 1 {
                Text(store.shuttleRate.formatted(.number.precision(.fractionLength(0))) + "×")
                    .font(.callout.monospacedDigit()).foregroundStyle(.secondary)
                    .accessibilityLabel("Playing at \(Int(store.shuttleRate)) times speed")
            }
            Text(store.clock(store.project.totalDuration))
                .font(.callout.monospacedDigit()).foregroundStyle(.secondary)
                .accessibilityLabel("Total duration \(store.clock(store.project.totalDuration))")
        }
        .disabled(!store.hasTimeline)
        .padding(.horizontal, 12).frame(height: 44)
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
