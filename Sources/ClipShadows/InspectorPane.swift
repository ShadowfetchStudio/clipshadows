import SwiftUI

struct InspectorPane: View {
    @EnvironmentObject private var store: EditorStore
    @State private var editingEnd = false

    var body: some View {
        VStack(spacing: 0) {
            switch store.page {
            case .edit:
                if let clip = store.selectedClip {
                    PaneTitle(clip.name) {
                        TrackBadge(code: clip.track.code, color: clip.track.color)
                    }
                    Divider()
                    ScrollView { clipControls(clip).id(clip.id) }.onChange(of: clip.id) { _, _ in editingEnd = false }
                } else {
                    projectControls
                }
            case .color:
                colorControls
            case .captions:
                captionControls
            }
        }
    }

    private var projectControls: some View {
        VStack(spacing: 0) {
            PaneTitle("Project")
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(store.project.name).font(.title3.weight(.semibold)).lineLimit(2).textSelection(.enabled)
                    LabeledContent("Canvas", value: store.project.canvas.dimensions)
                    LabeledContent("Frame rate", value: store.project.fps.label)
                    LabeledContent("Duration", value: store.clock(store.project.totalDuration))
                    LabeledContent("Clips", value: "\(store.project.clips.count)")
                    LabeledContent("Captions", value: "\(store.project.captions.count)")
                    Divider()
                    Button("Project Settings…") { store.sheet = .details }
                    if !store.project.clips.isEmpty {
                        Text("Select a clip in the timeline to adjust its picture, speed or sound.")
                            .foregroundStyle(.secondary).font(.callout).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .monospacedDigit().padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func clipControls(_ clip: TimelineClip) -> some View {
        let binding = Binding<TimelineClip>(
            get: { store.selectedClip?.id == clip.id ? store.selectedClip ?? clip : clip },
            set: { store.selectedClip = $0 }
        )
        let motion = Binding<ClipTransform>(get: {
            let value = binding.wrappedValue
            return editingEnd ? value.endTransform ?? value.transform : value.transform
        }, set: { transform in
            var value = binding.wrappedValue
            if editingEnd && value.endTransform != nil { value.endTransform = transform }
            else { value.transform = transform }
            binding.wrappedValue = value
        })
        let media = store.media(for: clip.mediaId)
        return VStack(spacing: 0) {
            InspectorSection("Timing", symbol: "clock") {
                HStack {
                    Text(clip.timelineDuration.durationText).monospacedDigit().foregroundStyle(.secondary)
                    Spacer()
                    Button("Trim Start") { store.trimToPlayhead(.start) }.help("Trim start to playhead (⌥[)")
                    Button("Trim End") { store.trimToPlayhead(.end) }.help("Trim end to playhead (⌥])")
                }
                .disabled(store.playhead <= clip.timelineStart || store.playhead >= clip.timelineEnd)
                if media?.kind == .image {
                    let duration = Binding<Double>(get: { clip.timelineDuration }, set: { store.setPhotoDuration(clip.id, seconds: $0) })
                    HStack {
                        Text("Duration")
                        Spacer()
                        TextField("Photo duration", value: duration, format: .number.precision(.fractionLength(0...3)))
                            .labelsHidden().monospacedDigit().multilineTextAlignment(.trailing)
                            .frame(width: 68)
                        Text("s").foregroundStyle(.secondary)
                        Stepper("Photo duration in frames", value: duration,
                                in: store.project.frameDuration...ClipProject.maximumDuration, step: store.project.frameDuration)
                            .labelsHidden().fixedSize()
                    }
                    .help("Enter seconds or step by one frame. Later clips on this track move with the change.")
                } else {
                    Adjustment("Speed", value: binding.speed, range: 0.25...4, reset: 1, format: .number("%.2f×"), step: 0.05)
                }
                if clip.track.isVideo {
                    InspectorRow("Transition") {
                        Picker("Transition", selection: binding.transitionIn) {
                            ForEach(ClipTransition.allCases) { transition in
                                Text(transition == .fadeToBlack ? "Fade In" : transition.rawValue).tag(transition)
                            }
                        }
                    }
                    if clip.transitionIn != .cut {
                        Adjustment("Length", value: binding.transitionDuration, range: 0.1...2, reset: 0.35, format: .number("%.2f s"))
                    }
                }
            }
            if clip.track.isVideo {
                InspectorSection("Transform", symbol: "crop", reset: { motion.wrappedValue = ClipTransform() }) {
                    Toggle("Animate", isOn: Binding(get: { clip.endTransform != nil }, set: { enabled in
                        var value = clip
                        value.endTransform = enabled ? clip.transform : nil
                        if enabled { value.endTransform?.scale = min(3, clip.transform.scale * 1.12) }
                        store.edit("Toggle Motion") { $0.updateClip(value) }
                        editingEnd = enabled
                        store.pause()
                        store.seek(to: enabled ? max(clip.timelineStart, clip.timelineEnd - store.project.frameDuration) : clip.timelineStart)
                    })).help("Interpolate the transform between the first and last frames")
                    if clip.endTransform != nil {
                        InspectorRow("Keyframe") {
                            Picker("Keyframe", selection: $editingEnd) {
                                Text("Start").tag(false)
                                Text("End").tag(true)
                            }.pickerStyle(.segmented).fixedSize()
                        }
                        .onChange(of: editingEnd) { _, end in
                            store.pause()
                            store.seek(to: end ? max(clip.timelineStart, clip.timelineEnd - store.project.frameDuration) : clip.timelineStart)
                        }
                    }
                    InspectorRow("Framing") {
                        Picker("Framing", selection: Binding(get: { binding.wrappedValue.transform.fillMode }, set: { value in
                            var copy = binding.wrappedValue
                            copy.transform.fillMode = value
                            copy.endTransform?.fillMode = value
                            binding.wrappedValue = copy
                        })) {
                            Text("Fill").tag(FillMode.aspectFill)
                            Text("Fit").tag(FillMode.aspectFit)
                        }.pickerStyle(.segmented).fixedSize()
                    }
                    Adjustment("Scale", value: motion.scale, range: 0.1...3, reset: 1, format: .percent)
                    Adjustment("Position X", value: motion.panX, range: -1...1, reset: 0, format: .signedPercent)
                    Adjustment("Position Y", value: motion.panY, range: -1...1, reset: 0, format: .signedPercent)
                    Adjustment("Rotation", value: motion.rotationDegrees, range: -180...180, reset: 0, format: .degrees, step: 1)
                    Adjustment("Opacity", value: motion.opacity, range: 0...1, reset: 1, format: .percent)
                    if clip.track == .videoOverlay {
                        HStack {
                            Text("Corner")
                            Spacer()
                            ForEach([0, 1, 2, 3], id: \.self) { corner in
                                IconButton(["Top left", "Top right", "Bottom left", "Bottom right"][corner],
                                           ["arrow.up.left", "arrow.up.right", "arrow.down.left", "arrow.down.right"][corner], size: 11) {
                                    let inset = max(0, 0.93 - motion.wrappedValue.scale)
                                    var value = motion.wrappedValue
                                    value.panX = corner.isMultiple(of: 2) ? -inset : inset
                                    value.panY = corner < 2 ? inset : -inset
                                    motion.wrappedValue = value
                                }
                            }
                        }
                    }
                }
            }
            if media?.hasAudio == true {
                InspectorSection("Audio", symbol: "waveform", reset: {
                    var copy = clip
                    copy.volume = 1; copy.muted = false; copy.fadeIn = 0; copy.fadeOut = 0
                    store.selectedClip = copy
                }) {
                    HStack {
                        Toggle("Mute", isOn: binding.muted)
                        Spacer()
                        if clip.track.isVideo {
                            Button("Detach Audio") { store.detachAudio() }.disabled(!store.canDetachAudio)
                        }
                    }
                    Group {
                        Adjustment("Volume", value: binding.volume, range: 0...1, reset: 1, format: .percent)
                        Adjustment("Fade in", value: binding.fadeIn, range: 0...3, reset: 0, format: .number("%.2f s"))
                        Adjustment("Fade out", value: binding.fadeOut, range: 0...3, reset: 0, format: .number("%.2f s"))
                    }.disabled(clip.muted)
                    HStack {
                        Button("Find Silence…") { store.sheet = .silence }
                        Button("Transcribe…") { store.sheet = .transcribe }
                    }.disabled(store.busy)
                }
            }
        }.controlSize(.small)
    }

    private var colorControls: some View {
        let master = store.gradeMaster || store.selectedClip?.track.isVideo != true
        let grade = Binding<ColorGrade>(
            get: { master ? store.project.masterGrade : store.selectedClip?.grade ?? .init() },
            set: { value in
                if master {
                    let key = value.sliderKeyFrom(store.project.masterGrade, group: "master")
                    store.edit("Adjust Timeline Color", merge: key) { $0.masterGrade = value }
                } else { store.selectedClip?.grade = value }
            })
        return VStack(spacing: 0) {
            PaneTitle("Color") {
                IconButton("Reset color", "arrow.counterclockwise", size: 12) { grade.wrappedValue = ColorGrade() }
            }
            Divider()
            ScrollView {
                VStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 12) {
                        Picker("Adjust", selection: Binding(get: { master }, set: { store.gradeMaster = $0 })) {
                            Text("Clip").tag(false)
                            Text("Timeline").tag(true)
                        }.pickerStyle(.segmented).labelsHidden().disabled(store.selectedClip?.track.isVideo != true)
                        Toggle("Bypass adjustments", isOn: grade.bypass)
                    }.padding(14)
                    Divider()
                    InspectorSection("Light", symbol: "sun.max") {
                        Adjustment("Exposure", value: grade.exposure, range: -2...2, reset: 0, format: .number("%+.2f"))
                        Adjustment("Contrast", value: grade.contrast, range: 0.5...1.6, reset: 1)
                        Adjustment("Highlights", value: grade.highlights, range: 0.5...1.2, reset: 1)
                        Adjustment("Shadows", value: grade.shadows, range: -0.3...0.3, reset: 0)
                    }
                    InspectorSection("Color", symbol: "paintpalette") {
                        Adjustment("Warmth", value: grade.temperature, range: 3500...9500, reset: 6500, format: .number("%.0f K"), step: 50)
                        Adjustment("Tint", value: grade.tint, range: -50...50, reset: 0, format: .number("%+.0f"), step: 1)
                        Adjustment("Saturation", value: grade.saturation, range: 0...2, reset: 1)
                        Adjustment("Vibrance", value: grade.vibrance, range: -0.5...1, reset: 0)
                    }
                    InspectorSection("Detail", symbol: "circle.lefthalf.filled") {
                        Adjustment("Sharpness", value: grade.sharpness, range: 0...1.5, reset: 0)
                        Adjustment("Vignette", value: grade.vignette, range: 0...1, reset: 0)
                    }
                }.controlSize(.small)
            }
        }
    }

    @ViewBuilder
    private var captionControls: some View {
        PaneTitle("Caption") {
            IconButton("Add caption (⌘T)", "plus") { store.insertCaption() }
        }
        Divider()
        if let cue = store.selectedCaption {
            let binding = Binding<CaptionCue>(
                get: { store.selectedCaption?.id == cue.id ? store.selectedCaption ?? cue : cue },
                set: { store.selectedCaption = $0 }
            )
            ScrollView {
                VStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 10) {
                        TextEditor(text: binding.text).font(.body)
                            .frame(height: 74).padding(5)
                            .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 7))
                            .overlay(RoundedRectangle(cornerRadius: 7).stroke(.quaternary))
                            .accessibilityLabel("Caption text")
                        HStack {
                            Text("In").accessibilityHidden(true)
                            TextField("Start", value: binding.startTime, format: .number.precision(.fractionLength(3)))
                                .accessibilityLabel("Caption start time in seconds")
                                .help("Start time in seconds")
                            Text("Out").accessibilityHidden(true)
                            TextField("End", value: binding.endTime, format: .number.precision(.fractionLength(3)))
                                .accessibilityLabel("Caption end time in seconds")
                                .help("End time in seconds")
                        }.monospacedDigit().controlSize(.small)
                        if cue.linkedClipID != nil {
                            HStack {
                                Label("Follows clip", systemImage: "link").foregroundStyle(.secondary)
                                Spacer()
                                Button("Detach") { binding.linkedClipID.wrappedValue = nil }.controlSize(.small)
                            }.font(.callout)
                        }
                    }.padding(14)
                    Divider()
                    InspectorSection("Appearance", symbol: "textformat") {
                        InspectorRow("Style") {
                            Picker("Style", selection: binding.style) {
                                ForEach(CaptionStyle.allCases) { style in Text(style.title).tag(style) }
                            }
                        }
                        Toggle("Uppercase", isOn: binding.isUppercased)
                        Adjustment("Size", value: binding.fontSize, range: 24...96, reset: 54, format: .number("%.0f pt"), step: 1)
                        Adjustment("Position", value: binding.yPosition, range: 0.1...0.9, reset: 0.78, format: .percent)
                        Button("Apply Style to All") { store.applyStyleToAllCaptions(cue.style) }
                            .disabled(store.project.captions.count < 2)
                    }.controlSize(.small)
                    Button("Delete Caption", role: .destructive) { store.deleteCaption(cue) }.padding(14)
                }
            }.id(cue.id)
        } else {
            LibraryPlaceholder(symbol: "text.bubble", title: "Select a caption",
                               detail: "Choose a line in the transcript or add text at the playhead.")
            Button("Add Caption") { store.insertCaption() }.padding(.bottom, 18)
        }
    }
}

/// A titled menu or segmented control in the same label column as the slider rows.
/// The picker keeps its own title for VoiceOver.
struct InspectorRow<Control: View>: View {
    let title: String
    @ViewBuilder let control: Control

    init(_ title: String, @ViewBuilder control: () -> Control) {
        self.title = title; self.control = control()
    }

    var body: some View {
        HStack(spacing: 7) {
            Text(title).frame(width: 66, alignment: .leading).accessibilityHidden(true)
            control.labelsHidden().frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.callout)
    }
}

struct InspectorSection<Content: View>: View {
    let title: String
    let symbol: String
    var reset: (() -> Void)?
    @ViewBuilder let content: Content
    @State private var expanded = true

    init(_ title: String, symbol: String, reset: (() -> Void)? = nil, @ViewBuilder content: () -> Content) {
        self.title = title; self.symbol = symbol; self.reset = reset; self.content = content()
    }

    var body: some View {
        // Leading alignment keeps toggles and menus on the same edge as the slider rows.
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Button { expanded.toggle() } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.secondary)
                            .rotationEffect(.degrees(expanded ? 90 : 0))
                        Label(title, systemImage: symbol).font(.callout.weight(.semibold))
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityValue(expanded ? "Expanded" : "Collapsed")
                Spacer()
                if let reset { IconButton("Reset \(title)", "arrow.counterclockwise", size: 11, action: reset) }
            }
            if expanded { content }
        }.padding(.horizontal, 14).padding(.vertical, 11)
        Divider()
    }
}

enum AdjustmentFormat {
    case number(String), percent, signedPercent, degrees

    func label(_ value: Double, locale: Locale = .current) -> String {
        guard value.isFinite else { return "–" }
        switch self {
        case .number(let format):
            return String(format: format, locale: locale, value == 0 ? 0 : value)
        case .percent, .signedPercent:
            let rounded = (value * 10_000).rounded() / 10_000
            let style = FloatingPointFormatStyle<Double>.Percent(locale: locale)
                .precision(.fractionLength(0...2))
            if case .signedPercent = self, rounded != 0 {
                return rounded.formatted(style.sign(strategy: .always()))
            }
            return (rounded == 0 ? 0 : rounded).formatted(style)
        case .degrees:
            let rounded = (value * 100).rounded() / 100
            let style = FloatingPointFormatStyle<Double>(locale: locale).precision(.fractionLength(0...2))
            return (rounded == 0 ? 0 : rounded).formatted(style) + "°"
        }
    }
}

struct Adjustment: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let reset: Double
    var format: AdjustmentFormat
    var step: Double = 0.01

    init(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, reset: Double,
         format: AdjustmentFormat = .number("%.2f"), step: Double = 0.01) {
        self.title = title
        self._value = value
        self.range = range
        self.reset = reset
        self.format = format
        self.step = step
    }

    private var displayed: String { format.label(value) }

    var body: some View {
        HStack(spacing: 7) {
            Text(title).frame(width: 66, alignment: .leading).accessibilityHidden(true)
            Slider(value: Binding(get: { value }, set: { updated in
                let rounded = (updated / step).rounded() * step
                value = max(range.lowerBound, min(range.upperBound, rounded))
            }), in: range)
                .accessibilityLabel(title)
                .accessibilityValue(displayed)
            Button { value = reset } label: {
                Text(displayed).font(.callout.monospacedDigit())
                    .foregroundStyle(value == reset ? Color.secondary : Color.primary)
                    .lineLimit(1).minimumScaleFactor(0.85)
                    .frame(width: 60, height: 22, alignment: .trailing)
                    .contentShape(Rectangle())
            }.buttonStyle(.plain).help("Reset \(title.lowercased())")
                .accessibilityLabel("Reset \(title.lowercased())")
                .accessibilityValue(displayed)
        }
        .font(.callout)
    }
}
