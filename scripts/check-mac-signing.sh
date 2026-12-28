#!/bin/bash
# Checks that the app inside a .dmg is signed with a Developer ID, uses the
# hardened runtime, carries Apple's notarization ticket and passes Gatekeeper.
# Usage: scripts/check-mac-signing.sh <file.dmg>
set -euo pipefail

dmg="$1"
mount="$(mktemp -d)"
trap 'hdiutil detach -quiet "$mount" || true; rmdir "$mount" 2>/dev/null || true' EXIT
hdiutil attach -quiet -nobrowse -readonly -mountpoint "$mount" "$dmg"
app="$mount/UptimeBar.app"

fail() { echo "FAIL: $1" >&2; exit 1; }

codesign --verify --deep --strict "$app" || fail "the signature is not valid"
info="$(codesign -dvv "$app" 2>&1)"
grep -q '^Authority=Developer ID Application:' <<<"$info" || fail "not signed with a Developer ID"
grep -Eq '^CodeDirectory .*flags=.*runtime' <<<"$info" || fail "the hardened runtime is off"
grep -q '^Timestamp=' <<<"$info" || fail "no secure timestamp"
echo "Signature OK"

xcrun stapler validate -q "$app" || fail "no notarization ticket is attached"
spctl --assess --type execute "$app" || fail "Gatekeeper would block it"
echo "Notarization OK"
