import CoreGraphics
import Foundation

// MARK: - Canvas, Frame Rate & Export Presets

enum CanvasPreset: String, CaseIterable, Identifiable, Codable {
    case uhd4K16x9 = "4K UHD 16:9 (YouTube / Resolve)"
    case vertical4K9x16 = "4K Vertical 9:16 (Master)"
    case socialVertical9x16 = "1080p Vertical 9:16 (TikTok / Reels / Shorts)"
    case portrait4x5 = "1080×1350 4:5 (Instagram Feed)"
    case square1x1 = "1080×1080 1:1 (Square / LinkedIn)"
    case hd1080p16x9 = "1080p HD 16:9 (Fast Social)"

    var id: String { rawValue }

    var shortLabel: String {
        switch self {
        case .uhd4K16x9: return "4K 16:9"
        case .vertical4K9x16: return "4K 9:16"
        case .socialVertical9x16: return "9:16 Social"
        case .portrait4x5: return "4:5 Feed"
        case .square1x1: return "1:1 Square"
        case .hd1080p16x9: return "1080p 16:9"
        }
    }

    var size: CGSize {
        switch self {
        case .uhd4K16x9: return CGSize(width: 3840, height: 2160)
        case .vertical4K9x16: return CGSize(width: 2160, height: 3840)
        case .socialVertical9x16: return CGSize(width: 1080, height: 1920)
        case .portrait4x5: return CGSize(width: 1080, height: 1350)
        case .square1x1: return CGSize(width: 1080, height: 1080)
        case .hd1080p16x9: return CGSize(width: 1920, height: 1080)
        }
    }

    var aspectRatio: CGFloat {
        size.width / size.height
    }
}

enum FrameRatePreset: Int, CaseIterable, Identifiable, Codable {
    case fps24 = 24
    case fps30 = 30
    case fps60 = 60

    var id: Int { rawValue }
    var label: String { "\(rawValue) fps" }
}

enum ExportCodecPreset: String, CaseIterable, Identifiable, Codable {
    case h264 = "H.264 MP4 (Universal Social)"
    case hevc = "HEVC H.265 4K (High Efficiency)"
    case proRes422HQ = "Apple ProRes 422 HQ (DaVinci Master)"

    var id: String { rawValue }

    var fileExtension: String {
        switch self {
        case .h264, .hevc: return "mp4"
        case .proRes422HQ: return "mov"
        }
    }

    /// Upload services and editing applications expect a stereo track in these formats,
    /// so a movie without sound carries a silent one.
    var expectsAudio: Bool { true }
}

enum SafeZoneOverlay: String, CaseIterable, Identifiable, Codable {
    case none = "Off"
    case tiktok = "TikTok Safe Zone"
    case reels = "Instagram Reels"
    case shorts = "YouTube Shorts"
    case broadcast = "Broadcast Action/Title Safe"

    var id: String { rawValue }
}

// MARK: - Color grading

enum ColorLookPreset: String, CaseIterable, Identifiable, Codable {
    case neutral = "Neutral Rec.709"
    case shadowfetchCinema = "Shadowfetch Cinema"
    case kodakWarm = "Kodak 2383 Warm"
    case crispStudio = "Crisp Tech Studio"
    case viralSocial = "Viral Social Pop"
    case filmNoir = "Film Noir B&W"
    case moodyMatte = "Moody Matte"

    var id: String { rawValue }

    var grade: ColorGrade {
        switch self {
        case .neutral:
            return ColorGrade()
        case .shadowfetchCinema:
            return ColorGrade(exposure: 0.08, contrast: 1.14, saturation: 1.06, temperature: 6150, tint: -4, highlights: 0.92, shadows: 0.04, vibrance: 0.18, sharpness: 0.35, vignette: 0.35)
        case .kodakWarm:
            return ColorGrade(exposure: 0.10, contrast: 1.12, saturation: 1.10, temperature: 7100, tint: 4, highlights: 0.94, shadows: 0.05, vibrance: 0.22, sharpness: 0.25, vignette: 0.28)
        case .crispStudio:
            return ColorGrade(exposure: 0.12, contrast: 1.08, saturation: 1.05, temperature: 6400, tint: 0, highlights: 0.98, shadows: 0.08, vibrance: 0.15, sharpness: 0.55, vignette: 0.12)
        case .viralSocial:
            return ColorGrade(exposure: 0.15, contrast: 1.18, saturation: 1.24, temperature: 6650, tint: 2, highlights: 1.0, shadows: 0.10, vibrance: 0.35, sharpness: 0.60, vignette: 0.10)
        case .filmNoir:
            return ColorGrade(exposure: 0.0, contrast: 1.32, saturation: 0.0, temperature: 6500, tint: 0, highlights: 0.90, shadows: -0.08, vibrance: 0.0, sharpness: 0.45, vignette: 0.55)
        case .moodyMatte:
            return ColorGrade(exposure: -0.08, contrast: 0.94, saturation: 0.82, temperature: 5850, tint: -6, highlights: 0.85, shadows: 0.12, vibrance: -0.05, sharpness: 0.20, vignette: 0.42)
        }
    }
}

struct ColorGrade: Codable, Equatable, Hashable {
    var exposure: Double = 0.0         // -2.0 ... +2.0 EV
    var contrast: Double = 1.0         // 0.5 ... 1.6
    var saturation: Double = 1.0       // 0.0 ... 2.0
    var temperature: Double = 6500.0   // 3500 ... 9500 K
    var tint: Double = 0.0             // -50 ... +50
    var highlights: Double = 1.0       // 0.5 ... 1.2
    var shadows: Double = 0.0          // -0.3 ... +0.3
    var vibrance: Double = 0.0         // -0.5 ... +1.0
    var sharpness: Double = 0.0        // 0.0 ... 1.5
    var vignette: Double = 0.0         // 0.0 ... 1.0
    var bypass: Bool = false

    var isDefault: Bool {
        abs(exposure) < 0.001 &&
        abs(contrast - 1.0) < 0.001 &&
        abs(saturation - 1.0) < 0.001 &&
        abs(temperature - 6500.0) < 1.0 &&
        abs(tint) < 0.1 &&
        abs(highlights - 1.0) < 0.001 &&
        abs(shadows) < 0.001 &&
        abs(vibrance) < 0.001 &&
        abs(sharpness) < 0.001 &&
        abs(vignette) < 0.001
    }
}

// MARK: - Media Pool, Tracks, Clips & Captions

enum MediaKind: String, Codable {
    case video
    case audio
    case image
}

struct MediaAsset: Identifiable, Codable, Hashable {
    var id: UUID
    var name: String
    var relativePath: String
    var kind: MediaKind
    var duration: Double
    var width: Int
    var height: Int
    var fps: Double
    var hasAudio: Bool
    var addedAt: Date

    var resolutionLabel: String {
        guard width > 0, height > 0 else { return kind == .audio ? "Audio" : "Media" }
        if width >= 3840 || height >= 3840 { return "4K (\(width)×\(height))" }
        if width >= 1920 || height >= 1920 { return "1080p (\(width)×\(height))" }
        return "\(width)×\(height)"
    }
}

enum TrackKind: String, Codable, CaseIterable {
    var isVideo: Bool { self == .videoMain || self == .videoOverlay }
    case videoMain      // V1
    case videoOverlay   // V2 (B-Roll / PiP)
    case audioVoice     // A1 (Voiceover / VoiceShadows)
    case audioMusic     // A2 (Music / SFX)
}

enum ClipTransition: String, CaseIterable, Identifiable, Codable {
    case cut = "Cut"
    case crossDissolve = "Cross Dissolve"
    case fadeToBlack = "Fade to Black"
    case zoomPunch = "Zoom Punch"

    var id: String { rawValue }
}

enum FillMode: String, CaseIterable, Identifiable, Codable {
    case aspectFill = "Fill Canvas (Crop)"
    case aspectFit = "Fit Inside (Letterbox)"

    var id: String { rawValue }
}

struct ClipTransform: Codable, Equatable, Hashable {
    var scale: Double = 1.0
    var panX: Double = 0.0        // -1.0 ... 1.0 normalized
    var panY: Double = 0.0        // -1.0 ... 1.0 normalized
    var rotationDegrees: Double = 0.0
    var fillMode: FillMode = .aspectFill
    var opacity: Double = 1.0
}

struct TimelineClip: Identifiable, Codable, Hashable {
    var id: UUID
    var mediaId: UUID
    var name: String
    var track: TrackKind
    var timelineStart: Double
    var sourceStart: Double
    var sourceEnd: Double
    var speed: Double = 1.0
    var volume: Double = 1.0
    var muted: Bool = false
    var fadeIn: Double = 0.0
    var fadeOut: Double = 0.0
    var grade: ColorGrade = ColorGrade()
    var transform: ClipTransform = ClipTransform()
    var endTransform: ClipTransform?
    var transitionIn: ClipTransition = .cut
    var transitionDuration: Double = 0.35

    var sourceDuration: Double {
        max(0, sourceEnd - sourceStart)
    }

    var timelineDuration: Double {
        sourceDuration / max(0.25, speed)
    }

    var timelineEnd: Double {
        timelineStart + timelineDuration
    }
}

enum CaptionStyle: String, CaseIterable, Identifiable, Codable {
    case viralPop = "CapCut Viral Pop"
    case shadowfetchEmber = "Shadowfetch Ember"
    case cleanBox = "Clean Subtitle Box"
    case minimalCinema = "Minimalist Cinema"
    case neonGlow = "Neon Social Glow"

    var id: String { rawValue }
}

struct CaptionCue: Identifiable, Codable, Hashable {
    var id: UUID
    var text: String
    var startTime: Double
    var endTime: Double
    var style: CaptionStyle = .viralPop
    var yPosition: Double = 0.78      // 0.1 top ... 0.9 bottom
    var fontSize: Double = 54.0       // scaled to canvas height
    var isUppercased: Bool = false
    var linkedClipID: UUID?

    var duration: Double {
        max(0, endTime - startTime)
    }
}

struct TimelineMarker: Identifiable, Codable, Hashable {
    var id = UUID()
    var time: Double
    var name: String
}

struct ClipProject: Codable, Equatable {
    static let currentVersion = 2
    var formatVersion = currentVersion
    var markers: [TimelineMarker] = []
    var id: UUID = UUID()
    var name: String = "Untitled Project"
    var canvas: CanvasPreset = .uhd4K16x9
    var fps: FrameRatePreset = .fps30
    var safeZone: SafeZoneOverlay = .none
    var masterGrade: ColorGrade = ColorGrade()
    var mediaPool: [MediaAsset] = []
    var clips: [TimelineClip] = []
    var captions: [CaptionCue] = []
    var updatedAt: Date = Date()

    var totalDuration: Double {
        let clipEnd = clips.lazy.map(\.timelineEnd).max() ?? 0
        let capEnd = captions.lazy.map(\.endTime).max() ?? 0
        return max(clipEnd, capEnd)
    }
}

enum StudioPage: String, CaseIterable, Identifiable {
    case edit = "Edit"
    case color = "Color"
    case captions = "Captions"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .edit: return "slider.horizontal.3"
        case .color: return "paintpalette"
        case .captions: return "captions.bubble"
        }
    }
}

enum TimecodeFormatter {
    static func format(_ seconds: Double, fps: Int = 30) -> String {
        let clamped = seconds.isFinite ? min(max(0, seconds), 1e9) : 0
        let totalFrames = Int((clamped * Double(fps)).rounded())
        let f = totalFrames % max(fps, 1)
        let totalSecs = totalFrames / max(fps, 1)
        let s = totalSecs % 60
        let m = (totalSecs / 60) % 60
        let h = totalSecs / 3600
        return String(format: "%02d:%02d:%02d:%02d", h, m, s, f)
    }
}

extension ClipProject {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let version = try values.decodeIfPresent(Int.self, forKey: .formatVersion) ?? 1
        guard (1...Self.currentVersion).contains(version) else {
            throw EditorError("This project requires a different version of ClipShadows.")
        }
        id = try values.decode(UUID.self, forKey: .id)
        name = try values.decode(String.self, forKey: .name)
        canvas = try values.decode(CanvasPreset.self, forKey: .canvas)
        fps = try values.decode(FrameRatePreset.self, forKey: .fps)
        safeZone = try values.decode(SafeZoneOverlay.self, forKey: .safeZone)
        masterGrade = try values.decode(ColorGrade.self, forKey: .masterGrade)
        mediaPool = try values.decode([MediaAsset].self, forKey: .mediaPool)
        clips = try values.decode([TimelineClip].self, forKey: .clips)
        captions = try values.decode([CaptionCue].self, forKey: .captions)
        updatedAt = try values.decode(Date.self, forKey: .updatedAt)
        markers = try values.decodeIfPresent([TimelineMarker].self, forKey: .markers) ?? []
        if version == 1 {
            // Early builds changed speed without moving later clips out of the way.
            for lane in TrackKind.allCases {
                var end = 0.0
                for i in clips.indices.filter({ clips[$0].track == lane }).sorted(by: { clips[$0].timelineStart < clips[$1].timelineStart }) {
                    clips[i].timelineStart = max(clips[i].timelineStart, end)
                    end = clips[i].timelineEnd
                }
            }
        }
    }
}

extension TimecodeFormatter {
    static func parse(_ input: String, fps: Int) -> Double? {
        let string = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if let seconds = Double(string), seconds.isFinite, seconds >= 0 { return seconds }
        let parts = string.split(separator: ":", omittingEmptySubsequences: false)
        let values = parts.compactMap { Double($0) }
        guard values.count == parts.count, (2...4).contains(values.count),
              values.allSatisfy({ $0.isFinite && $0 >= 0 && $0 < 1e6 && $0.rounded() == $0 }), fps > 0 else { return nil }
        let frames = values.count == 4 ? values[3] : 0
        let minutes = values.count >= 3 ? values[1] : values[0]
        let seconds = values.count >= 3 ? values[2] : values[1]
        let hours = values.count >= 3 ? values[0] : 0
        guard frames < Double(fps), seconds < 60, minutes < 60 else { return nil }
        return hours * 3600 + minutes * 60 + seconds + frames / Double(fps)
    }
}

extension TimelineClip {
    func transform(at time: Double) -> ClipTransform {
        guard let end = endTransform, timelineDuration > 0 else { return transform }
        let progress = min(1, max(0, (time - timelineStart) / timelineDuration))
        if progress == 1 { return end }
        func interpolate(_ a: Double, _ b: Double) -> Double { a + (b - a) * progress }
        return ClipTransform(scale: interpolate(transform.scale, end.scale),
                             panX: interpolate(transform.panX, end.panX),
                             panY: interpolate(transform.panY, end.panY),
                             rotationDegrees: interpolate(transform.rotationDegrees, end.rotationDegrees),
                             fillMode: transform.fillMode,
                             opacity: interpolate(transform.opacity, end.opacity))
    }
}
