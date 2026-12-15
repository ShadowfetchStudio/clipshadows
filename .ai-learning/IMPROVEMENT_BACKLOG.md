# Improvement backlog

Ordered by value. Verify each against the code before starting.

1. Move autosave off the main actor while keeping the on-quit save synchronous and the conflict check (KNOWN_ISSUES 1). Measure with a 1,000-clip project first.
2. A person should check the new layout on screen: the 1040 × 620 minimum, sidebar and inspector toggles, Increase Contrast, VoiceOver order through the timeline, and Full Keyboard Access. Offscreen renders cannot show focus rings or the selected segment of glass controls.
3. Reverse playback: test `canPlayReverse` on real H.264/HEVC sources; if false is common, decode a reverse cache for J at 1×.
4. Hold-K-and-tap-J/L for single-frame shuttle steps (onKeyPress with phases on the timeline).
5. Developer ID signing, notarization and stapling in `scripts/install.sh` or a release script.
6. Profile sustained 4K playback with real long-form sources (carried over since pass 018).
7. Liquid Glass: only the system toolbar uses it today. Consider `.glassEffect()` for the transport bar on macOS 26+ with the material fallback, keeping glass off the picture.
