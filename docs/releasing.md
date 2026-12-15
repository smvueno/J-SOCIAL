# Releasing

Work happens in a private repository with full history. The public repository gets one commit per release with only the public files, and its `gh-pages` branch holds the web page. Both come from `scripts/publish-public.sh`. That script stays in the private repository because its leak gate names personal patterns.

## What is public

The `ALLOW` list at the top of the script: README, licence, agent guide, source, tests, resources, scripts, CI, the developer docs in `docs/` and the web page in `site/`. Everything else stays private, including any new top-level file or doc until it is added to the list. Notes about our own work (lessons, specs, experiments) are never public.

## Before a release

1. `./scripts/check.sh` passes and the change is committed on `master`.
2. Nothing personal is in the public files: no real names, account labels, inbox or chat content, local paths. Keep your own patterns in an untracked `.release-denylist` (one per line); the gate fails if any of them appears.
3. Screenshots in `docs/screenshots/` and `site/screenshots/` come from a throwaway profile, never from real accounts.
4. The version in `scripts/bundle-macos.sh` (`CFBundleShortVersionString`) matches the release.
5. `./scripts/publish-public.sh --dry-run <empty folder>` passes. It exports the public files of `HEAD` into the folder and runs the gate: the denylist, email addresses other than the contact address and GitHub noreply, local paths and host names, secrets (`gitleaks`), image metadata (`exiftool`), and links to files that are not exported.

## Publish

```bash
JSOCIAL_PUBLIC_REMOTE=<public repository url> ./scripts/publish-public.sh 1.0.0
```

This runs the same export and gate, commits the files to the public `master` as one commit tagged `v1.0.0`, then commits `site/` as the root of the public `gh-pages` branch. Run it again with the same version to publish a small follow-up (a README or screenshot fix) as one more commit without a new tag.

## Attach the app

```bash
JSOCIAL_ADHOC_SIGN=1 ./scripts/bundle-macos.sh
ditto -c -k --sequesterRsrc --keepParent build/J-SOCIAL.app build/J-SOCIAL-mac.zip
gh release create v1.0.0 build/J-SOCIAL-mac.zip --repo <public owner/name> --title "J-SOCIAL 1.0.0" --notes-file <notes>
```

The zip is ad-hoc signed. Rebuild with `./scripts/run.sh` afterwards so your own copy has its stable local signature again.

## Website

`site/index.html` is the web page. GitHub Pages serves the root of the public `gh-pages` branch, so only `site/` is online, never the docs. Keep its version number, download link and licence table in step with the README.
