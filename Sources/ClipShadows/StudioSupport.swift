import AppKit
import SwiftUI

enum EditorSheet: Hashable, Identifiable {
    case projects, create, details, export, transcribe, silence, shortcuts
    case moments, nameMarker(MarkerDraft)
    var id: Self { self }
}

extension CanvasPreset {
    var dimensions: String { "\(Int(size.width)) × \(Int(size.height))" }
    var symbol: String {
        if aspectRatio > 1 { return "rectangle" }
        if aspectRatio == 1 { return "square" }
        return "rectangle.portrait"
    }
    var title: String {
        switch self {
        case .uhd4K16x9: "4K Landscape"
        case .vertical4K9x16: "4K Vertical"
        case .hd1080p16x9: "HD Landscape"
        case .socialVertical9x16: "HD Vertical"
        case .portrait4x5: "Portrait 4∶5"
        case .square1x1: "Square"
        }
    }
}

extension ExportCodecPreset {
    var title: String {
        switch self {
        case .hevc: "HEVC"
        case .h264: "H.264"
        case .proRes422HQ: "Apple ProRes 422 HQ"
        }
    }
}

extension CaptionStyle {
    var title: String { self == .viralPop ? "Bold Yellow" : rawValue }
}

extension ColorLookPreset {
    var title: String {
        switch self {
        case .neutral: "Original"
        case .kodakWarm: "Warm Film"
        case .shadowfetchCinema: "Cinema"
        case .viralSocial: "Vivid"
        case .crispStudio: "Studio"
        case .filmNoir: "Noir"
        case .moodyMatte: "Matte"
        }
    }
}

extension TrackKind {
    var code: String {
        switch self {
        case .videoMain: "V1"
        case .videoOverlay: "V2"
        case .audioVoice: "A1"
        case .audioMusic: "A2"
        }
    }
    var title: String {
        switch self {
        case .videoMain: "Video"
        case .videoOverlay: "Overlay"
        case .audioVoice: "Voice"
        case .audioMusic: "Music"
        }
    }
    var symbol: String {
        switch self {
        case .videoMain: "film"
        case .videoOverlay: "pip"
        case .audioVoice: "mic"
        case .audioMusic: "music.note"
        }
    }
    var color: Color {
        switch self {
        case .videoMain: Color(red: 0.18, green: 0.34, blue: 0.56)
        case .videoOverlay: Color(red: 0.11, green: 0.39, blue: 0.43)
        case .audioVoice: Color(red: 0.12, green: 0.38, blue: 0.29)
        case .audioMusic: Color(red: 0.35, green: 0.28, blue: 0.52)
        }
    }
}

extension MediaAsset {
    var detail: String {
        switch kind {
        case .audio: return "Audio · \(duration.durationText)"
        case .image: return "\(width) × \(height)"
        case .video: return "\(width) × \(height) · \(duration.durationText)"
        }
    }
}

extension Double {
    var durationText: String { durationText(in: .current) }

    func durationText(in locale: Locale) -> String {
        guard isFinite, self >= 0, self < 1e9 else { return "–" }
        // Round the entire time first so the seconds can never read 60.
        let milliseconds = Int((self * 1_000).rounded())
        if self > 0 && milliseconds == 0 { return "<1 ms" }
        let seconds = milliseconds / 1_000
        var fraction = String(format: "%03d", milliseconds % 1_000)
        while fraction.last == "0" { fraction.removeLast() }
        let separator = locale.decimalSeparator ?? "."
        if seconds < 60 {
            return "\(seconds)\(separator)\(fraction.isEmpty ? "0" : fraction) s"
        }
        let clock = seconds < 3_600
            ? String(format: "%d:%02d", seconds / 60, seconds % 60)
            : String(format: "%d:%02d:%02d", seconds / 3_600, (seconds / 60) % 60, seconds % 60)
        return fraction.isEmpty ? clock : clock + separator + fraction
    }
}

extension EditorStore {
    var hasTimeline: Bool { project.totalDuration > 0 }
    var splitTarget: TimelineClip? {
        page == .captions ? nil : project.splitTarget(at: playhead, selected: selectedClipId)
    }
    var canSplit: Bool { splitTarget != nil }
    var canCloseGaps: Bool { page != .captions && !project.clips.isEmpty }
    var hasSelection: Bool { selectedClip != nil || selectedCaption != nil }

    func clock(_ time: Double) -> String {
        TimecodeFormatter.format(time, fps: project.fps.rawValue)
    }

    func showPage(_ tab: StudioPage) {
        page = tab
        showInspector = true
        if tab == .captions {
            showLibrary = true
            if selectedCaptionId == nil, let cue = project.captions.first(where: {
                $0.startTime <= playhead && $0.endTime > playhead
            }) { selectedCaptionId = cue.id }
        } else {
            selectedCaptionId = nil
        }
        if tab == .color {
            showLibrary = true
            let time = playhead < project.totalDuration ? playhead : max(0, playhead - project.frameDuration / 2)
            let active = project.clips.filter { $0.track.isVideo && $0.timelineStart <= time && time < $0.timelineEnd }
            if !active.contains(where: { $0.id == selectedClipId }) {
                selectClip((active.first { $0.track == .videoMain } ?? active.first)?.id)
            }
            gradeMaster = selectedClip == nil
        }
    }

    func focus(_ clip: TimelineClip, at time: Double? = nil) {
        selectClip(clip.id)
        if !clip.track.isVideo { page = .edit }
        if page == .color { gradeMaster = false }
        if let time { seek(to: time) }
    }

    func focus(_ cue: CaptionCue) {
        selectCaption(cue.id)
        showPage(.captions)
        seek(to: cue.startTime)
    }

    func insertCaption() {
        pause()
        addManualCaption()
        showPage(.captions)
    }

    func moveToMarker(forward: Bool) {
        if let t = project.markerTime(from: playhead, forward: forward) { pause(); seek(to: t) }
    }

    func updateFit(width: Double, duration: Double, reset: Bool = false) {
        let fitted = timelineZoom == fitZoom
        let next = min(500, max(0.0001, (width - 46) / max(1, duration)))
        if next != fitZoom { fitZoom = next }
        if reset || fitted { setZoom(duration > 0 ? next : 48) }
    }

    func setZoom(_ value: Double) {
        timelineZoom = max(0.0001, min(500, value))
    }

    func closeGaps() {
        guard canCloseGaps else { return }
        let track = selectedClip?.track ?? .videoMain
        edit("Close Gaps") { $0.closeGaps(on: track) }
    }
}

struct IconButton: View {
    let title: String
    let symbol: String
    var size: CGFloat = 14
    let action: () -> Void

    init(_ title: String, _ symbol: String, size: CGFloat = 14, action: @escaping () -> Void) {
        self.title = title
        self.symbol = symbol
        self.size = size
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(Self.style(for: size).weight(.medium))
                .frame(minWidth: 24, minHeight: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(title)
        .help(title)
    }
}

extension IconButton {
    /// Symbol sizes follow text styles so they scale with the system text size.
    static func style(for size: CGFloat) -> Font {
        switch size {
        case ..<12: .caption
        case ..<13: .callout
        case ..<15: .body
        case ..<18: .title3
        default: .title2
        }
    }
}

struct PaneTitle<Actions: View>: View {
    let title: String
    @ViewBuilder var actions: Actions

    init(_ title: String, @ViewBuilder actions: () -> Actions = { EmptyView() }) {
        self.title = title
        self.actions = actions()
    }

    var body: some View {
        HStack(spacing: 6) {
            Text(title).font(.headline).lineLimit(1).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 4)
            actions
        }
        .padding(.horizontal, 14)
        .frame(height: 40)
    }
}

struct TrackBadge: View {
    let code: String
    let color: Color

    var body: some View {
        Text(code).font(.system(.caption, design: .monospaced).bold())
            .foregroundStyle(.white)
            .frame(width: 26, height: 18)
            .background(color, in: RoundedRectangle(cornerRadius: 4))
    }
}

/// Keep search in the pane across list, empty, error and no-match states.
/// AppKit owns the field editor, including the clear button, Escape and focus ring.
struct FilterField: NSViewRepresentable {
    let prompt: String
    @Binding var text: String
    @Binding var request: Bool
    var command: ((Selector) -> Bool)?
    let feedback: String?

    init(prompt: String, text: Binding<String>, request: Binding<Bool> = .constant(false), command: ((Selector) -> Bool)? = nil,
         feedback: String? = nil) {
        self.feedback = feedback
        self.command = command
        self.prompt = prompt
        _text = text
        _request = request
    }

    @MainActor final class Coordinator: NSObject, NSSearchFieldDelegate {
        var field: FilterField
        var announcement: Task<Void, Never>?
        var lastFeedback: String?

        func updateFeedback(_ text: String?, in search: NSSearchField) {
            guard text != lastFeedback else { return }
            lastFeedback = text
            search.setAccessibilityHelp(text)
            announcement?.cancel()
            guard let text, NSWorkspace.shared.isVoiceOverEnabled else { return }
            // Coalesce typing and key repeats without stealing the field editor.
            announcement = Task { @MainActor [weak search] in
                do { try await Task.sleep(for: .milliseconds(220)) } catch { return }
                guard let search, search.window?.isKeyWindow == true,
                      search.currentEditor() != nil else { return }
                AccessibilityNotification.Announcement(text).post()
            }
        }

        init(_ field: FilterField) { self.field = field }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            guard !textView.hasMarkedText() else { return false }
            return field.command?(selector) ?? false
        }

        func controlTextDidChange(_ notification: Notification) {
            if let search = notification.object as? NSSearchField { field.text = search.stringValue }
        }

        @objc func searchChanged(_ search: NSSearchField) {
            if field.text != search.stringValue { field.text = search.stringValue }
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSSearchField {
        let field = NSSearchField()
        field.delegate = context.coordinator
        field.target = context.coordinator
        field.action = #selector(Coordinator.searchChanged(_:))
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return field
    }

    func updateNSView(_ field: NSSearchField, context: Context) {
        context.coordinator.field = self
        field.placeholderString = prompt
        field.setAccessibilityLabel(prompt)
        context.coordinator.updateFeedback(feedback, in: field)
        if field.stringValue != text { field.stringValue = text }
        if request {
            DispatchQueue.main.async { [weak field] in
                guard request, let field, let window = field.window, window.makeFirstResponder(field) else { return }
                field.selectText(nil)
                request = false
            }
        }
    }
}
