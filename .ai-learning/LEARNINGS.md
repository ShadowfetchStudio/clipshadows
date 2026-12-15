# Learnings

- `AVAssetTrack.timeRange` of a picture track can be shorter than the asset duration that becomes `MediaAsset.duration`. Never scale the intersection to the full clip length. Place it at its offset and hold the nearest frame (pass 024).
- `AVAssetReaderAudioMixOutput` emits nothing for a reader window that lies wholly outside a track's media, so the writer produces no audio track. Choose audio tracks by their segments in the window (pass 025).
- A missing source frame in `VideoCompositor` throws and fails the whole render. Every movie layer must have media across its full instruction range.
- `AVAssetExportSession` passthrough of a generated composition failed with -12780 in tests. Use `Fixture.camera` (`AVAssetWriter`) to build multi-track fixtures.
- `pass.py record` attributes every uncommitted change to the pass. Commit each pass before starting the next, or move later edits aside.
- `pass.py` runs `swift test` in the repository `.build`. For ad hoc runs use `--scratch-path` outside the repo so the two builds do not contend.
