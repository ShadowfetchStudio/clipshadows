import AVFoundation
import Foundation
import Synchronization
import Testing
@testable import ClipShadows

/// AVFoundation's readers need a free Swift cooperative thread to make progress. A hosted runner
/// has three, and in run 49882418172 three parallel tests each blocked one inside
/// `copyNextSampleBuffer`, which stopped every reader, the export stall check and every time
/// limit. These tests leave three cooperative threads free, run one more reader than that, and
/// pass only if the work finishes while the other threads are still parked. Before the fix each
/// one waited until the parked threads gave up.
@Suite(.hangGuard, .serialized)
struct PoolTests {
    static let free = 3

    @Test func audioScansFinishWithThreeFreeCooperativeThreads() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let sound = try (0...Self.free).map { fixture.root.appending(path: try fixture.tone("pool-\($0)", duration: 2).relativePath) }
        let pool = CooperativePool.occupy(leaving: Self.free)
        defer { pool.release() }
        let clock = ContinuousClock()
        let began = clock.now
        try await withThrowingTaskGroup(of: AudioAnalysis.self) { group in
            for url in sound { group.addTask { try await AudioAnalysis.scan(url, start: 0, end: 2) } }
            for try await analysis in group { #expect((analysis.peaks.max() ?? 0) > 0.4) }
        }
        let elapsed = began.duration(to: clock.now)
        let held = pool.release()
        print("Pool: \(sound.count) scans with \(pool.parked) cooperative threads parked: \(elapsed)")
        #expect(held, "The scans finished only after the parked threads gave up")
    }

    /// The timeline asks for one waveform per source on screen, each in its own task, so a project
    /// with as many sources as the Mac has cores filled the pool the same way.
    @Test func timelineWaveformsFinishWithThreeFreeCooperativeThreads() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let sounds = try (0...Self.free).map { try fixture.tone("pool-wave-\($0)", duration: 2) }
        let pool = CooperativePool.occupy(leaving: Self.free)
        defer { pool.release() }
        let clock = ContinuousClock()
        let began = clock.now
        try await withThrowingTaskGroup(of: [Float].self) { group in
            for sound in sounds {
                let url = fixture.root.appending(path: sound.relativePath)
                group.addTask { try await MediaPreviews.shared.waveform(for: sound, url: url) }
            }
            for try await peaks in group { #expect((peaks.max() ?? 0) > 0.4) }
        }
        let elapsed = began.duration(to: clock.now)
        let held = pool.release()
        print("Pool: \(sounds.count) timeline waveforms with \(pool.parked) cooperative threads parked: \(elapsed)")
        #expect(held, "The waveforms finished only after the parked threads gave up")
    }

    @Test func stalledExportEndsWithThreeFreeCooperativeThreads() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let cue = CaptionCue(id: UUID(), text: "HOLD", startTime: 0, endTime: 1, style: .cleanBox, yPosition: 0.5)
        var project = ClipProject()
        project.captions = [cue]
        let source = project
        let tone = try fixture.tone("pool-sound", duration: 2)
        let sound = fixture.root.appending(path: tone.relativePath)
        VideoCompositor.heldCaptions.withLock { _ = $0.insert(cue.id) }
        defer { VideoCompositor.heldCaptions.withLock { _ = $0.remove(cue.id) } }
        let url = fixture.root.appending(path: "held.mp4")
        let pool = CooperativePool.occupy(leaving: Self.free)
        defer { pool.release() }
        let clock = ContinuousClock()
        let began = clock.now
        // The held export never gets a frame. The scans take the remaining free threads.
        try await withThrowingTaskGroup(of: Void.self) { group in
            group.addTask {
                await #expect(throws: EditorError.self) {
                    try await HardwareExporter.export(project: source, resolveURL: { _ in nil }, codec: .h264, canvas: .square1x1,
                                                      fps: .fps24, destinationURL: url, stallLimit: .seconds(2)) { _, _ in }
                }
            }
            for _ in 0..<Self.free { group.addTask { _ = try await AudioAnalysis.scan(sound, start: 0, end: 2) } }
            try await group.waitForAll()
        }
        let elapsed = began.duration(to: clock.now)
        let held = pool.release()
        print("Pool: two-second stall check beside \(Self.free) scans with \(pool.parked) cooperative threads parked: \(elapsed)")
        #expect(held, "The stall check ran only after the parked threads gave up")
        #expect(try FileManager.default.contentsOfDirectory(atPath: fixture.root.path) == [tone.relativePath])
    }

    @Test func exportAndScansShareThreeFreeCooperativeThreads() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let video = try await fixture.video("pool", color: .blue, frames: 12)
        let tone = try fixture.tone("pool-sound", duration: 2)
        var project = ClipProject()
        project.mediaPool = [video, tone]
        project.append(video)
        project.append(tone)
        let resolve = fixture.resolver(project)
        let source = project
        let sound = fixture.root.appending(path: tone.relativePath)
        let url = fixture.root.appending(path: "shared.mp4")
        let pool = CooperativePool.occupy(leaving: Self.free)
        defer { pool.release() }
        let clock = ContinuousClock()
        let began = clock.now
        // As in the hosted run: one export and audio scans, here one more reader than free threads.
        try await withThrowingTaskGroup(of: Void.self) { group in
            group.addTask {
                try await HardwareExporter.export(project: source, resolveURL: resolve, codec: .h264, canvas: .square1x1,
                                                  fps: .fps24, destinationURL: url) { _, _ in }
            }
            for _ in 0..<Self.free { group.addTask { _ = try await AudioAnalysis.scan(sound, start: 0, end: 2) } }
            try await group.waitForAll()
        }
        let elapsed = began.duration(to: clock.now)
        let held = pool.release()
        print("Pool: export and \(Self.free) scans with \(pool.parked) cooperative threads parked: \(elapsed)")
        #expect(held, "The export and scans finished only after the parked threads gave up")
        let movie = AVURLAsset(url: url)
        #expect(try await movie.loadTracks(withMediaType: .audio).count == 1)
        #expect(abs(try await movie.load(.duration).seconds - source.totalDuration) < 0.05)
    }

    @Test func backgroundMovieRecoversIfTempFileIsRemoved() async throws {
        let first = try await BackgroundMovie.shared.url()
        #expect(FileManager.default.fileExists(atPath: first.path))
        try FileManager.default.removeItem(at: first)
        async let a = BackgroundMovie.shared.url()
        async let b = BackgroundMovie.shared.url()
        let (urlA, urlB) = try await (a, b)
        #expect(FileManager.default.fileExists(atPath: urlA.path))
        #expect(urlA == urlB)
    }
}

/// Parks Swift cooperative threads in a blocking wait, so a test on a 12-core Mac sees as few free
/// threads as a hosted runner. Parked threads let go when released, or give up after `seconds`,
/// so a regression fails instead of holding the run forever.
final class CooperativePool: Sendable {
    private let gate = DispatchSemaphore(value: 0)
    private let open = Mutex(true)
    private let gaveUp = Mutex(0)
    let parked: Int

    /// Free cooperative threads in this process: one per processor, less any parked for the whole
    /// run by CS_POOL_THREADS.
    static var available: Int { processLimit ?? ProcessInfo.processInfo.activeProcessorCount }

    /// Two minutes is well past the slowest passing run (35 seconds with one thread for the whole
    /// suite) and inside the three-minute test limit.
    static func occupy(leaving free: Int, seconds: Double = 120) -> CooperativePool {
        CooperativePool(parking: max(0, available - free), seconds: seconds)
    }

    private init(parking count: Int, seconds: Double) {
        parked = count
        let started = DispatchSemaphore(value: 0)
        for _ in 0..<count {
            Task.detached { [self] in
                started.signal()
                if !blockingWait(gate, seconds: seconds) { gaveUp.withLock { $0 += 1 } }
            }
        }
        // Return once they hold their threads. Other tests can delay that; give up after ten seconds.
        for _ in 0..<count where !blockingWait(started, seconds: 10) { break }
    }

    /// Lets the parked threads go. Returns true if none had given up first, so work that finished
    /// before this call ran without them. Later calls do nothing and return true.
    @discardableResult func release() -> Bool {
        guard open.withLock({ was in defer { was = false }; return was }) else { return true }
        let held = gaveUp.withLock { $0 == 0 }
        for _ in 0..<parked { gate.signal() }
        return held
    }

    /// CS_POOL_THREADS=3 leaves three cooperative threads for the whole run, like a hosted runner.
    /// Fixture() applies it the first time a test creates one.
    static let processLimit: Int? = {
        guard let limit = Int(ProcessInfo.processInfo.environment["CS_POOL_THREADS"] ?? ""),
              limit >= 1, limit < ProcessInfo.processInfo.activeProcessorCount else { return nil }
        _ = CooperativePool(parking: ProcessInfo.processInfo.activeProcessorCount - limit, seconds: .infinity)
        print("Cooperative pool limited to \(limit) of \(ProcessInfo.processInfo.activeProcessorCount) threads")
        return limit
    }()
}

private func blockingWait(_ semaphore: DispatchSemaphore, seconds: Double) -> Bool {
    semaphore.wait(timeout: seconds.isFinite ? .now() + seconds : .distantFuture) == .success
}
