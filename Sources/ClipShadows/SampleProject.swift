import AVFoundation
import CoreImage
import Foundation

extension EditorStore {
    func createSample() {
        guard !busy, flush() else { return }
        let directory = mediaDir
        beginTool("Creating a sample project…") {
            let sample = try await SampleProject.make(in: directory)
            try Task.checkCancellation()
            guard self.flush() else { return }
            self.makeProject(sample)
            if self.project.id == sample.id { self.statusBanner = "Sample ready. Press Space to play." }
        }
    }
}

/// Original, locally rendered practice material. No download or bundled media is needed.
enum SampleProject {
    static func make(in directory: URL) async throws -> ClipProject {
        var project = ClipProject()
        project.canvas = .hd1080p16x9
        project.fps = .fps24
        project.name = "Alpine Light"
        let names = ["Daybreak", "Blue Valley", "Last Light"]
        for (i, name) in names.enumerated() {
            try Task.checkCancellation()
            let filename = "\(UUID()).png"
            let url = directory.appending(path: filename)
            let image = landscape(scene: i, phase: 0.25, pixelScale: 2.25)
            guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) else { throw EditorError("No RGB color space available.") }
            try ColorPipeline.sharedCIContext.writePNGRepresentation(of: image, to: url, format: .RGBA8, colorSpace: colorSpace)
            let media = MediaAsset(id: UUID(), name: name, relativePath: filename, kind: .image, duration: 4,
                                   width: Int(image.extent.width), height: Int(image.extent.height),
                                   fps: 0, hasAudio: false, addedAt: .now)
            project.mediaPool.append(media)
            project.append(media)
            let zoom = ClipTransform(scale: 1.12, panX: i == 1 ? 0.05 : -0.05, panY: -0.04)
            project.clips[i].transform = i == 1 ? zoom : .init()
            project.clips[i].endTransform = i == 1 ? .init() : zoom
            if i > 0 {
                project.clips[i].transitionIn = .crossDissolve
                project.clips[i].transitionDuration = 0.6
            }
        }
        let track = try makeScore(in: directory)
        project.mediaPool.append(track)
        project.append(track, on: .audioMusic)
        project.clips[3].fadeIn = 0.3
        project.clips[3].fadeOut = 1.0
        project.markers = [TimelineMarker(time: 4, name: "Valley"), TimelineMarker(time: 8, name: "Sunset")]
        project.captions = [
            CaptionCue(id: UUID(), text: "Alpine Light", startTime: 0, endTime: 3.5, style: .minimalCinema,
                       yPosition: 0.78, fontSize: 76),
            CaptionCue(id: UUID(), text: "Above the water", startTime: 4.65, endTime: 7.6, style: .minimalCinema),
            CaptionCue(id: UUID(), text: "The last rays of the day", startTime: 8.7, endTime: 11.5, style: .minimalCinema)
        ]
        return project
    }

    /// Draw the mountain layers in a common 1024 by 576 coordinate system.
    static func landscape(scene: Int, phase: Double, pixelScale: Double = 1) -> CIImage {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let width = Int(1024 * pixelScale)
        let height = Int(576 * pixelScale)
        guard let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            return CIImage(color: .black).cropped(to: CGRect(x: 0, y: 0, width: width, height: height))
        }
        ctx.scaleBy(x: pixelScale, y: pixelScale)
        func color(_ hex: Int, alpha: Double = 1) -> CGColor {
            CGColor(red: CGFloat(hex >> 16) / 255, green: CGFloat(hex >> 8 & 255) / 255,
                    blue: CGFloat(hex & 255) / 255, alpha: alpha)
        }
        func gradient(_ colors: [Int], start: Double, end: Double) {
            guard let fill = CGGradient(colorsSpace: space, colors: colors.map { color($0) } as CFArray, locations: nil) else { return }
            ctx.drawLinearGradient(fill, start: CGPoint(x: 0, y: start), end: CGPoint(x: 0, y: end), options: [])
        }
        func noise(_ n: Double) -> Double {
            let value = sin(n * 37.765 + Double(scene) * 49) * 8402.713
            return value - floor(value)
        }
        let horizon = 196.0
        let sun = [658.0, 330.0, 550.0][scene] + phase * 9
        let sky = [[0xffdc90, 0xff9370, 0xa35d83, 0x394a78],
                   [0xffdfc3, 0x98cbdc, 0x5990be, 0x274576],
                   [0xff9e66, 0xce4a64, 0x713d80, 0x23274e]][scene]
        let mountains = [[0xc76a6f, 0x965777, 0x644871, 0x413b60, 0x232a48],
                         [0x8ca5c6, 0x5f83a8, 0x386385, 0x20455f, 0x112b3d],
                         [0xbc4c63, 0x8e4168, 0x5c345f, 0x362951, 0x1c1e3b]][scene]
        gradient(sky, start: horizon, end: 576)
        let sunY = [356.0 + phase * 24, 405.0 + phase * 11, 325.0 - phase * 38][scene]
        let sunPoint = CGPoint(x: sun, y: sunY)
        if let glow = CGGradient(colorsSpace: space, colors: [color(0xffe29d, alpha: 0.86),
                                                                color(0xffac75, alpha: 0)] as CFArray, locations: nil) {
            ctx.drawRadialGradient(glow, startCenter: sunPoint, startRadius: 0, endCenter: sunPoint, endRadius: 284, options: [])
        }
        if scene != 1 {
            ctx.setFillColor(color(0xfff2b8))
            ctx.fillEllipse(in: CGRect(x: sun - 49, y: sunY - 49, width: 98, height: 98))
        }
        for n in 0..<42 {
            let index = Double(n)
            ctx.setFillColor(color(0xffdec2, alpha: 0.09 + noise(index + 12) * 0.11))
            let x = noise(index) * 1220 - 180 + phase * (10 + noise(index + 64) * 22)
            let y = 313 + pow(noise(index + 20), 1.7) * 220
            ctx.fillEllipse(in: CGRect(x: x, y: y, width: 28 + noise(index + 78) * 244, height: 0.5 + noise(index + 18) * 4))
        }

        func ridge(_ x: Double, layer: Int) -> Double {
            let l = Double(layer)
            let t = x + Double(scene) * 381 + phase * (1.5 + 4 * l)
            let sides = min(1, abs(x - sun) / 420)
            let low = 23 * cos(t / 62 + l * 2) + 12 * sin(t / 20 + l) + 5 * sin(t / 6.7)
            let high = 4 * sin(t / 3 + l * 2) + 1.9 * cos(t * 1.1)
            return horizon + 115 - l * 40 + (116 + l * 5) * sides + low + high
        }
        for (layer, tone) in mountains.enumerated() {
            ctx.setFillColor(color(tone))
            ctx.beginPath()
            ctx.move(to: CGPoint(x: 0, y: horizon))
            for x in stride(from: 0.0, through: 1024.0, by: 2) {
                ctx.addLine(to: CGPoint(x: x, y: ridge(x, layer: layer)))
            }
            ctx.addLine(to: CGPoint(x: 1024, y: horizon))
            ctx.closePath()
            ctx.fillPath()
        }
        gradient([mountains[4], mountains[2], sky[1], sky[0]], start: 0, end: horizon)
        for n in 0..<560 {
            let nd = Double(n)
            let y = noise(nd * 4) * horizon
            let spread = 24 + (horizon - y) * 0.32
            let x = n < 230 ? sun + (noise(nd * 7) - 0.5) * spread * 2 : noise(nd * 7) * 1024
            let intensity = noise(nd * 11) * (0.5 + 0.5 * sin(nd + phase * 12))
            ctx.setFillColor(color(n < 230 ? 0xffecb3 : mountains[4], alpha: intensity * (n < 230 ? 0.85 : 0.32)))
            ctx.fill(CGRect(x: x, y: y, width: 2 + noise(nd * 3) * 54, height: 0.5 + noise(nd * 9) * 2.0))
        }
        // Vary the distance, crown and branch spacing of the two near shores.
        for side in 0...1 {
            let direction = side == 0 ? 1.0 : -1.0
            let edge = side == 0 ? 0.0 : 1024.0
            let length = (side == scene % 2 ? 425.0 : 258.0) + direction * phase * 22
            let base = side == 0 ? 80.0 : 55.0
            ctx.setFillColor(color(scene == 1 ? 0x0b2331 : 0x171c34))
            func shore(_ k: Double) -> CGPoint {
                CGPoint(x: edge + k * length * direction,
                        y: base + 148 * (1 - pow(k, 0.75)) + 14 * sin(18 * k) * (1 - k))
            }
            ctx.beginPath()
            ctx.move(to: CGPoint(x: edge, y: 0))
            for n in 0...200 { ctx.addLine(to: shore(Double(n) / 200)) }
            ctx.closePath()
            ctx.fillPath()
            for n in 0..<154 {
                let seed = Double(n + side * 230)
                let k = (Double(n) + noise(seed + 720)) / 154
                let trunk = shore(k)
                let tree = 2 + pow(1 - k, 1.6) * (15 + pow(noise(seed), 2.4) * 108)
                let radius = max(0.75, tree * (0.076 + 0.05 * noise(seed + 450)))
                let tiers = tree < 10 ? 1 : tree < 30 ? 4 : 9
                ctx.beginPath()
                ctx.move(to: CGPoint(x: trunk.x, y: trunk.y + tree))
                for branch in 1...tiers {
                    let depth = Double(branch) / Double(tiers)
                    let y = trunk.y + tree * (1 - depth)
                    let w = radius * (0.12 + 0.88 * depth) * (0.76 + 0.35 * noise(seed + Double(branch) * 3))
                    for sign in [-1.0, 1.0] {
                        ctx.move(to: CGPoint(x: trunk.x, y: y + tree * min(depth, 2.3 / Double(tiers))))
                        ctx.addLine(to: CGPoint(x: trunk.x + sign * w, y: y - 1.5))
                        ctx.addLine(to: CGPoint(x: trunk.x, y: y - 0.4))
                        ctx.closePath()
                    }
                }
                ctx.fillPath()
            }
        }
        guard let cg = ctx.makeImage() else { return CIImage(color: .black).cropped(to: CGRect(x: 0, y: 0, width: width, height: height)) }
        return CIImage(cgImage: cg)
    }

    private static func makeScore(in directory: URL) throws -> MediaAsset {
        let filename = "\(UUID()).wav"
        let rate = 44_100.0
        let frames = Int(rate * 12)
        guard let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames)),
              let data = buffer.floatChannelData?[0] else { throw EditorError("Cannot prepare the sample audio.") }
        let frequencies = [220.0, 329.63, 440, 493.88, 293.66, 440, 554.37, 440, 196, 293.66, 392, 329.63]
        buffer.frameLength = AVAudioFrameCount(frames)
        data.update(repeating: 0, count: frames)
        for (i, frequency) in frequencies.enumerated() {
            let offset = i * Int(rate)
            for frame in 0..<min(Int(rate * 3), frames - offset) {
                let time = Double(frame) / rate
                let amplitude = (1 - exp(-time * 18)) * exp(-time * 1.9)
                let angle = time * frequency * 2 * .pi
                data[offset + frame] += Float(0.23 * amplitude * (sin(angle) + 0.26 * sin(2.001 * angle)))
            }
        }
        let writer = try AVAudioFile(forWriting: directory.appending(path: filename), settings: format.settings)
        try writer.write(from: buffer)
        return MediaAsset(id: UUID(), name: "Lake Bells", relativePath: filename, kind: .audio, duration: 12,
                          width: 0, height: 0, fps: 0, hasAudio: true, addedAt: .now)
    }
}
