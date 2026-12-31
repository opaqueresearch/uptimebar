#!/bin/bash
# Checks that a .dmg and the app inside it are signed with a Developer ID, and that the app uses the hardened
# runtime. Unless --sign-only is given, also checks Apple's notarization tickets and Gatekeeper's verdict.
# Usage: scripts/check-mac-signing.sh [--sign-only] <file.dmg>
set -euo pipefail

sign_only=0
if [ "${1:-}" = --sign-only ]; then sign_only=1; shift; fi
dmg="$1"
mount="$(mktemp -d)"
trap 'hdiutil detach -quiet "$mount" || true; rmdir "$mount" 2>/dev/null || true' EXIT
hdiutil attach -quiet -nobrowse -readonly -mountpoint "$mount" "$dmg"
app="$mount/UptimeBar.app"

fail() { echo "FAIL: $1" >&2; exit 1; }

codesign --verify --strict "$dmg" || fail "the disk image's signature is not valid"
dmg_info="$(codesign -dvv "$dmg" 2>&1)"
grep -q '^Authority=Developer ID Application:' <<<"$dmg_info" || fail "the disk image is not signed with a Developer ID"
codesign --verify --deep --strict "$app" || fail "the signature is not valid"
info="$(codesign -dvv "$app" 2>&1)"
grep -q '^Authority=Developer ID Application:' <<<"$info" || fail "not signed with a Developer ID"
grep -Eq '^CodeDirectory .*flags=.*runtime' <<<"$info" || fail "the hardened runtime is off"
grep -q '^Timestamp=' <<<"$info" || fail "no secure timestamp"
echo "Signature OK"
if [ "$sign_only" = 1 ]; then exit 0; fi

xcrun stapler validate -q "$app" || fail "no notarization ticket is attached to the app"
xcrun stapler validate -q "$dmg" || fail "no notarization ticket is attached to the disk image"
spctl --assess --type execute "$app" || fail "Gatekeeper would block the app"
spctl --assess --type open --context context:primary-signature "$dmg" || fail "Gatekeeper would block the disk image"
echo "Notarization OK"
