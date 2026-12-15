import AppKit
import AVFoundation
import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation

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
        activeCaptions: [CaptionCue] = [],
        over base: CIImage? = nil
    ) -> CIImage {
        let targetRect = CGRect(origin: .zero, size: canvasSize)
        var img = source

        // 1. Scale & reframe to target canvas (16:9 4K, 9:16 Vertical, 4:5, 1:1)
        let srcW = max(img.extent.width, 1)
        let srcH = max(img.extent.height, 1)
        let scaleX = canvasSize.width / srcW
        let scaleY = canvasSize.height / srcH
        let baseScale = (transform.fillMode == .aspectFill) ? max(scaleX, scaleY) : min(scaleX, scaleY)
        let finalScale = baseScale * max(0.05, transform.scale) * transitionZoom

        // Core Graphics composes these transforms right-to-left.
        let t = CGAffineTransform(
            translationX: canvasSize.width * (0.5 + transform.panX * 0.5),
            y: canvasSize.height * (0.5 + transform.panY * 0.5)
        )
        .rotated(by: -transform.rotationDegrees * .pi / 180)
        .scaledBy(x: finalScale, y: finalScale)
        .translatedBy(x: -img.extent.midX, y: -img.extent.midY)
        img = img.transformed(by: t)

        // 2. Apply clip grade then master grade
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

        let background = base ?? CIImage(color: .black).cropped(to: targetRect)
        var composed = img.cropped(to: targetRect).composited(over: background)

        // 4. Burn in active captions and titles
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

// MARK: - Caption and title renderer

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

        var occupied: [CGRect] = []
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

            // Measure before clipping. Long portrait lines need smaller lettering to keep
            // the entire cue in the frame. Do not mutate the saved type size.
            let maxHeight = CGFloat(h) * 0.40
            let options: NSString.DrawingOptions = [.usesLineFragmentOrigin, .usesFontLeading]
            func measure(_ string: NSAttributedString) -> CGRect {
                string.boundingRect(with: NSSize(width: maxWidth, height: .greatestFiniteMagnitude), options: options)
            }
            var attributed = NSAttributedString(string: rawText, attributes: attrs)
            var bounds = measure(attributed)
            var pointSize = font.pointSize
            while (bounds.height > maxHeight || bounds.width > maxWidth + 1), pointSize > 10 * scaleFactor {
                pointSize = max(10 * scaleFactor, pointSize * 0.85)
                attrs[.font] = NSFont(descriptor: font.fontDescriptor, size: pointSize) ?? font
                attributed = NSAttributedString(string: rawText, attributes: attrs)
                bounds = measure(attributed)
            }
            let textW = min(ceil(maxWidth), ceil(bounds.width) + 1)
            let textH = min(ceil(maxHeight), ceil(bounds.height))

            // Convert yPosition (0 top .. 1 bottom) to CoreGraphics y (0 bottom .. h top)
            let centerY = CGFloat(h) * (1.0 - CGFloat(cue.yPosition))
            var drawRect = CGRect(
                x: (CGFloat(w) - textW) / 2.0,
                y: max(20 * scaleFactor, min(CGFloat(h) - textH - 20 * scaleFactor, centerY - textH / 2.0)),
                width: textW,
                height: textH
            )

            // Simultaneous speakers often arrive with the same default position.
            // Prefer the nearest free row, then the next one above or below it.
            let gap = 17 * scaleFactor
            let preferred = drawRect.minY
            let candidates = [preferred] + occupied.flatMap { [$0.maxY + gap, $0.minY - textH - gap] }
            for y in candidates.sorted(by: { abs($0 - preferred) < abs($1 - preferred) }) {
                var candidate = drawRect
                candidate.origin.y = y
                let box = candidate.insetBy(dx: 0, dy: -gap)
                if box.minY >= 0, box.maxY <= CGFloat(h),
                   !occupied.contains(where: { $0.intersects(box.insetBy(dx: 0, dy: 0.1)) }) {
                    drawRect = candidate
                    break
                }
            }
            occupied.append(drawRect.insetBy(dx: 0, dy: -gap))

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
