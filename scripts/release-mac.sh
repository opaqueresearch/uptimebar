#!/bin/bash
# Builds, signs, notarizes and packages the Mac app, one .dmg per chip:
#   src-tauri/target/release-mac/UptimeBar_<version>_{aarch64,x64}.dmg
#
#   scripts/release-mac.sh              full release; needs a clean checkout at tag v<version>
#   scripts/release-mac.sh --sign-only  signs and packages but skips notarization, for testing the build
#
# Needs a "Developer ID Application" certificate in the keychain and, for a full release, a saved notary sign-in.
# See docs/RELEASING.md. No credentials are read from, or written to, the repo.
set -euo pipefail
cd "$(dirname "$0")/.."

NOTARY_PROFILE="${NOTARY_PROFILE:-opaqueresearch}"
IDENTITY="Developer ID Application"
OUT=src-tauri/target/release-mac
SIGN_ONLY=0
case "${1:-}" in
  "") ;;
  --sign-only) SIGN_ONLY=1 ;;
  *) echo "usage: $0 [--sign-only]" >&2; exit 2 ;;
esac

die() { echo "error: $*" >&2; exit 1; }
step() { echo "==> $*"; }

VERSION=$(node -p 'require("./src-tauri/tauri.conf.json").version')
[ "$(node -p 'require("./package.json").version')" = "$VERSION" ] || die "package.json isn't at version $VERSION"
grep -qx "version = \"$VERSION\"" src-tauri/Cargo.toml || die "Cargo.toml isn't at version $VERSION"
security find-identity -v -p codesigning | grep "\"$IDENTITY" >/dev/null ||
  die "no valid \"$IDENTITY\" certificate in the keychain"
for target in aarch64-apple-darwin x86_64-apple-darwin; do
  rustup target list --installed | grep -x "$target" >/dev/null || die "run: rustup target add $target"
done
if [ "$SIGN_ONLY" = 0 ]; then
  [ -z "$(git status --porcelain)" ] || die "the checkout has uncommitted changes"
  git tag --points-at HEAD | grep -x "v$VERSION" >/dev/null || die "HEAD isn't tagged v$VERSION"
  xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" >/dev/null 2>&1 ||
    die "no working notary sign-in called \"$NOTARY_PROFILE\" (see docs/RELEASING.md)"
fi

# Notarizes one file; on refusal, prints Apple's reasons.
notarize() {
  local result id
  result=$(xcrun notarytool submit "$1" --keychain-profile "$NOTARY_PROFILE" --wait --output-format json) || true
  if ! grep -Eq '"status" *: *"Accepted"' <<<"$result"; then
    echo "$result" >&2
    id=$(sed -nE 's/.*"id" *: *"([^"]+)".*/\1/p' <<<"$result" | head -1)
    [ -z "$id" ] || xcrun notarytool log "$id" --keychain-profile "$NOTARY_PROFILE" >&2 || true
    die "Apple didn't accept $1"
  fi
}

# Tauri would notarize by itself if it found these. This script does it, with the sign-in from the keychain.
unset APPLE_ID APPLE_PASSWORD APPLE_TEAM_ID APPLE_API_ISSUER APPLE_API_KEY APPLE_API_KEY_PATH
unset APPLE_CERTIFICATE APPLE_CERTIFICATE_PASSWORD
export APPLE_SIGNING_IDENTITY="$IDENTITY"
# Rust puts source paths in the binary. Keep this Mac's home folder out of them.
export RUSTFLAGS="--remap-path-prefix=$HOME=/build"

rm -rf "$OUT"
mkdir -p "$OUT"
npm ci --silent

build() { # <rust target> <name used in the file>
  local stage="$OUT/stage-$2" dmg="$OUT/UptimeBar_${VERSION}_$2.dmg" app
  app="$stage/UptimeBar.app"

  step "Building and signing $VERSION for $2"
  npm run tauri -- build --target "$1" --bundles app -- --locked
  mkdir "$stage"
  ditto "src-tauri/target/$1/release/bundle/macos/UptimeBar.app" "$app"
  if grep -rqF "$HOME" "$app"; then die "the app contains this Mac's home folder path"; fi

  if [ "$SIGN_ONLY" = 0 ]; then
    # The app gets its own ticket, so it still opens offline once it's copied out of the disk image.
    step "Notarizing the app"
    ditto -c -k --keepParent "$app" "$OUT/notarize.zip"
    notarize "$OUT/notarize.zip"
    xcrun stapler staple -q "$app"
    rm "$OUT/notarize.zip"
  fi

  step "Packaging"
  ln -s /Applications "$stage/Applications"
  hdiutil create -quiet -volname UptimeBar -srcfolder "$stage" -format UDZO "$dmg"
  codesign --sign "$IDENTITY" --timestamp "$dmg"

  if [ "$SIGN_ONLY" = 0 ]; then
    step "Notarizing the disk image"
    notarize "$dmg"
    xcrun stapler staple -q "$dmg"
    scripts/check-mac-signing.sh "$dmg"
  else
    scripts/check-mac-signing.sh --sign-only "$dmg"
  fi
  rm -rf "$stage"
}

build aarch64-apple-darwin aarch64
build x86_64-apple-darwin x64

(cd "$OUT" && shasum -a 256 ./*.dmg)
echo "Built in $OUT"
if [ "$SIGN_ONLY" = 1 ]; then echo "NOT NOTARIZED: for testing only. macOS will block it on other Macs."; fi
