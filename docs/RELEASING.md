# Releasing & signing

## Cutting a release

The Mac builds are made on a Mac, where the signing certificate is. GitHub builds the
Windows installer. Both go into one draft release.

1. Bump the version in `package.json`, `src-tauri/tauri.conf.json` and
   `src-tauri/Cargo.toml` (and their lock files), and merge that to `main`.
2. Tag it. `.github/workflows/release.yml` builds the Windows installer and creates the
   draft release:

   ```bash
   git tag v0.6.0 && git push origin v0.6.0
   ```
3. From a clean checkout of that tag, build the Mac downloads. This makes one `.dmg` for
   Apple silicon (`aarch64`) and one for Intel (`x64`):

   ```bash
   scripts/release-mac.sh
   ```
4. When the GitHub run has finished, add them to the draft:

   ```bash
   gh release upload v0.6.0 src-tauri/target/release-mac/*.dmg
   ```
5. Check that the draft has both `.dmg` files and the Windows `.exe`, then publish it.

The latest release is at
[`/releases/latest`](https://github.com/opaqueresearch/uptimebar/releases/latest).

## macOS signing and notarization

Mac builds are signed with a **Developer ID Application** certificate and notarized by
Apple, so they open normally after a browser download. This is for direct downloads:
there's no App Store review, and notarizing usually takes a few minutes.

`scripts/release-mac.sh` stops if Apple refuses a build. It finishes each `.dmg` with
`scripts/check-mac-signing.sh`, which checks the signature, the hardened runtime, Apple's
tickets and Gatekeeper's verdict.

To test the build and signature without notarizing, run
`scripts/release-mac.sh --sign-only`. It needs no tag or notary sign-in.

### Setup, once per Mac

- A Developer ID Application certificate with its private key in the login keychain.
- Both Rust targets: `rustup target add aarch64-apple-darwin x86_64-apple-darwin`
- A notary sign-in, saved in the keychain. It asks for an
  [app-specific password](https://support.apple.com/102654), not the account's own:

  ```bash
  xcrun notarytool store-credentials opaqueresearch --apple-id <Apple account email> --team-id <team id>
  ```

  To use another saved sign-in, set `NOTARY_PROFILE`.

No Apple credentials are stored in this repo or on GitHub.

### Upgrading from 0.3.2 or earlier

Those builds were ad-hoc signed, and the keychain ties each saved API key to the app's
signature. macOS may therefore ask for the login password once per provider after the
upgrade. Choosing **Always Allow** settles it. Mention this in the release notes.

## Notifications caveat (testing)

- **macOS notifications** are unreliable from unsigned `tauri dev` builds; test them
  from a signed `.app`.
- **Windows toasts** require the installed NSIS/MSI build (an AppUserModelID), not the
  raw dev exe.
