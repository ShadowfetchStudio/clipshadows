# Improvement backlog

Ordered by value. Verify each against the code before starting.

1. Test two writers on a shared disposable project. Evaluate coordination across revision check and replacement without delaying single-window editing.
2. Check VoiceOver order, Full Keyboard Access, Increase Contrast and Reduce Transparency at compact size. Exercise a mounted full test volume on a host that permits it.
3. Reverse playback: test `canPlayReverse` on real H.264/HEVC sources; if false is common, decode a reverse cache for J at 1×.
4. Hold-K-and-tap-J/L for single-frame shuttle steps (onKeyPress with phases on the timeline).
5. Developer ID signing, notarization and stapling in `scripts/install.sh` or a release script.
6. Profile sustained 4K playback with real long-form sources (carried over since pass 018).
7. Measure visible-lane rendering during continuous scrubbing. Keep the existing native chrome unless a change improves reading or interaction.
