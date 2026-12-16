import Foundation
import Testing

/// A test that stops making progress must fail by name instead of holding the run open until
/// CI cancels the job. Swift Testing reports "Time limit was exceeded" against the test once the
/// limit passes. A test blocked inside a system call cannot be cancelled, so `scripts/ci-test.sh`
/// then samples and stops a run that still cannot finish.
extension Trait where Self == TimeLimitTrait {
    /// Every default test finishes within seconds on a developer Mac. A hosted runner ran simple
    /// tests about fifteen times slower, so three minutes leaves ample room. Set CS_TEST_MINUTES
    /// to raise it on an unusually slow machine.
    static var hangGuard: Self {
        .timeLimit(.minutes(max(1, Int(ProcessInfo.processInfo.environment["CS_TEST_MINUTES"] ?? "") ?? 3)))
    }
}
