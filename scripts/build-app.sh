#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
config="${1:-release}"
case "$config" in
    debug|release) ;;
    *) echo "Usage: $0 [debug|release]" >&2; exit 2 ;;
esac

swift build -c "$config"
bin_dir="$(swift build -c "$config" --show-bin-path)"
output_dir="${CLIPSHADOWS_DIST:-$PWD/dist}"
mkdir -p "$output_dir"
stage="$(mktemp -d "$output_dir/.build-app.XXXXXXXX")"
app="$stage/ClipShadows.app"
previous="$stage/previous.app"
cleanup() {
    if [[ -d "$previous" && ! -e "$output_dir/ClipShadows.app" ]]; then
        mv "$previous" "$output_dir/ClipShadows.app" || return 1
    fi
    rm -rf "$stage"
}
trap cleanup EXIT

mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
install -m 755 "$bin_dir/ClipShadows" "$app/Contents/MacOS/ClipShadows"
cp Resources/Info.plist "$app/Contents/"
cp Resources/AppIcon.icns "$app/Contents/Resources/"
plutil -lint "$app/Contents/Info.plist" Resources/ClipShadows.entitlements

identity="${CODESIGN_IDENTITY:-}"
if [[ -z "$identity" ]]; then
    identity="$(security find-identity -v -p codesigning 2>/dev/null | awk -F'"' '/Apple Development/ && !found {print $2; found=1}' || true)"
fi
if [[ -z "$identity" ]]; then
    identity="-"
    echo "No Apple Development signing identity available. Using an ad-hoc signature." >&2
fi

codesign --force --options runtime --sign "$identity" --entitlements Resources/ClipShadows.entitlements "$app"
codesign --verify --deep --strict --verbose=2 "$app"

if [[ -e "$output_dir/ClipShadows.app" ]]; then mv "$output_dir/ClipShadows.app" "$previous"; fi
mv "$app" "$output_dir/ClipShadows.app"
echo "Built $output_dir/ClipShadows.app"
