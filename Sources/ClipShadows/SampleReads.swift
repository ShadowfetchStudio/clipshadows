import AVFoundation
import Synchronization

/// Runs blocking `AVAssetReaderOutput.copyNextSampleBuffer` calls on a serial dispatch queue,
/// never on a Swift cooperative thread.
///
/// AVFoundation's readers need a free cooperative thread to make progress. On macOS 27 a reader on
/// a plain thread delivered nothing while every cooperative thread was blocked, and finished as
/// soon as one was released. The pool has one thread per processor, three on a hosted CI runner,
/// so a synchronous read on a cooperative thread deadlocks once that many reads wait together.
/// A serial queue gets its own thread, and the caller suspends until the sample arrives.
final class SampleReads: @unchecked Sendable {
    private let queue: DispatchQueue

    init(_ label: String) {
        queue = DispatchQueue(label: "studio.clipshadows.reads.\(label)", qos: .userInitiated)
    }

    /// Starts `reader` on the read queue so blocking AVFoundation setup stays off the cooperative pool.
    nonisolated(nonsending) func start(_ reader: AVAssetReader) async -> Bool {
        let reader = Unchecked(reader)
        return await withCheckedContinuation { continuation in
            queue.async { continuation.resume(returning: reader.value.startReading()) }
        }
    }

    /// The next sample, or nil at the end or once the reader stops. Calls for one reader must not
    /// overlap; each read finishes before the caller can ask for the next. The caller keeps its own
    /// isolation, so an output owned by the main actor can be read from there.
    nonisolated(nonsending) func next(_ output: AVAssetReaderOutput) async -> CMSampleBuffer? {
        let output = Unchecked(output)
        return await withCheckedContinuation { (continuation: CheckedContinuation<Unchecked<CMSampleBuffer?>, Never>) in
            queue.async { continuation.resume(returning: Unchecked(output.value.copyNextSampleBuffer())) }
        }.value
    }
}

/// Cancels a reader when no sample has arrived for `limit`, or when its task is cancelled. Either
/// makes a blocked `copyNextSampleBuffer` return. The check runs on a dispatch timer, so it fires
/// even when every cooperative thread is busy.
final class ReaderWatch: @unchecked Sendable {
    private static let watchQueue = DispatchQueue(label: "studio.clipshadows.reader-watch", qos: .utility)
    // AVAssetReader is not Sendable. Only cancelReading() is called from the timer or a canceller.
    private let reader: AVAssetReader
    private let state: Mutex<(last: ContinuousClock.Instant, happened: Bool)>
    private let timer: DispatchSourceTimer

    init(reader: AVAssetReader, limit: Duration) {
        self.reader = reader
        state = Mutex((last: .now, happened: false))
        timer = DispatchSource.makeTimerSource(queue: Self.watchQueue)
        let poll = min(.seconds(1), limit / 4)
        let interval = DispatchTimeInterval.nanoseconds(Int(poll / .nanoseconds(1)))
        timer.schedule(deadline: .now() + interval, repeating: interval, leeway: .milliseconds(50))
        timer.setEventHandler { [weak self] in self?.check(limit) }
        timer.resume()
    }

    deinit { timer.cancel() }

    private func check(_ limit: Duration) {
        let stalled = state.withLock { state in
            if !state.happened, state.last.duration(to: .now) >= limit { state.happened = true }
            return state.happened
        }
        guard stalled else { return }
        timer.cancel()
        reader.cancelReading()
    }

    var happened: Bool { state.withLock { $0.happened } }
    func progressed() { state.withLock { $0.last = .now } }
    func release() { reader.cancelReading() }
    func stop() { timer.cancel() }
}

/// Carries a value that is used by one party at a time across the read queue boundary.
private struct Unchecked<Value>: @unchecked Sendable {
    let value: Value
    init(_ value: Value) { self.value = value }
}
