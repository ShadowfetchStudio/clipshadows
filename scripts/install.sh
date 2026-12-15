#!/usr/bin/env bash
# Build ClipShadows in Release, sign it and install it as ${INSTALL_DIR:-/Applications}/ClipShadows.app.
#
# INSTALL_BUNDLE may name the verified build of this revision. Otherwise build and sign
# locally. Keep the current app until the installed copy passes final signature verification.
# Set KEEP_ROLLBACK=1 for post-install testing. User data in ~/Library is never touched.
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
keep="${KEEP_ROLLBACK:-0}"
if [[ "$keep" != 0 && "$keep" != 1 ]]; then echo 'KEEP_ROLLBACK must be 0 or 1.' >&2; exit 2; fi
build_dir="${BUILD_DIR:-$PWD/.build}"

if [[ ! -d "$install_dir" ]]; then
    echo "The install folder $install_dir does not exist." >&2
    exit 1
fi

# Refuse to replace a running copy unless asked to.
# Compare resolved folders, because ps reports the path a process was started with.
check_target() {
    if [[ -L "$target" ]] || { [[ -e "$target" ]] && [[ ! -d "$target" ||
        "$(plutil -extract CFBundleIdentifier raw -o - "$target/Contents/Info.plist" 2>/dev/null || true)" != "com.shadowfetch.clipshadows" ]]; }; then
        echo "Refusing to replace an unrelated app or link at $target." >&2
        exit 1
    fi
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
}
check_target

stage="$(mktemp -d "$install_dir/.$app_name.installing.XXXXXX")"
bundle="$stage/$app_name.app"
backup=""
verified=0
staged_id=""
restore() {
    local result=$?
    if [[ "$verified" == 0 ]]; then
        # Only move our own new copy out of the way, never an unexpected destination.
        if [[ -n "$staged_id" && ! -e "$bundle" && -d "$target" &&
              "$(stat -f '%d:%i' "$target")" == "$staged_id" ]]; then
            mv "$target" "$bundle" || { echo "Could not move the failed install aside. Check $backup" >&2; exit 1; }
        fi
        if [[ -n "$backup" && -d "$backup/$app_name.app" ]]; then
            if [[ -e "$target" || -L "$target" ]] || ! mv "$backup/$app_name.app" "$target"; then
                echo "Previous copy preserved at $backup/$app_name.app" >&2
                exit 1
            fi
        fi
    fi
    if [[ -n "$backup" ]]; then
        if [[ "$verified" == 1 && "$keep" == 1 ]]; then
            echo "Rollback copy: $backup/$app_name.app"
        else
            rm -rf "$backup"
        fi
    fi
    rm -rf "$stage"
    exit "$result"
}
trap restore EXIT

if [[ -n "${INSTALL_BUNDLE:-}" ]]; then
    if [[ ! -d "$INSTALL_BUNDLE" || -L "$INSTALL_BUNDLE" ]]; then
        echo "Expected a signed ClipShadows app bundle." >&2
        exit 1
    fi
    codesign --verify --deep --strict "$INSTALL_BUNDLE"
    cmp Resources/Info.plist "$INSTALL_BUNDLE/Contents/Info.plist"
    cmp Resources/AppIcon.icns "$INSTALL_BUNDLE/Contents/Resources/AppIcon.icns"
    ditto "$INSTALL_BUNDLE" "$bundle"
    cmp "$INSTALL_BUNDLE/Contents/MacOS/$app_name" "$bundle/Contents/MacOS/$app_name"
else
    echo "Building $app_name (Release)…"
    swift build -c release --scratch-path "$build_dir"
    binary="$(swift build -c release --scratch-path "$build_dir" --show-bin-path)/$app_name"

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
fi
codesign --verify --deep --strict --verbose=2 "$bundle"

version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$bundle/Contents/Info.plist")"
build="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$bundle/Contents/Info.plist")"

# Check again after the potentially long build and use an exclusive rollback directory.
check_target
if [[ -e "$target" ]]; then
    backup="$(mktemp -d "$install_dir/$app_name-Rollback.XXXXXX")"
    mv "$target" "$backup/$app_name.app"
fi
staged_id="$(stat -f '%d:%i' "$bundle")"
[[ ! -e "$target" && ! -L "$target" ]]
mv "$bundle" "$target"
[[ "$(stat -f '%d:%i' "$target")" == "$staged_id" ]]
codesign --verify --deep --strict "$target"
verified=1
echo "Installed $app_name $version ($build) at $target"
