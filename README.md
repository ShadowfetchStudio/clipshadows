# ClipShadows

A native macOS video editor built with SwiftUI, AVFoundation, Core Image and Speech. Combine a video timeline, voice and music tracks, color adjustments and timed captions. Switch between landscape, portrait and square output.

## Build from source

Use macOS 15 or later with Xcode 16 or later and Swift 6. No third-party runtime dependencies are required.

```sh
swift test
CODESIGN_IDENTITY=- ./scripts/build-app.sh release
open dist/ClipShadows.app
```

The example uses an ad-hoc local signature. This repository provides source code. It does not distribute a notarized application.

## Your files

ClipShadows copies imported media into its library. By default, the library lives in `~/Library/Application Support/ClipShadows/ClipData`. Set `CLIPSHADOWS_ROOT` to choose a different parent directory. Builds launched from `dist/` also recognize an existing adjacent development library. Keep the whole library together when backing up.

Speech transcription requires local speech recognition support and permission. Media and project data are excluded from source control.

## Development

See the [workflow comparison](docs/Comparison.md), [pass log](docs/Passes.md) and [verification guide](AGENTS.md). This project is under active development. Keep your original recordings and check the exported movie before delivery.
