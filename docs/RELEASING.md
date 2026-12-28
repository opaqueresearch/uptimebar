# Releasing & signing

## Cutting a release

Pushing a version tag triggers `.github/workflows/release.yml`:

```bash
# bump the version in package.json + src-tauri/{tauri.conf.json,Cargo.toml} first
git tag v0.5.0 && git push origin v0.5.0
```

CI builds installers on hosted runners — macOS **aarch64 + x86_64** `.dmg` and
Windows `.nsis` — and attaches them to a GitHub Release for that tag. (A Mac can't
build the Windows installer and vice-versa; CI is how we produce both.)

Download the latest at
[`/releases/latest`](https://github.com/opaqueresearch/uptimebar/releases/latest).

## macOS signing and notarization

Mac builds are signed with a **Developer ID Application** certificate and notarized by
Apple, so they open normally after a browser download. This is for direct downloads:
there's no App Store review, and notarizing usually takes a few minutes.

After each Mac build, `scripts/check-mac-signing.sh` opens the `.dmg` and checks the
signature, the hardened runtime, Apple's ticket and Gatekeeper's verdict. A build that
fails stops the run. Releases are created as **drafts**, so check that every job passed
before publishing one.

### Setup

The secrets live in a GitHub **environment** named `release`, limited to tags matching
`v*`, so a workflow on any other branch or tag can't read them.

| Secret | What it holds |
|---|---|
| `APPLE_CERTIFICATE` | The Developer ID certificate and its private key, exported from Keychain Access as `.p12`, in base64 |
| `APPLE_CERTIFICATE_PASSWORD` | The password chosen for that export |
| `APPLE_SIGNING_IDENTITY` | The certificate's full name, from `security find-identity -v -p codesigning` |
| `APPLE_API_ISSUER` | Issuer ID of the App Store Connect API team keys |
| `APPLE_API_KEY` | Key ID of the key used to notarize (access: Developer) |
| `APPLE_API_KEY_P8` | The contents of that key's `.p8` file, which Apple lets you download once |

If the certificate is replaced, update the first three.

### Upgrading from 0.3.2 or earlier

Those builds were ad-hoc signed, and the keychain ties each saved API key to the app's
signature. macOS may therefore ask for the login password once per provider after the
upgrade. Choosing **Always Allow** settles it. Mention this in the release notes.

## Notifications caveat (testing)

- **macOS notifications** are unreliable from unsigned `tauri dev` builds; test them
  from a signed `.app`.
- **Windows toasts** require the installed NSIS/MSI build (an AppUserModelID), not the
  raw dev exe.
