import AVFoundation
import CoreImage
import Foundation
import Testing
@testable import ClipShadows

struct RenderTests {
    static func pixel(_ image: CIImage, x: Int, y: Int) -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: 4)
        ColorPipeline.sharedCIContext.render(image, toBitmap: &bytes, rowBytes: 4,
                                             bounds: CGRect(x: x, y: y, width: 1, height: 1),
                                             format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
        return bytes
    }

    @Test func correctCenterAndLetterbox() {
        let red = CIImage(color: .red).cropped(to: CGRect(x: 12, y: 4, width: 320, height: 180))
        let out = ColorPipeline.composeFrame(source: red, canvasSize: CGSize(width: 100, height: 100),
                                             transform: ClipTransform(fillMode: .aspectFit), clipGrade: .init(), masterGrade: .init())
        #expect(Self.pixel(out, x: 50, y: 50)[0] > 240)
        #expect(Self.pixel(out, x: 50, y: 98)[0] < 10)
        #expect(Self.pixel(out, x: 50, y: 2)[0] < 10)
    }

    @Test func centeredQuarterTurn() {
        let source = CIImage(color: .green).cropped(to: CGRect(x: 0, y: 0, width: 64, height: 64))
        let out = ColorPipeline.composeFrame(source: source, canvasSize: CGSize(width: 128, height: 128),
                                             transform: ClipTransform(rotationDegrees: 90),
                                             clipGrade: .init(), masterGrade: .init())
        #expect(Self.pixel(out, x: 64, y: 64)[1] > 220)
        #expect(Self.pixel(out, x: 6, y: 6)[1] > 220)
    }

    @Test func boundariesUseHalfOpenRanges() {
        let a = CaptionCue(id: UUID(), text: "A", startTime: 0, endTime: 1)
        let b = CaptionCue(id: UUID(), text: "B", startTime: 1, endTime: 2)
        var project = ClipProject()
        project.captions = [a, b]
        let steps = CompositionBuilder.instructions(project: project, layers: [], backgroundID: nil)
        #expect(steps.count == 2)
        #expect(steps.last?.captions == [b])
    }
}
