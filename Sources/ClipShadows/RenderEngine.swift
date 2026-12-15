import AppKit
import AVFoundation
import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation
import Speech

// MARK: - Metal / CoreImage Color Grading & Transform Pipeline

enum ColorPipeline {
    nonisolated static let sharedCIContext: CIContext = {
        if let device = MTLCreateSystemDefaultDevice() {
            return CIContext(mtlDevice: device, options: [.cacheIntermediates: false])
        }
        return CIContext(options: [.useSoftwareRenderer: false])
    }()

    nonisolated static func composeFrame(
        source: CIImage,
        canvasSize: CGSize,
        transform: ClipTransform,
        clipGrade: ColorGrade,
        masterGrade: ColorGrade,
        transitionAlpha: Double = 1.0,
        transitionZoom: Double = 1.0,
        activeCaptions: [CaptionCue] = []
    ) -> CIImage {
        let targetRect = CGRect(origin: .zero, size: canvasSize)
        var img = source

        // 1. Scale & reframe to target canvas (16:9 4K, 9:16 Vertical, 4:5, 1:1)
        let srcW = max(img.extent.width, 1)
        let srcH = max(img.extent.height, 1)
        let scaleX = canvasSize.width / srcW
        let scaleY = canvasSize.height / srcH
        let baseScale = (transform.fillMode == .aspectFill) ? max(scaleX, scaleY) : min(scaleX, scaleY)
        let finalScale = baseScale * max(0.2, transform.scale) * transitionZoom

        // Center-anchor transform
        var t = CGAffineTransform.identity
        t = t.translatedBy(x: -img.extent.midX, y: -img.extent.midY)
        if abs(transform.rotationDegrees) > 0.01 {
            t = t.rotated(by: CGFloat(-transform.rotationDegrees * .pi / 180.0))
        }
        t = t.scaledBy(x: finalScale, y: finalScale)
        t = t.translatedBy(
            x: canvasSize.width * (0.5 + transform.panX * 0.5),
            y: canvasSize.height * (0.5 + transform.panY * 0.5)
        )
        img = img.transformed(by: t)

        // 2. Apply clip grade then master grade (DaVinci Resolve node order)
        if !clipGrade.bypass && !clipGrade.isDefault {
            img = applyGrade(to: img, grade: clipGrade, canvasSize: canvasSize)
        }
        if !masterGrade.bypass && !masterGrade.isDefault {
            img = applyGrade(to: img, grade: masterGrade, canvasSize: canvasSize)
        }

        // 3. Composite over black canvas with opacity / transition alpha
        let alpha = max(0.0, min(1.0, transform.opacity * transitionAlpha))
        if alpha < 0.999 {
            if let fade = CIFilter(name: "CIColorMatrix") {
                fade.setValue(img, forKey: kCIInputImageKey)
                fade.setValue(CIVector(x: 0, y: 0, z: 0, w: alpha), forKey: "inputAVector")
                if let out = fade.outputImage { img = out }
            }
        }

        let background = CIImage(color: .black).cropped(to: targetRect)
        var composed = img.cropped(to: targetRect).composited(over: background)

        // 4. Burn in active CapCut-style captions / title overlays
        if !activeCaptions.isEmpty, let overlay = CaptionRenderer.renderOverlay(cues: activeCaptions, canvasSize: canvasSize) {
            composed = overlay.composited(over: composed)
        }

        return composed.cropped(to: targetRect)
    }

    nonisolated static func applyGrade(to input: CIImage, grade: ColorGrade, canvasSize: CGSize) -> CIImage {
        var img = input

        if abs(grade.exposure) > 0.005 {
            let f = CIFilter.exposureAdjust()
            f.inputImage = img
            f.ev = Float(grade.exposure)
            if let out = f.outputImage { img = out }
        }

        if abs(grade.contrast - 1.0) > 0.005 || abs(grade.saturation - 1.0) > 0.005 {
            let f = CIFilter.colorControls()
            f.inputImage = img
            f.contrast = Float(grade.contrast)
            f.saturation = Float(grade.saturation)
            if let out = f.outputImage { img = out }
        }

        if abs(grade.temperature - 6500.0) > 5.0 || abs(grade.tint) > 0.5 {
            let f = CIFilter.temperatureAndTint()
            f.inputImage = img
            f.neutral = CIVector(x: CGFloat(grade.temperature), y: CGFloat(grade.tint))
            f.targetNeutral = CIVector(x: 6500, y: 0)
            if let out = f.outputImage { img = out }
        }

        if abs(grade.highlights - 1.0) > 0.005 || abs(grade.shadows) > 0.005 {
            let f = CIFilter.highlightShadowAdjust()
            f.inputImage = img
            f.highlightAmount = Float(grade.highlights)
            f.shadowAmount = Float(grade.shadows)
            if let out = f.outputImage { img = out }
        }

        if abs(grade.vibrance) > 0.005 {
            let f = CIFilter.vibrance()
            f.inputImage = img
            f.amount = Float(grade.vibrance)
            if let out = f.outputImage { img = out }
        }

        if grade.sharpness > 0.01 {
            let f = CIFilter.sharpenLuminance()
            f.inputImage = img
            f.sharpness = Float(grade.sharpness)
            if let out = f.outputImage { img = out }
        }

        if grade.vignette > 0.01 {
            let f = CIFilter.vignette()
            f.inputImage = img
            f.intensity = Float(grade.vignette * 1.4)
            f.radius = Float(max(canvasSize.width, canvasSize.height) * 0.0012)
            if let out = f.outputImage { img = out }
        }

        return img
    }
}

// MARK: - CapCut-Style Caption & Title Renderer

enum CaptionRenderer {
    nonisolated static func renderOverlay(cues: [CaptionCue], canvasSize: CGSize) -> CIImage? {
        let w = Int(canvasSize.width)
        let h = Int(canvasSize.height)
        guard w > 0, h > 0 else { return nil }

        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        let nsCtx = NSGraphicsContext(cgContext: ctx, flipped: false)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = nsCtx

        let scaleFactor = CGFloat(h) / 1080.0

        for cue in cues {
            let rawText = cue.isUppercased ? cue.text.uppercased() : cue.text
            guard !rawText.isEmpty else { continue }

            let fontSize = CGFloat(cue.fontSize) * scaleFactor
            let maxWidth = CGFloat(w) * 0.86

            let paragraph = NSMutableParagraphStyle()
            paragraph.alignment = .center
            paragraph.lineBreakMode = .byWordWrapping

            let font: NSFont
            var attrs: [NSAttributedString.Key: Any] = [.paragraphStyle: paragraph]
            var boxColor: NSColor? = nil
            var borderColor: NSColor? = nil

            switch cue.style {
            case .viralPop:
                font = NSFont.systemFont(ofSize: fontSize, weight: .black)
                attrs[.font] = font
                attrs[.foregroundColor] = NSColor(red: 1.0, green: 0.90, blue: 0.16, alpha: 1.0)
                attrs[.strokeColor] = NSColor.black
                attrs[.strokeWidth] = -5.5
                let shadow = NSShadow()
                shadow.shadowColor = NSColor.black.withAlphaComponent(0.85)
                shadow.shadowOffset = NSSize(width: 0, height: -4 * scaleFactor)
                shadow.shadowBlurRadius = 8 * scaleFactor
                attrs[.shadow] = shadow
            case .shadowfetchEmber:
                font = NSFont.systemFont(ofSize: fontSize, weight: .heavy)
                attrs[.font] = font
                attrs[.foregroundColor] = NSColor.white
                boxColor = NSColor(red: 0.07, green: 0.08, blue: 0.11, alpha: 0.88)
                borderColor = NSColor(red: 1.0, green: 0.31, blue: 0.17, alpha: 0.95)
            case .cleanBox:
                font = NSFont.systemFont(ofSize: fontSize * 0.9, weight: .bold)
                attrs[.font] = font
                attrs[.foregroundColor] = NSColor.white
                boxColor = NSColor.black.withAlphaComponent(0.72)
            case .minimalCinema:
                font = NSFont.systemFont(ofSize: fontSize * 0.82, weight: .medium)
                attrs[.font] = font
                attrs[.foregroundColor] = NSColor(white: 0.96, alpha: 1.0)
                let shadow = NSShadow()
                shadow.shadowColor = NSColor.black.withAlphaComponent(0.9)
                shadow.shadowOffset = NSSize(width: 0, height: -2 * scaleFactor)
                shadow.shadowBlurRadius = 6 * scaleFactor
                attrs[.shadow] = shadow
            case .neonGlow:
                font = NSFont.systemFont(ofSize: fontSize, weight: .heavy)
                attrs[.font] = font
                attrs[.foregroundColor] = NSColor(red: 0.45, green: 0.92, blue: 1.0, alpha: 1.0)
                attrs[.strokeColor] = NSColor(red: 0.04, green: 0.12, blue: 0.25, alpha: 1.0)
                attrs[.strokeWidth] = -3.0
                let shadow = NSShadow()
                shadow.shadowColor = NSColor(red: 0.15, green: 0.78, blue: 1.0, alpha: 0.95)
                shadow.shadowOffset = .zero
                shadow.shadowBlurRadius = 18 * scaleFactor
                attrs[.shadow] = shadow
            }

            let attributed = NSAttributedString(string: rawText, attributes: attrs)
            let bounds = attributed.boundingRect(with: NSSize(width: maxWidth, height: CGFloat(h) * 0.4), options: [.usesLineFragmentOrigin, .usesFontLeading])
            let textW = ceil(bounds.width)
            let textH = ceil(bounds.height)

            // Convert yPosition (0 top .. 1 bottom) to CoreGraphics y (0 bottom .. h top)
            let centerY = CGFloat(h) * (1.0 - CGFloat(cue.yPosition))
            let drawRect = CGRect(
                x: (CGFloat(w) - textW) / 2.0,
                y: max(20 * scaleFactor, min(CGFloat(h) - textH - 20 * scaleFactor, centerY - textH / 2.0)),
                width: textW,
                height: textH
            )

            if let boxColor {
                let padX = 24 * scaleFactor
                let padY = 12 * scaleFactor
                let pillRect = drawRect.insetBy(dx: -padX, dy: -padY)
                let path = NSBezierPath(roundedRect: pillRect, xRadius: 14 * scaleFactor, yRadius: 14 * scaleFactor)
                boxColor.setFill()
                path.fill()
                if let borderColor {
                    borderColor.setStroke()
                    path.lineWidth = 3.0 * scaleFactor
                    path.stroke()
                }
            }

            attributed.draw(with: drawRect, options: [.usesLineFragmentOrigin, .usesFontLeading])
        }

        NSGraphicsContext.restoreGraphicsState()
        guard let cg = ctx.makeImage() else { return nil }
        return CIImage(cgImage: cg)
    }
}

// MARK: - Live AVComposition & Metal VideoComposition Builder

struct BuiltTimeline {
    let composition: AVMutableComposition
    let videoComposition: AVVideoComposition
    let audioMix: AVAudioMix
}

enum CompositionBuilder {
    nonisolated static func build(
        project: ClipProject,
        resolveURL: (UUID) -> URL?,
        renderSizeOverride: CGSize? = nil
    ) async throws -> BuiltTimeline {
        let composition = AVMutableComposition()
        let renderSize = renderSizeOverride ?? project.canvas.size
        let fps = Int32(project.fps.rawValue)

        let mainVideoTrack = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)
        let mainAudioTrack = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
        let voiceAudioTrack = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
        let musicAudioTrack = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)

        var audioParams: [AVMutableAudioMixInputParameters] = []
        let mainAudioParams = mainAudioTrack.map { AVMutableAudioMixInputParameters(track: $0) }
        let voiceAudioParams = voiceAudioTrack.map { AVMutableAudioMixInputParameters(track: $0) }
        let musicAudioParams = musicAudioTrack.map { AVMutableAudioMixInputParameters(track: $0) }

        let v1Clips = project.clips.filter { $0.track == .videoMain }.sorted { $0.timelineStart < $1.timelineStart }
        let audioClips = project.clips.filter { $0.track == .audioVoice || $0.track == .audioMusic }.sorted { $0.timelineStart < $1.timelineStart }

        for clip in v1Clips {
            guard let url = resolveURL(clip.mediaId) else { continue }
            let asset = AVURLAsset(url: url)
            let start = CMTime(seconds: clip.sourceStart, preferredTimescale: 600)
            let dur = CMTime(seconds: clip.sourceDuration, preferredTimescale: 600)
            let range = CMTimeRange(start: start, duration: dur)
            let at = CMTime(seconds: clip.timelineStart, preferredTimescale: 600)
            let scaledDur = CMTime(seconds: clip.timelineDuration, preferredTimescale: 600)

            if let srcVideo = try? await asset.loadTracks(withMediaType: .video).first, let mainVideoTrack {
                try? mainVideoTrack.insertTimeRange(range, of: srcVideo, at: at)
                if abs(clip.speed - 1.0) > 0.01 {
                    mainVideoTrack.scaleTimeRange(CMTimeRange(start: at, duration: dur), toDuration: scaledDur)
                }
            }
            if !clip.muted, let srcAudio = try? await asset.loadTracks(withMediaType: .audio).first, let mainAudioTrack {
                try? mainAudioTrack.insertTimeRange(range, of: srcAudio, at: at)
                if abs(clip.speed - 1.0) > 0.01 {
                    mainAudioTrack.scaleTimeRange(CMTimeRange(start: at, duration: dur), toDuration: scaledDur)
                }
                applyAudioEnvelope(params: mainAudioParams, clip: clip, at: at, duration: scaledDur)
            }
        }

        for clip in audioClips {
            guard !clip.muted, let url = resolveURL(clip.mediaId) else { continue }
            let asset = AVURLAsset(url: url)
            guard let srcAudio = try? await asset.loadTracks(withMediaType: .audio).first else { continue }
            let start = CMTime(seconds: clip.sourceStart, preferredTimescale: 600)
            let dur = CMTime(seconds: clip.sourceDuration, preferredTimescale: 600)
            let range = CMTimeRange(start: start, duration: dur)
            let at = CMTime(seconds: clip.timelineStart, preferredTimescale: 600)
            let scaledDur = CMTime(seconds: clip.timelineDuration, preferredTimescale: 600)

            let targetTrack = (clip.track == .audioVoice) ? voiceAudioTrack : musicAudioTrack
            let targetParams = (clip.track == .audioVoice) ? voiceAudioParams : musicAudioParams
            try? targetTrack?.insertTimeRange(range, of: srcAudio, at: at)
            if abs(clip.speed - 1.0) > 0.01 {
                targetTrack?.scaleTimeRange(CMTimeRange(start: at, duration: dur), toDuration: scaledDur)
            }
            applyAudioEnvelope(params: targetParams, clip: clip, at: at, duration: scaledDur)
        }

        if let p = mainAudioParams { audioParams.append(p) }
        if let p = voiceAudioParams { audioParams.append(p) }
        if let p = musicAudioParams { audioParams.append(p) }

        let audioMix = AVMutableAudioMix()
        audioMix.inputParameters = audioParams

        let masterGrade = project.masterGrade
        let captions = project.captions
        let clipsSnapshot = v1Clips

        let videoComposition = try await AVVideoComposition.videoComposition(with: composition) { request in
            let t = request.compositionTime.seconds
            let activeClip = clipsSnapshot.first { t >= $0.timelineStart && t <= $0.timelineEnd } ?? clipsSnapshot.last

            var alpha = 1.0
            var zoom = 1.0
            if let c = activeClip, c.transitionIn != .cut, c.transitionDuration > 0.01 {
                let localT = t - c.timelineStart
                if localT >= 0 && localT < c.transitionDuration {
                    let progress = max(0.0, min(1.0, localT / c.transitionDuration))
                    switch c.transitionIn {
                    case .cut:
                        break
                    case .crossDissolve, .fadeToBlack:
                        alpha = progress
                    case .zoomPunch:
                        zoom = 1.0 + (1.0 - progress) * 0.22
                    }
                }
            }

            let activeCaps = captions.filter { t >= $0.startTime && t <= $0.endTime }
            let outImage = ColorPipeline.composeFrame(
                source: request.sourceImage,
                canvasSize: renderSize,
                transform: activeClip?.transform ?? ClipTransform(),
                clipGrade: activeClip?.grade ?? ColorGrade(),
                masterGrade: masterGrade,
                transitionAlpha: alpha,
                transitionZoom: zoom,
                activeCaptions: activeCaps
            )
            request.finish(with: outImage, context: ColorPipeline.sharedCIContext)
        }

        let mutableVC = videoComposition.mutableCopy() as! AVMutableVideoComposition
        mutableVC.renderSize = renderSize
        mutableVC.frameDuration = CMTime(value: 1, timescale: fps)

        return BuiltTimeline(composition: composition, videoComposition: mutableVC, audioMix: audioMix)
    }

    nonisolated private static func applyAudioEnvelope(
        params: AVMutableAudioMixInputParameters?,
        clip: TimelineClip,
        at: CMTime,
        duration: CMTime
    ) {
        guard let params else { return }
        let vol = Float(max(0.0, min(2.0, clip.volume)))
        params.setVolume(vol, at: at)
        if clip.fadeIn > 0.02 {
            let fadeDur = CMTime(seconds: min(clip.fadeIn, duration.seconds * 0.45), preferredTimescale: 600)
            params.setVolumeRamp(fromStartVolume: 0, toEndVolume: vol, timeRange: CMTimeRange(start: at, duration: fadeDur))
        }
        if clip.fadeOut > 0.02 {
            let fadeDur = CMTime(seconds: min(clip.fadeOut, duration.seconds * 0.45), preferredTimescale: 600)
            let fadeStart = CMTimeSubtract(CMTimeAdd(at, duration), fadeDur)
            params.setVolumeRamp(fromStartVolume: vol, toEndVolume: 0, timeRange: CMTimeRange(start: fadeStart, duration: fadeDur))
        }
    }
}

// MARK: - 4K / Social Hardware Exporter (VideoToolbox)

enum HardwareExporter {
    nonisolated static func export(
        project: ClipProject,
        resolveURL: @escaping @Sendable (UUID) -> URL?,
        codec: ExportCodecPreset,
        canvas: CanvasPreset,
        fps: FrameRatePreset,
        destinationURL: URL,
        onProgress: @escaping @Sendable (Double, String) -> Void
    ) async throws {
        onProgress(0.02, "Building 4K timeline composition…")
        var exportProject = project
        exportProject.canvas = canvas
        exportProject.fps = fps
        let built = try await CompositionBuilder.build(project: exportProject, resolveURL: resolveURL, renderSizeOverride: canvas.size)

        let totalDur = max(built.composition.duration.seconds, 0.1)
        let fm = FileManager.default
        if fm.fileExists(atPath: destinationURL.path) {
            try fm.removeItem(at: destinationURL)
        }

        let fileType: AVFileType = (codec == .proRes422HQ) ? .mov : .mp4
        let writer = try AVAssetWriter(outputURL: destinationURL, fileType: fileType)
        let reader = try AVAssetReader(asset: built.composition)

        // Video output from Metal-graded AVVideoComposition
        let videoReadSettings: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ]
        let videoOutput = AVAssetReaderVideoCompositionOutput(
            videoTracks: built.composition.tracks(withMediaType: .video),
            videoSettings: videoReadSettings
        )
        videoOutput.videoComposition = built.videoComposition
        videoOutput.alwaysCopiesSampleData = false
        if reader.canAdd(videoOutput) { reader.add(videoOutput) }

        let pixels = canvas.size.width * canvas.size.height
        let is4K = pixels >= 3840 * 2000
        let targetBitrate = is4K ? (fps == .fps60 ? 55_000_000 : 38_000_000) : (fps == .fps60 ? 22_000_000 : 14_000_000)

        var videoWriteSettings: [String: Any] = [
            AVVideoWidthKey: Int(canvas.size.width),
            AVVideoHeightKey: Int(canvas.size.height)
        ]
        switch codec {
        case .h264:
            videoWriteSettings[AVVideoCodecKey] = AVVideoCodecType.h264
            videoWriteSettings[AVVideoCompressionPropertiesKey] = [
                AVVideoAverageBitRateKey: targetBitrate,
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
                AVVideoExpectedSourceFrameRateKey: fps.rawValue
            ]
        case .hevc:
            videoWriteSettings[AVVideoCodecKey] = AVVideoCodecType.hevc
            videoWriteSettings[AVVideoCompressionPropertiesKey] = [
                AVVideoAverageBitRateKey: Int(Double(targetBitrate) * 0.72),
                AVVideoExpectedSourceFrameRateKey: fps.rawValue
            ]
        case .proRes422HQ:
            videoWriteSettings[AVVideoCodecKey] = AVVideoCodecType.proRes422HQ
        }

        let videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: videoWriteSettings)
        videoInput.expectsMediaDataInRealTime = false
        if writer.canAdd(videoInput) { writer.add(videoInput) }

        // Audio mix output
        let audioTracks = built.composition.tracks(withMediaType: .audio)
        var audioOutput: AVAssetReaderAudioMixOutput?
        var audioInput: AVAssetWriterInput?
        if !audioTracks.isEmpty {
            let aOut = AVAssetReaderAudioMixOutput(audioTracks: audioTracks, audioSettings: [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVSampleRateKey: 48_000,
                AVNumberOfChannelsKey: 2,
                AVLinearPCMBitDepthKey: 16,
                AVLinearPCMIsFloatKey: false,
                AVLinearPCMIsBigEndianKey: false,
                AVLinearPCMIsNonInterleaved: false
            ])
            aOut.audioMix = built.audioMix
            aOut.alwaysCopiesSampleData = false
            if reader.canAdd(aOut) { reader.add(aOut) }
            audioOutput = aOut

            let audioWriteSettings: [String: Any] = (codec == .proRes422HQ)
                ? [
                    AVFormatIDKey: kAudioFormatLinearPCM,
                    AVSampleRateKey: 48_000,
                    AVNumberOfChannelsKey: 2,
                    AVLinearPCMBitDepthKey: 24,
                    AVLinearPCMIsFloatKey: false,
                    AVLinearPCMIsBigEndianKey: false,
                    AVLinearPCMIsNonInterleaved: false
                ]
                : [
                    AVFormatIDKey: kAudioFormatMPEG4AAC,
                    AVSampleRateKey: 48_000,
                    AVNumberOfChannelsKey: 2,
                    AVEncoderBitRateKey: 256_000
                ]
            let aIn = AVAssetWriterInput(mediaType: .audio, outputSettings: audioWriteSettings)
            aIn.expectsMediaDataInRealTime = false
            if writer.canAdd(aIn) { writer.add(aIn) }
            audioInput = aIn
        }

        guard reader.startReading() else {
            throw reader.error ?? NSError(domain: "ClipShadows", code: 20, userInfo: [NSLocalizedDescriptionKey: "Failed to start composition reader."])
        }
        guard writer.startWriting() else {
            throw writer.error ?? NSError(domain: "ClipShadows", code: 21, userInfo: [NSLocalizedDescriptionKey: "Failed to start hardware encoder."])
        }
        writer.startSession(atSourceTime: .zero)
        onProgress(0.05, "Encoding \(canvas.shortLabel) \(fps.label) via VideoToolbox…")

        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let group = DispatchGroup()

            group.enter()
            let vQueue = DispatchQueue(label: "clipshadows.export.video")
            videoInput.requestMediaDataWhenReady(on: vQueue) {
                while videoInput.isReadyForMoreMediaData {
                    if let sample = videoOutput.copyNextSampleBuffer() {
                        let pts = CMSampleBufferGetPresentationTimeStamp(sample).seconds
                        if pts.isFinite {
                            let pct = max(0.05, min(0.98, pts / totalDur))
                            onProgress(pct, "Encoding \(canvas.shortLabel) · \(Int(pct * 100))%")
                        }
                        videoInput.append(sample)
                    } else {
                        videoInput.markAsFinished()
                        group.leave()
                        break
                    }
                }
            }

            if let audioInput, let audioOutput {
                group.enter()
                let aQueue = DispatchQueue(label: "clipshadows.export.audio")
                audioInput.requestMediaDataWhenReady(on: aQueue) {
                    while audioInput.isReadyForMoreMediaData {
                        if let sample = audioOutput.copyNextSampleBuffer() {
                            audioInput.append(sample)
                        } else {
                            audioInput.markAsFinished()
                            group.leave()
                            break
                        }
                    }
                }
            }

            group.notify(queue: DispatchQueue.global(qos: .userInitiated)) {
                continuation.resume()
            }
        }

        await writer.finishWriting()
        if writer.status == .failed {
            throw writer.error ?? NSError(domain: "ClipShadows", code: 22, userInfo: [NSLocalizedDescriptionKey: "Hardware export failed."])
        }
        onProgress(1.0, "Export complete!")
    }

    nonisolated static func exportSRT(captions: [CaptionCue], to url: URL) throws {
        let sorted = captions.sorted { $0.startTime < $1.startTime }
        var lines: [String] = []
        for (idx, cue) in sorted.enumerated() {
            lines.append("\(idx + 1)")
            lines.append("\(srtTime(cue.startTime)) --> \(srtTime(cue.endTime))")
            lines.append(cue.text)
            lines.append("")
        }
        try lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
    }

    nonisolated private static func srtTime(_ seconds: Double) -> String {
        let clamped = max(0, seconds)
        let ms = Int((clamped * 1000).rounded()) % 1000
        let totalS = Int(clamped)
        let s = totalS % 60
        let m = (totalS / 60) % 60
        let h = totalS / 3600
        return String(format: "%02d:%02d:%02d,%03d", h, m, s, ms)
    }
}

// MARK: - CapCut Pro Smart AI Tools (Auto-Captions & Silence Jump-Cut Remover)

enum SmartAutoTools {
    static func generateAutoCaptions(
        from audioOrVideoURL: URL,
        timelineOffset: Double,
        sourceStart: Double,
        sourceEnd: Double,
        style: CaptionStyle,
        wordsPerCue: Int = 4
    ) async throws -> [CaptionCue] {
        let status = await withCheckedContinuation { cont in
            SFSpeechRecognizer.requestAuthorization { cont.resume(returning: $0) }
        }
        guard status == .authorized else {
            throw NSError(domain: "ClipShadows", code: 30, userInfo: [NSLocalizedDescriptionKey: "Enable Speech Recognition in System Settings > Privacy & Security for Auto-Captions."])
        }
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US")), recognizer.isAvailable, recognizer.supportsOnDeviceRecognition else {
            throw NSError(domain: "ClipShadows", code: 31, userInfo: [NSLocalizedDescriptionKey: "On-device Speech Recognizer is unavailable."])
        }

        // Extract mono audio slice to a temp M4A/WAV for clean recognition
        let tempAudio = FileManager.default.temporaryDirectory.appendingPathComponent("cs-cap-\(UUID().uuidString).m4a")
        defer { try? FileManager.default.removeItem(at: tempAudio) }

        let asset = AVURLAsset(url: audioOrVideoURL)
        guard let exporter = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else {
            throw NSError(domain: "ClipShadows", code: 32, userInfo: [NSLocalizedDescriptionKey: "Could not extract audio track for auto-captions."])
        }
        exporter.timeRange = CMTimeRange(
            start: CMTime(seconds: sourceStart, preferredTimescale: 600),
            duration: CMTime(seconds: max(0.2, sourceEnd - sourceStart), preferredTimescale: 600)
        )
        try await exporter.export(to: tempAudio, as: .m4a)

        let req = SFSpeechURLRecognitionRequest(url: tempAudio)
        req.shouldReportPartialResults = true
        req.addsPunctuation = true
        req.requiresOnDeviceRecognition = true

        let segments: [(text: String, start: Double, dur: Double)] = try await withCheckedThrowingContinuation { cont in
            var resumed = false
            var allSegs: [(text: String, start: Double, dur: Double)] = []
            var currentSegs: [(text: String, start: Double, dur: Double)] = []
            var lastStart: TimeInterval = -1

            recognizer.recognitionTask(with: req) { result, error in
                guard !resumed else { return }
                if let error {
                    resumed = true
                    if !allSegs.isEmpty || !currentSegs.isEmpty {
                        cont.resume(returning: allSegs + currentSegs)
                    } else {
                        cont.resume(throwing: error)
                    }
                    return
                }
                if let result {
                    let segs = result.bestTranscription.segments.map { ($0.substring, $0.timestamp, max(0.08, $0.duration)) }
                    let firstTs = segs.first?.1 ?? -1
                    if !currentSegs.isEmpty, lastStart > 0, firstTs == 0 {
                        allSegs.append(contentsOf: currentSegs)
                        lastStart = -1
                    }
                    if !segs.isEmpty {
                        currentSegs = segs
                        if firstTs > 0 { lastStart = firstTs }
                    }
                    if result.isFinal {
                        resumed = true
                        cont.resume(returning: allSegs + currentSegs)
                    }
                }
            }
        }

        // Group word-level timestamps into punchy CapCut-style caption cards
        var cues: [CaptionCue] = []
        var i = 0
        let groupSize = max(2, min(7, wordsPerCue))
        while i < segments.count {
            let endIdx = min(segments.count, i + groupSize)
            let slice = segments[i..<endIdx]
            let text = slice.map(\.text).joined(separator: " ")
            let start = timelineOffset + (slice.first?.start ?? 0)
            let last = slice.last!
            let end = max(start + 0.35, timelineOffset + last.start + last.dur)
            cues.append(CaptionCue(id: UUID(), text: text, startTime: start, endTime: end, style: style))
            i = endIdx
        }
        return cues
    }

    nonisolated static func detectActiveRanges(
        in url: URL,
        sourceStart: Double,
        sourceEnd: Double,
        thresholdDb: Double = -36.0,
        minSilenceDuration: Double = 0.55,
        padSeconds: Double = 0.08
    ) async throws -> [(Double, Double)] {
        let asset = AVURLAsset(url: url)
        guard let audioTrack = try await asset.loadTracks(withMediaType: .audio).first else {
            return [(sourceStart, sourceEnd)]
        }

        let reader = try AVAssetReader(asset: asset)
        reader.timeRange = CMTimeRange(
            start: CMTime(seconds: sourceStart, preferredTimescale: 600),
            duration: CMTime(seconds: max(0.2, sourceEnd - sourceStart), preferredTimescale: 600)
        )
        let output = AVAssetReaderTrackOutput(track: audioTrack, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: 16_000,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsNonInterleaved: false
        ])
        reader.add(output)
        reader.startReading()

        var samples: [Float] = []
        while let sb = output.copyNextSampleBuffer(), let block = CMSampleBufferGetDataBuffer(sb) {
            let len = CMBlockBufferGetDataLength(block)
            var data = Data(count: len)
            data.withUnsafeMutableBytes { ptr in
                if let base = ptr.baseAddress {
                    CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: len, destination: base)
                }
            }
            data.withUnsafeBytes { raw in
                let floats = raw.bindMemory(to: Float.self)
                samples.append(contentsOf: floats)
            }
        }

        let sr = 16_000.0
        let win = Int(sr * 0.05) // 50ms windows
        guard samples.count > win else { return [(sourceStart, sourceEnd)] }
        let thresh = Float(pow(10.0, thresholdDb / 20.0))

        var isSpeech: [Bool] = []
        var offset = 0
        while offset + win <= samples.count {
            var sumSq: Float = 0
            for j in offset..<(offset + win) {
                let v = samples[j]
                sumSq += v * v
            }
            let rms = sqrt(sumSq / Float(win))
            isSpeech.append(rms >= thresh)
            offset += win
        }

        // Convert boolean speech frames into merged active intervals
        var rawRanges: [(Double, Double)] = []
        var inSeg = false
        var segStart = 0.0
        for (idx, active) in isSpeech.enumerated() {
            let t = sourceStart + Double(idx) * 0.05
            if active && !inSeg {
                inSeg = true
                segStart = max(sourceStart, t - padSeconds)
            } else if !active && inSeg {
                inSeg = false
                rawRanges.append((segStart, min(sourceEnd, t + padSeconds)))
            }
        }
        if inSeg {
            rawRanges.append((segStart, sourceEnd))
        }
        guard !rawRanges.isEmpty else { return [(sourceStart, sourceEnd)] }

        // Merge intervals separated by less than minSilenceDuration
        var merged: [(Double, Double)] = [rawRanges[0]]
        for r in rawRanges.dropFirst() {
            if r.0 - merged[merged.count - 1].1 < minSilenceDuration {
                merged[merged.count - 1].1 = max(merged[merged.count - 1].1, r.1)
            } else {
                merged.append(r)
            }
        }
        return merged.filter { ($0.1 - $0.0) >= 0.25 }
    }
}
