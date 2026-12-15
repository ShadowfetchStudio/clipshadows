import AVKit
import SwiftUI

enum CSTheme {
    static let bg = Color(red: 0.055, green: 0.065, blue: 0.085)
    static let panel = Color(red: 0.095, green: 0.11, blue: 0.14)
    static let card = Color(red: 0.125, green: 0.14, blue: 0.175)
    static let border = Color.white.opacity(0.09)
    static let accent = Color(red: 1.0, green: 0.31, blue: 0.17) // Vermilion ember
    static let silver = Color(red: 0.78, green: 0.84, blue: 0.92)
    static let videoTrack = Color(red: 0.18, green: 0.44, blue: 0.78)
    static let voiceTrack = Color(red: 0.16, green: 0.62, blue: 0.46)
    static let musicTrack = Color(red: 0.48, green: 0.34, blue: 0.76)
    static let captionTrack = Color(red: 0.92, green: 0.64, blue: 0.16)
    static let good = Color(red: 0.24, green: 0.84, blue: 0.56)
}

// MARK: - Live AVPlayerView Wrapper (No Chrome, Crisp Aspect)

struct ProgramMonitorView: NSViewRepresentable {
    let player: AVPlayer

    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.player = player
        view.controlsStyle = .none
        view.videoGravity = .resizeAspect
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor.black.cgColor
        return view
    }

    func updateNSView(_ nsView: AVPlayerView, context: Context) {
        if nsView.player !== player {
            nsView.player = player
        }
    }
}

// MARK: - Social Media & Broadcast Safe-Zone Overlay

struct SafeZoneGuideView: View {
    let overlay: SafeZoneOverlay

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            switch overlay {
            case .none:
                EmptyView()
            case .tiktok, .reels, .shorts:
                ZStack {
                    // Right-side social action buttons zone
                    Rectangle()
                        .fill(Color.red.opacity(0.14))
                        .frame(width: w * 0.18, height: h * 0.45)
                        .position(x: w * 0.91, y: h * 0.62)
                    // Bottom caption & handle zone
                    Rectangle()
                        .fill(Color.red.opacity(0.14))
                        .frame(width: w, height: h * 0.20)
                        .position(x: w * 0.5, y: h * 0.90)
                    // Top status bar / search zone
                    Rectangle()
                        .fill(Color.red.opacity(0.10))
                        .frame(width: w, height: h * 0.11)
                        .position(x: w * 0.5, y: h * 0.055)
                    // Clean safe box outline
                    RoundedRectangle(cornerRadius: 4)
                        .strokeBorder(CSTheme.accent.opacity(0.75), style: StrokeStyle(lineWidth: 1.2, dash: [6, 4]))
                        .frame(width: w * 0.78, height: h * 0.66)
                        .position(x: w * 0.42, y: h * 0.46)
                }
                .allowsHitTesting(false)
            case .broadcast:
                ZStack {
                    Rectangle()
                        .strokeBorder(Color.yellow.opacity(0.55), style: StrokeStyle(lineWidth: 1, dash: [5, 5]))
                        .frame(width: w * 0.90, height: h * 0.90)
                    Rectangle()
                        .strokeBorder(Color.cyan.opacity(0.55), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                        .frame(width: w * 0.80, height: h * 0.80)
                }
                .allowsHitTesting(false)
            }
        }
    }
}

// MARK: - Multi-Track Non-Linear Timeline

struct MultiTrackTimelineView: View {
    @EnvironmentObject var store: EditorStore

    private let headerWidth: CGFloat = 92

    var body: some View {
        VStack(spacing: 0) {
            timelineToolbar
            Divider().overlay(CSTheme.border)

            let totalSec = max(20.0, store.project.totalDuration + 10.0)
            let pps = CGFloat(store.timelineZoom)
            let trackWidth = max(760, CGFloat(totalSec) * pps)

            HStack(spacing: 0) {
                // Track Labels Column
                VStack(spacing: 0) {
                    Text("TC")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .frame(width: headerWidth, height: 24)
                        .background(CSTheme.panel)
                    Divider().overlay(CSTheme.border)

                    trackHeader(tag: "T1", label: "Captions", color: CSTheme.captionTrack, height: 34)
                    Divider().overlay(CSTheme.border)
                    trackHeader(tag: "V1", label: "Video 4K", color: CSTheme.videoTrack, height: 54)
                    Divider().overlay(CSTheme.border)
                    trackHeader(tag: "A1", label: "Voice", color: CSTheme.voiceTrack, height: 42)
                    Divider().overlay(CSTheme.border)
                    trackHeader(tag: "A2", label: "Music", color: CSTheme.musicTrack, height: 38)
                    Spacer(minLength: 0)
                }
                .frame(width: headerWidth)
                .background(CSTheme.panel)
                .overlay(alignment: .trailing) {
                    Rectangle().fill(CSTheme.border).frame(width: 1)
                }

                // Scrollable Tracks + Playhead
                ScrollView(.horizontal, showsIndicators: true) {
                    ZStack(alignment: .topLeading) {
                        VStack(spacing: 0) {
                            // Time Ruler
                            timeRuler(totalSeconds: totalSec, pps: pps, width: trackWidth)
                            Divider().overlay(CSTheme.border)

                            // T1 Captions Track
                            captionLane(width: trackWidth, pps: pps, height: 34)
                            Divider().overlay(CSTheme.border)

                            // V1 Video Track
                            clipLane(track: .videoMain, color: CSTheme.videoTrack, width: trackWidth, pps: pps, height: 54)
                            Divider().overlay(CSTheme.border)

                            // A1 Voiceover Track
                            clipLane(track: .audioVoice, color: CSTheme.voiceTrack, width: trackWidth, pps: pps, height: 42)
                            Divider().overlay(CSTheme.border)

                            // A2 Music Track
                            clipLane(track: .audioMusic, color: CSTheme.musicTrack, width: trackWidth, pps: pps, height: 38)
                            Spacer(minLength: 0)
                        }

                        // Playhead Line
                        let px = CGFloat(store.playhead) * pps
                        VStack(spacing: 0) {
                            Image(systemName: "arrowtriangle.down.fill")
                                .font(.system(size: 10))
                                .foregroundStyle(CSTheme.accent)
                            Rectangle()
                                .fill(CSTheme.accent)
                                .frame(width: 1.5, height: 190)
                        }
                        .offset(x: px - 5)
                        .allowsHitTesting(false)
                    }
                    .frame(width: trackWidth, alignment: .leading)
                }
                .background(CSTheme.bg)
            }
        }
        .background(CSTheme.panel)
    }

    private var timelineToolbar: some View {
        HStack(spacing: 10) {
            Button {
                store.splitSelectedOrPlayhead()
            } label: {
                Label("Split (⌘B)", systemImage: "scissors")
                    .font(.system(size: 11.5, weight: .semibold))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            Button {
                store.deleteSelectedClip(ripple: true)
            } label: {
                Label("Ripple Delete", systemImage: "trash")
                    .font(.system(size: 11.5, weight: .semibold))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(store.selectedClip == nil)

            Button {
                store.duplicateSelectedClip()
            } label: {
                Label("Duplicate", systemImage: "plus.square.on.square")
                    .font(.system(size: 11.5, weight: .semibold))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(store.selectedClip == nil)

            Divider().frame(height: 16)

            Button {
                store.removeDeadAirOnSelectedClip()
            } label: {
                Label("Remove Dead Air", systemImage: "waveform.path.badge.minus")
                    .font(.system(size: 11.5, weight: .semibold))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(store.selectedClip == nil || store.isProcessingTool)

            Button {
                store.generateAutoCaptions()
            } label: {
                Label("Auto-Captions", systemImage: "captions.bubble.fill")
                    .font(.system(size: 11.5, weight: .semibold))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(store.project.clips.isEmpty || store.isProcessingTool)

            Button {
                store.addManualCaption()
            } label: {
                Label("+ Title", systemImage: "textformat")
                    .font(.system(size: 11.5, weight: .semibold))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            Spacer()

            HStack(spacing: 6) {
                Image(systemName: "minus.magnifyingglass")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                Slider(value: $store.timelineZoom, in: 16...120)
                    .frame(width: 90)
                Image(systemName: "plus.magnifyingglass")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
    }

    private func trackHeader(tag: String, label: String, color: Color, height: CGFloat) -> some View {
        HStack(spacing: 6) {
            Text(tag)
                .font(.system(size: 10, weight: .black, design: .monospaced))
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(color.opacity(0.25))
                .foregroundStyle(color)
                .clipShape(RoundedRectangle(cornerRadius: 4))
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(CSTheme.silver)
                .lineLimit(1)
            Spacer()
        }
        .padding(.horizontal, 8)
        .frame(width: headerWidth, height: height)
    }

    private func timeRuler(totalSeconds: Double, pps: CGFloat, width: CGFloat) -> some View {
        let step = pps < 28 ? 5 : (pps < 60 ? 2 : 1)
        return ZStack(alignment: .leading) {
            Rectangle().fill(CSTheme.panel.opacity(0.7))
            ForEach(Array(stride(from: 0, through: Int(totalSeconds), by: step)), id: \.self) { sec in
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(format: "%02d:%02d", sec / 60, sec % 60))
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(.secondary)
                    Rectangle()
                        .fill(Color.white.opacity(0.2))
                        .frame(width: 1, height: 6)
                }
                .offset(x: CGFloat(sec) * pps)
            }
        }
        .frame(width: width, height: 24)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    let sec = max(0, Double(value.location.x / pps))
                    store.seek(to: sec)
                }
        )
    }

    private func captionLane(width: CGFloat, pps: CGFloat, height: CGFloat) -> some View {
        ZStack(alignment: .leading) {
            Rectangle().fill(CSTheme.bg)
            ForEach(store.project.captions) { cue in
                let x = CGFloat(cue.startTime) * pps
                let w = max(24, CGFloat(cue.duration) * pps)
                let selected = store.selectedCaptionId == cue.id
                HStack(spacing: 4) {
                    Text(cue.text)
                        .font(.system(size: 10.5, weight: .semibold))
                        .lineLimit(1)
                        .foregroundStyle(.black)
                }
                .padding(.horizontal, 6)
                .frame(width: w, height: height - 8, alignment: .leading)
                .background(CSTheme.captionTrack.opacity(selected ? 0.95 : 0.72))
                .clipShape(RoundedRectangle(cornerRadius: 5))
                .overlay(
                    RoundedRectangle(cornerRadius: 5)
                        .stroke(selected ? Color.white : Color.clear, lineWidth: 1.5)
                )
                .offset(x: x)
                .onTapGesture {
                    store.selectedCaptionId = cue.id
                    store.seek(to: cue.startTime + 0.05)
                }
            }
        }
        .frame(width: width, height: height)
    }

    private func clipLane(track: TrackKind, color: Color, width: CGFloat, pps: CGFloat, height: CGFloat) -> some View {
        let trackClips = store.project.clips.filter { $0.track == track }
        return ZStack(alignment: .leading) {
            Rectangle().fill(CSTheme.bg.opacity(0.95))
            ForEach(trackClips) { clip in
                let x = CGFloat(clip.timelineStart) * pps
                let w = max(28, CGFloat(clip.timelineDuration) * pps)
                let selected = store.selectedClipId == clip.id

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Text(clip.name)
                            .font(.system(size: 11, weight: .bold))
                            .lineLimit(1)
                        Spacer(minLength: 2)
                        if abs(clip.speed - 1.0) > 0.02 {
                            Text(String(format: "%.2gx", clip.speed))
                                .font(.system(size: 9, weight: .black, design: .monospaced))
                                .padding(.horizontal, 4)
                                .background(Color.black.opacity(0.35))
                                .clipShape(RoundedRectangle(cornerRadius: 3))
                        }
                        if clip.muted {
                            Image(systemName: "speaker.slash.fill")
                                .font(.system(size: 9))
                        }
                    }
                    Text(String(format: "%.1fs", clip.timelineDuration))
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.8))
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 5)
                .frame(width: w, height: height - 8, alignment: .topLeading)
                .background(color.opacity(selected ? 0.85 : 0.55))
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(selected ? CSTheme.accent : Color.white.opacity(0.18), lineWidth: selected ? 2 : 1)
                )
                .offset(x: x)
                .onTapGesture {
                    store.selectedClipId = clip.id
                }
            }
        }
        .frame(width: width, height: height)
    }
}
