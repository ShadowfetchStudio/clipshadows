import SwiftUI

struct MultiTrackTimelineView: View {
    @EnvironmentObject private var store: EditorStore
    @State private var offset = 0.0
    @State private var position = ScrollPosition(x: 0)
    @State private var pinchBase: Double?
    private let header: CGFloat = 116

    var body: some View {
        VStack(spacing: 0) {
            TimelineTools()
            Divider()
            GeometryReader { geo in
                let available = max(1, geo.size.width - header)
                let duration = store.project.totalDuration
                let zoom = store.timelineZoom
                let width = max(available, duration * zoom + 24)
                let unit = max(1, (geo.size.height - 26) / 5.45)
                let viewport = TimelineViewport(left: offset, width: available, zoom: zoom)
                HStack(spacing: 0) {
                    labels(unit: unit)
                        .frame(width: header)
                        .overlay(alignment: .trailing) { Divider() }
                    ScrollView(.horizontal) {
                        ZStack(alignment: .topLeading) {
                            VStack(spacing: 0) {
                                TimelineRuler(viewport: viewport)
                                    .frame(width: width, height: 26)
                                TimelineLanes(store: store, state: TimelineLaneState(store),
                                              viewport: viewport, unit: unit, width: width)
                                    .equatable()
                            }
                            playhead(height: geo.size.height).offset(x: store.playhead * zoom - 5)
                        }
                        .frame(width: width, height: geo.size.height, alignment: .topLeading)
                        .coordinateSpace(name: "timeline")
                    }
                    .scrollIndicators(.hidden)
                    .scrollPosition($position)
                    .simultaneousGesture(MagnifyGesture()
                        .onChanged { value in
                            let base = pinchBase ?? zoom
                            pinchBase = base
                            store.setZoom(base * value.magnification)
                        }
                        .onEnded { _ in pinchBase = nil })
                    .onScrollGeometryChange(for: CGFloat.self) { max(0, $0.contentOffset.x) } action: { _, x in
                        offset = x
                    }
                }
                .onChange(of: available) { _, width in store.updateFit(width: width, duration: duration) }
                .onChange(of: store.project.id, initial: true) { _, _ in
                    store.updateFit(width: available, duration: duration)
                    position.scrollTo(x: max(0, store.playhead * store.timelineZoom - available * 0.44))
                }
                .onChange(of: duration) { prior, value in
                    store.updateFit(width: available, duration: value, reset: prior == 0)
                }
                .onChange(of: zoom) { _, newZoom in
                    position.scrollTo(x: max(0, min(width - available, store.playhead * newZoom - available * 0.44)))
                }
                .onChange(of: store.playhead) { _, time in
                    let x = time * zoom
                    if x < offset || x > offset + available - 2 {
                        position.scrollTo(x: max(0, min(width - available, x - available * (store.isPlaying ? 0.12 : 0.5))))
                    }
                }
            }
            Divider()
            TimelineStatus()
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func labels(unit: CGFloat) -> some View {
        VStack(spacing: 0) {
            Button {
                store.showLibrary = true
                store.showPage(.edit)
                store.showIndex = true
            } label: {
                Label("Index", systemImage: "list.bullet").font(.caption.weight(.medium))
                    .frame(maxWidth: .infinity, minHeight: 26, alignment: .leading)
                    .padding(.leading, 12).contentShape(Rectangle())
            }.buttonStyle(.plain).help("Open the timeline index")
            laneTitle("Captions", code: "T1", color: Color(red: 0.49, green: 0.32, blue: 0.12), height: unit * 0.78)
            ForEach(TimelineLanes.order, id: \.self) { lane in
                laneTitle(lane.title, code: lane.code, color: lane.color, height: TimelineLanes.laneHeight(lane, unit: unit))
            }
        }
    }

    private func laneTitle(_ title: String, code: String, color: Color, height: CGFloat) -> some View {
        HStack(spacing: 7) {
            TrackBadge(code: code, color: color)
            Text(title).font(.callout.weight(.medium)).lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.leading, 10)
        .frame(height: height)
        .overlay(alignment: .top) { Divider() }
    }

    private func playhead(height: CGFloat) -> some View {
        VStack(spacing: 0) {
            Image(systemName: "arrowtriangle.down.fill").font(.body.bold())
            Rectangle().frame(width: 2)
        }.frame(width: 10, height: height)
            .foregroundStyle(Color(red: 1, green: 0.39, blue: 0.34))
            .shadow(color: .black.opacity(0.7), radius: 1)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

struct TimelineViewport: Equatable {
    let left: Double
    let width: Double
    let zoom: Double
    var lower: Double { max(0, left - 120) / zoom }
    var upper: Double { (left + width + 120) / zoom }

    func visible(_ start: Double, _ end: Double) -> Bool { start < upper && (end > lower || (start == end && start == lower)) }
    func x(_ start: Double) -> Double { max(lower, start) * zoom }
    func length(_ start: Double, _ end: Double) -> Double { max(2, (min(end, upper) - max(start, lower)) * zoom) }

    var step: Double {
        let base = 64 / zoom
        let unit = pow(10.0, floor(log10(base)))
        return ([1.0, 2, 5, 10].first { $0 * unit >= base } ?? 10) * unit
    }
}

private struct TimelineRuler: View {
    @EnvironmentObject private var store: EditorStore
    let viewport: TimelineViewport

    var body: some View {
        ZStack(alignment: .leading) {
            Rectangle().fill(Color(nsColor: .controlBackgroundColor).opacity(0.48))
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("timeline")).onChanged { value in
                    if store.isPlaying { store.pause() }
                    let time = value.location.x / viewport.zoom
                    store.seek(to: store.snapping ? store.project.snap(time, threshold: 5 / viewport.zoom) : store.project.frame(time))
                })
            Canvas { context, size in
                if let range = store.exportRange {
                    let x1 = range.lowerBound * viewport.zoom - viewport.left
                    let x2 = range.upperBound * viewport.zoom - viewport.left
                    let band = CGRect(x: x1, y: 0, width: x2 - x1, height: size.height)
                    context.fill(Path(band), with: .color(.accentColor.opacity(0.18)))
                    context.fill(Path(CGRect(x: x1, y: 0, width: x2 - x1, height: 3)), with: .color(.accentColor))
                    for edge in [x1, x2 - 2] {
                        context.fill(Path(CGRect(x: edge, y: 0, width: 2, height: size.height)), with: .color(.accentColor))
                    }
                }
                let step = viewport.step
                let start = max(0, floor(viewport.left / viewport.zoom / step) * step)
                let end = (viewport.left + viewport.width) / viewport.zoom
                for time in stride(from: start, through: end, by: step) {
                    let x = time * viewport.zoom - viewport.left
                    let label = step < 1 ? String(format: "%.1fs", time)
                        : String(format: "%02d:%02d", Int(time) / 60, Int(time) % 60)
                    if x >= -1 && x + 6 + Double(label.count) * 6.3 <= size.width {
                        context.draw(Text(label).font(.caption.monospacedDigit()).foregroundColor(.primary),
                                     at: CGPoint(x: x + 5, y: 4), anchor: .topLeading)
                    }
                    for n in 0..<5 {
                        let tick = x + Double(n) * step * viewport.zoom / 5
                        let h = n == 0 ? 8.0 : 4.0
                        context.fill(Path(CGRect(x: tick, y: size.height - h, width: 1, height: h)),
                                     with: .color(.secondary.opacity(0.5)))
                    }
                }
            }
            .frame(width: viewport.width, height: 26).offset(x: viewport.left)
            .allowsHitTesting(false)
            ForEach(store.project.markers.filter { viewport.visible($0.time, $0.time) }) { marker in
                Button { store.seek(to: marker.time) } label: {
                    Image(systemName: "bookmark.fill").foregroundStyle(Color.orange).font(.callout)
                        .shadow(color: .black.opacity(0.3), radius: 1)
                }
                .buttonStyle(.plain)
                .offset(x: max(0, marker.time * viewport.zoom - 5), y: 5)
                .help("\(marker.name) · \(store.clock(marker.time))")
                .accessibilityLabel("Marker, \(marker.name), \(store.clock(marker.time))")
                .contextMenu {
                    Button("Remove Marker", role: .destructive) {
                        store.edit("Remove Marker", preview: false) { $0.markers.removeAll { $0.id == marker.id } }
                    }
                }
            }
        }
    }
}

private struct LaneFloor: View {
    @EnvironmentObject private var store: EditorStore
    var body: some View {
        Color(nsColor: .controlBackgroundColor).opacity(0.64)
            .overlay(alignment: .top) { Divider() }
            .contentShape(Rectangle())
            .onTapGesture(coordinateSpace: .named("timeline")) { p in
                store.selectClip(nil)
                store.pause()
                store.seek(to: store.project.frame(p.x / store.timelineZoom))
            }
    }
}

/// Everything a lane displays, without the 30 Hz player clock. Equality compares
/// `projectRevision` in O(1) instead of diffing thousands of clips on every playhead tick.
struct TimelineLaneState: Equatable {
    let projectRevision: Int
    let clips: [TimelineClip]
    let captions: [CaptionCue]
    let media: [MediaAsset]
    let fps: FrameRatePreset
    let clipID: UUID?
    let captionID: UUID?
    let busy: Bool

    @MainActor init(_ store: EditorStore) {
        projectRevision = store.projectRevision
        clips = store.project.clips
        captions = store.project.captions
        media = store.project.mediaPool
        fps = store.project.fps
        clipID = store.selectedClipId
        captionID = store.selectedCaptionId
        busy = store.busy
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.projectRevision == rhs.projectRevision && lhs.clipID == rhs.clipID
            && lhs.captionID == rhs.captionID && lhs.busy == rhs.busy
    }
}

private struct TimelineLanes: View, Equatable {
    static let order: [TrackKind] = [.videoOverlay, .videoMain, .audioVoice, .audioMusic]
    /// Above this many visible items in one lane, each clip is only a few points wide.
    /// Render the lane in a single Canvas instead of thousands of SwiftUI views.
    static let denseThreshold = 120
    let store: EditorStore
    let state: TimelineLaneState
    let viewport: TimelineViewport
    let unit: CGFloat
    let width: CGFloat
    @AppStorage("timelineThumbnails") private var thumbnails = true
    @AppStorage("timelineWaveforms") private var waveforms = true

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.store === rhs.store && lhs.state == rhs.state && lhs.viewport == rhs.viewport
            && lhs.unit == rhs.unit && lhs.width == rhs.width
    }

    var body: some View {
        let bounds = ClipProject.startBounds(of: state.clips)
        VStack(spacing: 0) {
            CaptionLane(store: store, state: state, viewport: viewport, height: unit * 0.78)
                .frame(width: width, height: unit * 0.78)
            ForEach(Self.order, id: \.self) { lane in
                let height = Self.laneHeight(lane, unit: unit)
                let starts = bounds[lane]
                let visible = state.clips.filter { $0.track == lane && viewport.visible($0.timelineStart, $0.timelineEnd) }
                ZStack(alignment: .leading) {
                    LaneFloor()
                    if visible.count > Self.denseThreshold {
                        DenseClipLane(store: store, lane: lane, clips: visible, viewport: viewport,
                                      height: max(12, height - 6), selectedID: state.clipID)
                    } else {
                        ForEach(visible) { clip in
                            ClipBlock(store: store, clip: clip, viewport: viewport, height: max(12, height - 6),
                                      thumbnails: thumbnails, waveforms: waveforms, selected: state.clipID == clip.id,
                                      asset: store.media(for: clip.mediaId), busy: state.busy, fps: state.fps,
                                      canMoveEarlier: starts.map { clip.timelineStart > $0.lowerBound } ?? false,
                                      canMoveLater: starts.map { clip.timelineStart < $0.upperBound } ?? false)
                        }
                    }
                }
                .frame(width: width, height: height)
            }
        }
    }

    static func laneHeight(_ lane: TrackKind, unit: CGFloat) -> CGFloat {
        switch lane {
        case .videoMain: return unit * 1.55
        case .videoOverlay: return unit * 1.12
        case .audioVoice, .audioMusic: return unit
        }
    }
}

private struct SelectionOutline: View {
    let selected: Bool
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 5)
        if selected {
            shape.strokeBorder(.white, lineWidth: contrast == .increased ? 4 : 3)
            shape.strokeBorder(.black, lineWidth: 1)
        } else {
            shape.strokeBorder(Color.primary.opacity(contrast == .increased ? 0.8 : 0.24), lineWidth: 0.75)
        }
    }
}

private struct ClipBlock: View {
    // Actions read the live playhead and snapping preferences at gesture time.
    let store: EditorStore
    let clip: TimelineClip
    let viewport: TimelineViewport
    let height: CGFloat
    let thumbnails: Bool
    let waveforms: Bool
    let selected: Bool
    let asset: MediaAsset?
    let busy: Bool
    let fps: FrameRatePreset
    let canMoveEarlier: Bool
    let canMoveLater: Bool
    @State private var draft: TimelineClip?

    var body: some View {
        let current = draft ?? clip
        let width = viewport.length(current.timelineStart, current.timelineEnd)
        ZStack {
            clipContents(current, width: width)
                .frame(width: width, height: height, alignment: .leading)
                .background(clip.track.color)
                .contentShape(Rectangle())
                .gesture(moveGesture)
                .onTapGesture(coordinateSpace: .named("timeline")) { p in
                    store.pause()
                    store.focus(clip, at: min(clip.timelineEnd, max(clip.timelineStart, store.project.frame(p.x / viewport.zoom))))
                }
            if selected && width > 42 {
                HStack(spacing: 0) {
                    if current.timelineStart >= viewport.lower { handle(.start) }
                    Spacer(minLength: 1)
                    if current.timelineEnd <= viewport.upper { handle(.end) }
                }
            }
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: 5))
        .overlay(SelectionOutline(selected: selected))
        .opacity(draft == nil ? 1 : 0.86)
        .offset(x: viewport.x(current.timelineStart))
        .help("\(clip.name) · \(clip.timelineDuration.durationText)\nDrag to move. Select and drag an edge to trim.")
        .contextMenu { clipMenu }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(clip.accessibilityDescription(clock: { TimecodeFormatter.format($0, fps: fps.rawValue) }))
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { store.focus(clip, at: clip.timelineStart) }
    }

    @ViewBuilder
    private func clipContents(_ current: TimelineClip, width: CGFloat) -> some View {
        if width > 16 {
            let isVideo = clip.track.isVideo
            ZStack(alignment: .leading) {
                if waveforms, let asset, asset.hasAudio, !clip.muted {
                    Waveform(asset: asset, directory: store.mediaDir, clip: current, viewport: viewport)
                        .frame(height: max(8, height - 4))
                        .opacity(isVideo ? 0.42 : 1.0)
                }
                HStack(spacing: 0) {
                    if thumbnails, isVideo, let asset, width > 125, height >= 27 {
                        Thumbnail(asset: asset, directory: store.mediaDir, time: clip.sourceStart)
                            .frame(width: min(width * 0.32, height * 1.65, 100), height: height)
                            .clipped()
                    }
                    HStack(spacing: 4) {
                        if clip.muted, asset?.hasAudio == true {
                            Image(systemName: "speaker.slash.fill").font(.caption2)
                        }
                        if clip.endTransform != nil, width > 190 {
                            Image(systemName: "diamond.fill").font(.caption2).imageScale(.small)
                                .accessibilityLabel("Animated")
                        }
                        Text(current.name).font(.callout.weight(.semibold)).lineLimit(1)
                        if width > 225 && current.speed != 1 {
                            Text(current.speed.formatted(.number.precision(.fractionLength(0...2))) + "×").font(.caption.bold())
                        }
                    }
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(clip.track.color, in: RoundedRectangle(cornerRadius: 4))
                    .padding(.leading, selected ? 8 : 3)
                    Spacer(minLength: 0)
                    if width > 210 {
                        Text(current.timelineDuration.durationText).font(.caption.monospacedDigit()).fixedSize()
                            .padding(.horizontal, 5).padding(.vertical, 2)
                            .background(clip.track.color, in: RoundedRectangle(cornerRadius: 4))
                            .padding(.trailing, selected ? 10 : 3)
                    }
                }.foregroundStyle(.white)
            }
        }
    }

    private var moveGesture: some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .named("timeline"))
            .onChanged { value in
                if draft == nil { store.pause(); store.focus(clip) }
                let time = clip.timelineStart + value.translation.width / viewport.zoom
                let snapped = snap(time)
                var copy = clip
                copy.timelineStart = store.project.freeStart(for: copy, near: snapped)
                draft = copy
            }
            .onEnded { _ in
                if let draft {
                    store.edit("Move Clip") { $0.move(clip.id, to: draft.timelineStart) }
                }
                draft = nil
            }
    }

    private func snap(_ time: Double) -> Double {
        store.snapping ? store.project.snap(time, threshold: 7 / viewport.zoom, excluding: clip.id, playhead: store.playhead)
                       : store.project.frame(time)
    }

    private func handle(_ edge: TrimEdge) -> some View {
        Rectangle()
            .fill(Color.white)
            .frame(width: 9)
            .overlay(Capsule().fill(.black.opacity(0.8)).frame(width: 1.5, height: min(15, height / 2)))
            .contentShape(Rectangle())
            .help(edge == .start ? "Trim start" : "Trim end")
            .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .named("timeline"))
                .onChanged { value in
                    if draft == nil { store.pause() }
                    let origin = edge == .start ? clip.timelineStart : clip.timelineEnd
                    var project = store.project
                    project.trim(clip.id, edge: edge, to: snap(origin + value.translation.width / viewport.zoom))
                    draft = project.clips.first { $0.id == clip.id }
                }
                .onEnded { _ in
                    if let draft {
                        let time = edge == .start ? draft.timelineStart : draft.timelineEnd
                        store.edit("Trim Clip") { $0.trim(clip.id, edge: edge, to: time) }
                    }
                    draft = nil
                })
    }

    @ViewBuilder private var clipMenu: some View {
        Button("Show in Inspector") { store.focus(clip); store.showInspector = true }
        Button("Move Earlier") { store.focus(clip); store.reorderSelected(forward: false) }
            .disabled(!canMoveEarlier)
        Button("Move Later") { store.focus(clip); store.reorderSelected(forward: true) }
            .disabled(!canMoveLater)
        Button("Duplicate") { store.selectClip(clip.id); store.duplicateSelectedClip() }
        if let asset, asset.hasAudio {
            if clip.track.isVideo {
                Button("Detach Audio") { store.focus(clip); store.detachAudio() }.disabled(clip.muted)
            }
            Button(clip.muted ? "Unmute" : "Mute") { store.selectClip(clip.id); store.selectedClip?.muted.toggle() }
            Button("Find Silence…") { store.selectClip(clip.id); store.sheet = .silence }.disabled(busy)
            Button("Transcribe…") { store.selectClip(clip.id); store.sheet = .transcribe }.disabled(busy)
        }
        Divider()
        Button("Delete", role: .destructive) { store.selectClip(clip.id); store.deleteSelectedClip(ripple: false) }
        Button("Ripple Delete", role: .destructive) { store.selectClip(clip.id); store.deleteSelectedClip() }
    }
}

private struct Waveform: View {
    let asset: MediaAsset
    let directory: URL
    let clip: TimelineClip
    let viewport: TimelineViewport
    @State private var peaks: [Float] = []

    var body: some View {
        Canvas { context, size in
            guard !peaks.isEmpty, size.width > 1, asset.duration > 0 else { return }
            let start = max(clip.timelineStart, viewport.lower)
            let end = min(clip.timelineEnd, viewport.upper)
            var path = Path()
            for x in stride(from: 0.0, to: size.width, by: 2.5) {
                let t = start + (end - start) * x / size.width
                let source = clip.sourceStart + (t - clip.timelineStart) * clip.speed
                let index = min(peaks.count - 1, max(0, Int(Double(peaks.count) * source / asset.duration)))
                let local = t - clip.timelineStart
                let gainIn = clip.fadeIn > 0 ? min(1, local / min(clip.fadeIn, clip.timelineDuration * 0.5)) : 1
                let gainOut = clip.fadeOut > 0 ? min(1, (clip.timelineDuration - local) / min(clip.fadeOut, clip.timelineDuration * 0.5)) : 1
                let volume = sqrt(max(0, Double(peaks[index]) * gainIn * gainOut)) * clip.volume
                let h = max(1, size.height * min(1, volume * 2.1))
                path.addRect(CGRect(x: x, y: (size.height - h) / 2, width: 1.5, height: h))
            }
            context.fill(path, with: .color(.white.opacity(0.72)))
        }
        .task(id: asset.relativePath) {
            guard let url = ProjectLocation.mediaURL(asset.relativePath, in: directory) else { return }
            peaks = (try? await MediaPreviews.shared.waveform(for: asset, url: url)) ?? []
        }
        .accessibilityHidden(true)
    }
}

private struct DenseClipLane: View {
    let store: EditorStore
    let lane: TrackKind
    let clips: [TimelineClip]
    let viewport: TimelineViewport
    let height: CGFloat
    let selectedID: UUID?
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        Canvas { context, size in
            let fill = lane.color
            let border = Color.primary.opacity(contrast == .increased ? 0.7 : 0.24)
            var selectedRect: CGRect?
            for clip in clips {
                let x = viewport.x(clip.timelineStart) - viewport.left
                let w = viewport.length(clip.timelineStart, clip.timelineEnd)
                guard x + w >= 0, x <= size.width else { continue }
                let rect = CGRect(x: x, y: 0, width: w, height: size.height)
                if clip.id == selectedID {
                    selectedRect = rect
                }
                context.fill(Path(rect), with: .color(fill))
                if w >= 3 {
                    context.fill(Path(CGRect(x: x, y: 0, width: 0.75, height: size.height)), with: .color(border))
                }
            }
            if let rect = selectedRect {
                let shape = Path(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), cornerRadius: 3)
                context.stroke(shape, with: .color(.white), lineWidth: contrast == .increased ? 3 : 2)
                context.stroke(shape, with: .color(.black), lineWidth: 0.75)
            }
        }
        .frame(width: viewport.width, height: height)
        .offset(x: viewport.left)
        .contentShape(Rectangle())
        .onTapGesture(coordinateSpace: .named("timeline")) { p in
            let t = p.x / viewport.zoom
            store.pause()
            if let hit = clips.first(where: { t >= $0.timelineStart && t <= $0.timelineEnd }) {
                store.focus(hit, at: min(hit.timelineEnd, max(hit.timelineStart, store.project.frame(t))))
            } else {
                store.selectClip(nil)
                store.seek(to: store.project.frame(t))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(lane.title) track, \(clips.count) clips visible. Zoom in to edit individual clips.")
    }
}

private struct CaptionLane: View {
    let store: EditorStore
    let state: TimelineLaneState
    let viewport: TimelineViewport
    let height: CGFloat
    @State private var moving: (id: UUID, time: Double)?

    var body: some View {
        let visible = state.captions.filter { viewport.visible($0.startTime, $0.endTime) }
        ZStack(alignment: .leading) {
            LaneFloor()
            if visible.count > TimelineLanes.denseThreshold {
                Canvas { context, size in
                    let fill = Color(red: 0.91, green: 0.78, blue: 0.57)
                    for cue in visible {
                        let x = viewport.x(cue.startTime) - viewport.left
                        let w = viewport.length(cue.startTime, cue.endTime)
                        guard x + w >= 0, x <= size.width else { continue }
                        let rect = CGRect(x: x, y: 0, width: w, height: size.height)
                        context.fill(Path(rect), with: .color(fill))
                        if cue.id == state.captionID {
                            context.stroke(Path(rect.insetBy(dx: 0.5, dy: 0.5)), with: .color(.white), lineWidth: 2)
                        }
                    }
                }
                .frame(width: viewport.width, height: max(12, height - 5))
                .offset(x: viewport.left)
                .contentShape(Rectangle())
                .onTapGesture(coordinateSpace: .named("timeline")) { p in
                    let t = p.x / viewport.zoom
                    if let hit = visible.first(where: { t >= $0.startTime && t <= $0.endTime }) {
                        store.focus(hit)
                    } else {
                        store.pause()
                        store.seek(to: store.project.frame(t))
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Captions track, \(visible.count) captions visible. Zoom in to edit individual captions.")
            } else {
                ForEach(visible) { cue in
                    let selected = state.captionID == cue.id
                    let start = moving?.id == cue.id ? moving?.time ?? cue.startTime : cue.startTime
                    let width = viewport.length(start, start + cue.duration)
                    Text(cue.text)
                        .lineLimit(1).font(.callout.weight(.medium))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 6)
                        .frame(width: width, height: max(12, height - 5), alignment: .leading)
                        .background(Color(red: 0.91, green: 0.78, blue: 0.57))
                        .clipShape(RoundedRectangle(cornerRadius: 5))
                        .overlay(SelectionOutline(selected: selected))
                        .offset(x: viewport.x(start))
                        .onTapGesture { store.focus(cue) }
                        .gesture(DragGesture(minimumDistance: 4, coordinateSpace: .named("timeline"))
                            .onChanged { value in
                                let time = cue.startTime + value.translation.width / viewport.zoom
                                let snap = store.snapping ? store.project.snap(time, threshold: 7 / viewport.zoom,
                                                                                 excluding: cue.id, playhead: store.playhead)
                                                          : store.project.frame(time)
                                moving = (cue.id, max(0, snap))
                            }
                            .onEnded { _ in
                                if let moving {
                                    var copy = cue
                                    copy.startTime = moving.time
                                    copy.endTime = moving.time + cue.duration
                                    copy.linkedClipID = nil
                                    store.selectCaption(cue.id)
                                    store.selectedCaption = copy
                                }
                                moving = nil
                            })
                        .help(cue.text)
                        .contextMenu { Button("Delete Caption", role: .destructive) { store.deleteCaption(cue) } }
                        .accessibilityLabel("Caption, \(store.clock(cue.startTime)), \(cue.duration.durationText), \(cue.text)")
                        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
                        .accessibilityAction { store.focus(cue) }
                }
            }
        }
    }
}

extension TimelineClip {
    /// What VoiceOver reads for a clip: lane, name, start, length, and any state that is otherwise shown only by color or symbol.
    func accessibilityDescription(clock: (Double) -> String) -> String {
        var parts = [track.title, name, clock(timelineStart), timelineDuration.durationText]
        if speed != 1 { parts.append("\(speed.formatted(.number.precision(.fractionLength(0...2))))× speed") }
        if muted { parts.append("muted") }
        if endTransform != nil { parts.append("animated") }
        return parts.joined(separator: ", ")
    }
}
