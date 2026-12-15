import AppKit
import SwiftUI
import Testing
@testable import ClipShadows

struct StudioTests {
    @Test func firstFrameMarkerIsVisible() {
        let view = TimelineViewport(left: 0, width: 920, zoom: 100)
        #expect(view.visible(0, 0))
        #expect(!view.visible(24, 24))
        #expect(!view.visible(-2, 0))
    }

    @Test @MainActor func trackTextHasContrastForLongSessions() throws {
        for track in TrackKind.allCases {
            let color = try #require(NSColor(track.color).usingColorSpace(.sRGB))
            func linear(_ c: CGFloat) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
            let y = 0.2126 * linear(color.redComponent) + 0.7152 * linear(color.greenComponent) + 0.0722 * linear(color.blueComponent)
            let contrast = 1.05 / (y + 0.05)
            #expect(contrast >= 5.5, "White labels on \(track) have ratio \(contrast)")
        }
    }
}
