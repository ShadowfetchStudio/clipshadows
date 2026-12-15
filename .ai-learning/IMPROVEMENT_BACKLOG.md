# Improvement backlog

Ordered by value. Verify each against the code before starting.

1. Sweep stale `.import-*` staging in the library media folder at launch, with protection for an import that is still running. Consider recoverable names for export staging (KNOWN_ISSUES 1).
2. Snap export ranges to the export frame grid and cover a cross-rate range (30 fps marks exported at 24 fps) with a decode test (KNOWN_ISSUES 2).
3. Add a fixture whose picture starts after its sound to test the held head frame from pass 024, including a dissolve into and out of such a clip.
4. Decide on a silent audio track for picture-only excerpts in paired social exports.
5. Profile sustained 4K playback with real long-form sources (carried over from passes 018 to 023).
6. Release work: license, versioning policy, Developer ID signing, notarization and stapling.
