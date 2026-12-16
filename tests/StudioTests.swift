import AppKit
import SwiftUI
import Testing
@testable import ClipShadows

@Suite(.serialized, .hangGuard)
struct StudioTests {
    @Test @MainActor func laneContentIgnoresPlaybackButTracksEdits() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let store = EditorStore(root: fixture.root, previewEnabled: false)
        store.makeProject(Fixture.project(count: 1000))
        let initial = TimelineLaneState(store)
        store.seek(to: 28)
        store.togglePlay()
        #expect(initial == TimelineLaneState(store))
        store.pause()
        store.selectClip(store.project.clips[2].id)
        let selected = TimelineLaneState(store)
        #expect(selected != initial)
        store.selectedClip?.name = "Changed"
        #expect(selected != TimelineLaneState(store))
        store.undoManager.undo()
        #expect(TimelineLaneState(store).clips == selected.clips)
        store.insertCaption()
        #expect(TimelineLaneState(store).captions.count == 1)
    }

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

    /// Opt in to measure AppKit layout work on the local Mac. Synthetic cuts have no decoder load.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["CS_LAYOUT_PROBE"] == "1"))
    @MainActor func editingWhileFitted() async throws {
        // CS_LAYOUT_COUNTS=1000,5000 measures other sizes without the slow-host cutoff.
        let custom = ProcessInfo.processInfo.environment["CS_LAYOUT_COUNTS"]?.split(separator: ",").compactMap { Int($0) }
        for n in custom ?? [30, 180, 500, 1000] {
            try Task.checkCancellation()
            let fixture = try Fixture()
            defer { fixture.cleanUp() }
            let store = EditorStore(root: fixture.root, previewEnabled: false)
            let project = Fixture.project(count: n)
            store.makeProject(project)
            let start = ProcessInfo.processInfo.systemUptime
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1040, height: 620),
                                  styleMask: [.titled, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.alphaValue = 0
            window.ignoresMouseEvents = true
            defer { window.close() }
            let hosting = NSHostingView(rootView: ClipShadowsRootView().environmentObject(store))
            window.contentView = hosting
            window.orderFrontRegardless()
            hosting.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(300))
            let now = ProcessInfo.processInfo.systemUptime
            print("Layout ready", n)
            var times = [Double]()
            let seeks = Int(ProcessInfo.processInfo.environment["CS_LAYOUT_SEEKS"] ?? "") ?? 12
            for i in 1...max(12, seeks) {
                let t = ProcessInfo.processInfo.systemUptime
                store.seek(to: Double(i % 12 == 0 ? 24 : (i % 12) * 2))
                hosting.layoutSubtreeIfNeeded()
                times.append(1000 * (ProcessInfo.processInfo.systemUptime - t))
                try await Task.sleep(for: .milliseconds(20))
            }
            let end = ProcessInfo.processInfo.systemUptime
            print("Load", n, "initial including 300ms", now-start, "\(times.count) seeks elapsed", end-now, "times median", times.sorted()[times.count / 2], "max", times.max() ?? 0)
            #expect(store.playhead == 24)
            #expect(store.project.clips.count == n)
            try #require(custom != nil || end - start <= 12, "Stopped before increasing the clip count on a slow host")
        }
    }
}
