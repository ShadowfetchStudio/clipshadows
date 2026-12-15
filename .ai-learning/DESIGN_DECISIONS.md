# Design decisions

Most decisions are recorded per pass in [docs/Passes.md](../docs/Passes.md) and in [docs/Comparison.md](../docs/Comparison.md). Highlights:

- Times are `Double` seconds in the model and `CMTime` with timescale 60000 in compositions, exact for 24, 30 and 60 fps.
- Preview and export share one compositor and Rec. 709 pipeline.
- Exports never write the destination directly. They stage, decode-check, then commit, and refuse to replace a file that changed meanwhile.
- Projects are validated on every load and save. Packages contain only used media and are imported as fresh copies.
- Pass 024: a short picture track holds its nearest frame rather than being retimed, so sound and picture stay in sync. Gaps under 1 ms are still closed by scaling.
- Pass 025: an excerpt with no sound in range is delivered without an audio track rather than failing.
