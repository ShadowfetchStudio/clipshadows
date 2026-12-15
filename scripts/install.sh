#!/usr/bin/env bash
# Build ClipShadows in Release, sign it and install it as ${INSTALL_DIR:-/Applications}/ClipShadows.app.
#
# The new copy is assembled under a hidden staging name in the install folder, verified, and then
# swapped in. The previous copy is kept as ClipShadows.app.previous until the swap succeeds, so the
# Dock keeps pointing at the same path across updates. User data in ~/Library is never touched.
#
# Usage: scripts/install.sh [--force]
#   --force           replace the installed copy even while it is running
#   INSTALL_DIR       install folder (default /Applications)
#   BUILD_DIR         SwiftPM scratch folder (default .build in the repository)
#   CODESIGN_IDENTITY signing identity; default is an Apple Development identity for team MJ53Q33F9P,
#                     otherwise an ad-hoc signature
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
force=0
for argument in "$@"; do
    case "$argument" in
        --force) force=1 ;;
        -h|--help) sed -n '2,15p' "$0"; exit 0 ;;
        *) echo "Unknown option: $argument" >&2; exit 2 ;;
    esac
done

app_name="ClipShadows"
team="MJ53Q33F9P"
install_dir="${INSTALL_DIR:-/Applications}"
# Resolve links such as /tmp so the running-copy check matches the paths ps reports.
install_dir="$(cd "$install_dir" 2>/dev/null && pwd -P || echo "$install_dir")"
target="$install_dir/$app_name.app"
previous="$target.previous"
build_dir="${BUILD_DIR:-$PWD/.build}"

if [[ ! -d "$install_dir" ]]; then
    echo "The install folder $install_dir does not exist." >&2
    exit 1
fi

# Refuse to replace a running copy unless asked to.
# Compare resolved folders, because ps reports the path a process was started with.
running=""
while read -r pid command; do
    folder="$(cd "$(dirname "$command")" 2>/dev/null && pwd -P || true)"
    if [[ "$folder" == "$target/Contents/MacOS" ]]; then running="$running $pid"; fi
done < <(ps -axo pid=,comm= | grep "/$app_name.app/Contents/MacOS/" || true)
running="${running# }"
if [[ -n "$running" && "$force" -ne 1 ]]; then
    echo "$app_name is running from $target (process $running). Quit it first, or run again with --force." >&2
    exit 1
fi

echo "Building $app_name (Release)…"
swift build -c release --scratch-path "$build_dir"
binary="$(swift build -c release --scratch-path "$build_dir" --show-bin-path)/$app_name"

stage="$(mktemp -d "$install_dir/.$app_name.installing.XXXXXX")"
restore() {
    # Put the previous copy back if the swap did not finish, then remove the staging folder.
    if [[ -d "$previous" && ! -e "$target" ]]; then mv "$previous" "$target" || true; fi
    rm -rf "$stage"
}
trap restore EXIT

bundle="$stage/$app_name.app"
mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources"
install -m 755 "$binary" "$bundle/Contents/MacOS/$app_name"
cp Resources/Info.plist "$bundle/Contents/"
cp Resources/AppIcon.icns "$bundle/Contents/Resources/"
plutil -lint "$bundle/Contents/Info.plist" >/dev/null

# The name in parentheses is the certificate's user ID. The team is the certificate's OU.
identity="${CODESIGN_IDENTITY:-}"
if [[ -z "$identity" ]]; then
    while IFS= read -r line; do
        hash="$(awk '{print $2}' <<<"$line")"
        name="$(awk -F'"' '{print $2}' <<<"$line")"
        subject="$(security find-certificate -c "$name" -p 2>/dev/null | openssl x509 -noout -subject 2>/dev/null || true)"
        if [[ "$subject" =~ OU[[:space:]]?=[[:space:]]?$team ]]; then identity="$hash"; break; fi
    done < <(security find-identity -v -p codesigning 2>/dev/null | grep '"Apple Development' || true)
fi
if [[ -z "$identity" ]]; then
    identity="-"
    echo "No Apple Development identity for team $team. Signing ad hoc." >&2
fi
if [[ "$identity" == "-" ]]; then echo "Signing ad hoc"; else echo "Signing with the Apple Development identity for team $team"; fi
codesign --force --options runtime --timestamp=none --sign "$identity" \
    --entitlements Resources/ClipShadows.entitlements "$bundle"
codesign --verify --deep --strict --verbose=2 "$bundle"

version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$bundle/Contents/Info.plist")"
build="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$bundle/Contents/Info.plist")"

# Swap: keep the old copy until the new one is in place.
rm -rf "$previous"
if [[ -e "$target" ]]; then mv "$target" "$previous"; fi
mv "$bundle" "$target"
rm -rf "$previous"
codesign --verify --deep --strict "$target"
echo "Installed $app_name $version ($build) at $target"
