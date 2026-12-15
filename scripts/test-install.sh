#!/usr/bin/env bash
# Exercise the actual installer and a forced final signature failure in a private fixture.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
base="${TMPDIR:-/tmp}"
scratch="$(mktemp -d "${base%/}/cs-install-test.XXXXXX")"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
export INSTALL_DIR="$scratch/Test Apps" CODESIGN_IDENTITY=- KEEP_ROLLBACK=0
mkdir -p "$INSTALL_DIR" "$scratch/bin" "$scratch/build"
CLIPSHADOWS_DIST="$scratch/build" scripts/build-app.sh release
export INSTALL_BUNDLE="$scratch/build/ClipShadows.app"
target="$INSTALL_DIR/ClipShadows.app"
mkdir "$target.previous"
touch "$target.previous/keep"
mkdir "$target"
touch "$target/keep"
if scripts/install.sh; then echo 'Unrelated app should have been refused' >&2; exit 1; fi
test -f "$target/keep"
mv "$target" "$scratch/other"
ln -s "$scratch/other" "$target"
if scripts/install.sh; then echo 'Target link should have been refused' >&2; exit 1; fi
test -L "$target"
unlink "$target"
env -u INSTALL_BUNDLE scripts/install.sh
scripts/install.sh
cmp "$INSTALL_BUNDLE/Contents/MacOS/ClipShadows" "$target/Contents/MacOS/ClipShadows"
old=$(stat -f %i "$target")
cat > "$scratch/bin/codesign" <<'INJECT'
#!/usr/bin/env bash
if [[ "$1" == --verify && "${!#}" == "$INSTALL_DIR/ClipShadows.app" && -d "$INSTALL_DIR/ClipShadows.app" ]]; then
    echo "Simulated post-install signature failure" >&2
    touch "$INSTALL_DIR/failure-reached"
    exit 1
fi
exec /usr/bin/codesign "$@"
INJECT
chmod +x "$scratch/bin/codesign"
if PATH="$scratch/bin:$PATH" scripts/install.sh; then
    echo 'The final verification failure should fail the installation' >&2
    exit 1
fi
test -f "$INSTALL_DIR/failure-reached"
if [[ "$(stat -f %i "$target")" != "$old" || ! -f "$target.previous/keep" ]]; then
    echo 'Rollback failed or unrelated previous directory was lost' >&2
    exit 1
fi
codesign --verify --deep --strict "$target"
scripts/install.sh
test "$(stat -f %i "$target")" != "$old"
shopt -s nullglob
copies=("$INSTALL_DIR"/ClipShadows-Rollback.*)
test "${#copies[@]}" = 0
old=$(stat -f %i "$target")
KEEP_ROLLBACK=1 scripts/install.sh
copies=("$INSTALL_DIR"/ClipShadows-Rollback.*/ClipShadows.app)
test "${#copies[@]}" = 1
test "$(stat -f %i "${copies[0]}")" = "$old"
test -f "$target.previous/keep"
touch "$INSTALL_BUNDLE/Contents/Resources/extra"
old=$(stat -f %i "$target")
if scripts/install.sh; then echo 'Modified input should have been refused' >&2; exit 1; fi
test "$(stat -f %i "$target")" = "$old"
echo "Fresh install, rollback, retention policy and damaged input checks passed."
