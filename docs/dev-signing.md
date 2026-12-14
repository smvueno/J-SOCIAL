# Local macOS code signing (permissions across rebuilds)

macOS stores notification / camera / mic grants against the app’s **code signature**.
Ad-hoc signing (`codesign --sign -` or plain `swift run`) changes every rebuild → you re-approve forever.

## Why WhatsApp asked for Keychain (“secure vault”)

WhatsApp Web uses **WebCrypto** + IndexedDB. WebKit’s default path stores a **J-SOCIAL WebCrypto Master Key** in the login Keychain. Each **Allow** bound that item to the build’s `cdhash` → next rebuild prompted again.

**Fix (app):** `WebsiteDataStoreCryptoDelegate` supplies the wrap key via WebKit’s data-store `_delegate`, so WebKit never touches Keychain. Key lives in `Application Support/J-SOCIAL/webcrypto-master.key` (migrated from Keychain once).

## One-time setup

```bash
./scripts/ensure-dev-signing-identity.sh
```

Creates **J-SOCIAL Dev** (dedicated `jsocial-signing` keychain on first install, or reuses login-keychain identity if you already have one).
If `codesign` still fails, manually: Keychain Access → **J-SOCIAL Dev** → Trust → Code Signing → **Always Trust**.

## Standard every day (required)

```bash
./scripts/run.sh                 # build.sh ≡ bundle-macos.sh → signed .app → open
# equivalent:
./scripts/build.sh && open build/J-SOCIAL.app
```

`bundle-macos.sh` always: stable sign → WebCrypto Keychain migrate/delete → `verify-dev-signing.sh` (fails if ad-hoc).

Grant notifications (and camera/mic if prompted) **once** on that signed build.

## Verify

```bash
codesign -dv --verbose=4 build/J-SOCIAL.app 2>&1 | grep Authority
# → Authority=J-SOCIAL Dev

security find-generic-password -l "J-SOCIAL WebCrypto Master Key" 2>&1 | head -1
# → item could not be found (good — app owns the key file)
```

## Notes

- Do **not** delete/regenerate the cert — a new cert resets permissions again.
- Override name: `JSOCIAL_SIGN_IDENTITY="Other Name" ./scripts/bundle-macos.sh`
- Escape hatch (resets permissions): `JSOCIAL_ADHOC_SIGN=1 ./scripts/bundle-macos.sh`
- Local / self-signed only. Apple Developer ID + notarization is for distribution later.

## Released builds

The zip on the Releases page is **ad-hoc signed** (no Apple Developer ID). First open: macOS blocks it; allow it under **System Settings → Privacy & Security → Open Anyway**. Building it yourself with `./scripts/run.sh` gives a stable local signature, so permissions stick across rebuilds.

- You still need to **relaunch** after rebuild; stable signing only fixes **re-permission**, not restart.
- Prefer `./scripts/run.sh` / `open build/J-SOCIAL.app` over `swift run` (ad-hoc → TCC resets).
