# Releasing

Work happens in a private repository with full history. The public repository receives one commit per release: a copy of the files, without the private history.

## Before a release

1. `./scripts/check.sh` passes and the change is merged to `master`.
2. Nothing personal is in the files: no real names, account labels, inbox or chat content, local paths. Keep your own patterns in an untracked `.release-denylist` (one per line); the publish script refuses to run if any of them appears.
3. Screenshots in `docs/screenshots/` come from a throwaway profile, never from real accounts.
4. The version in `scripts/bundle-macos.sh` (`CFBundleShortVersionString`) matches the release.

## Publish

```bash
JSOCIAL_PUBLIC_REMOTE=<public repository url> ./scripts/publish-public.sh 1.0.0
```

This pushes the current commit's files as a single commit and tags it `v1.0.0`. Run it again with the same version to publish a small follow-up (a README or screenshot fix) as one more commit without a new tag.

## Attach the app

```bash
JSOCIAL_ADHOC_SIGN=1 ./scripts/bundle-macos.sh
ditto -c -k --sequesterRsrc --keepParent build/J-SOCIAL.app build/J-SOCIAL-mac.zip
gh release create v1.0.0 build/J-SOCIAL-mac.zip --repo <public owner/name> --title "J-SOCIAL 1.0.0" --notes-file <notes>
```

The zip is ad-hoc signed. Rebuild with `./scripts/run.sh` afterwards so your own copy has its stable local signature again.

## Website

`docs/index.html` is the public web page, served by GitHub Pages from the public repository's `docs/` folder. It goes live with the next publish. Keep its version number, download link and licence table in step with the README.
