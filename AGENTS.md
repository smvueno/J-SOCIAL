# Agent guide — J-SOCIAL

Native macOS app (Swift Package, SwiftUI + AppKit + system WebKit) that keeps many web accounts in one window. Read this file, then only what the task needs.

## Where to look

| Need | Read |
|---|---|
| Where code lives, what a change can break | [docs/MAP.md](docs/MAP.md) |
| Mistakes already made here | `docs/LESSONS.md` (private repository only) |
| How it works and why | [docs/architecture.md](docs/architecture.md) |
| Project vocabulary | [CONTEXT.md](CONTEXT.md) |
| Adding or changing a service | [docs/recipes.md](docs/recipes.md) |
| Building, signing, launching | [docs/dev-signing.md](docs/dev-signing.md) |
| The web page | `site/` (see [docs/releasing.md](docs/releasing.md#website)) |
| Publishing a release, what is public | [docs/releasing.md](docs/releasing.md) |
| Known limits, human-only checks | [docs/known-limitations.md](docs/known-limitations.md), [docs/manual-verification.md](docs/manual-verification.md) |
| Colours and visual rules | [j-social-color-design-rules.md](j-social-color-design-rules.md) |

## Hard bans

- No `.xcodeproj`, Electron, Chromium, Tauri, React, Flutter, or external Swift packages.
- No secrets, cookies, passwords or message text in JSON, source, logs or Git. Never print the contents of `~/Library/Application Support/J-SOCIAL/`.
- No login, QR, 2FA or CAPTCHA automation. Never send or type messages in a user's account.
- No Swift code keyed to one service. Site-specific behaviour belongs in that service's recipe folder.
- Never claim something was verified that was not run. Say what was checked and what was not.
- Launch with `./scripts/run.sh`, never `swift run` (signing and the WebCrypto key depend on it).

## How to work

1. Find the owner of the behaviour in the map. Change it there, not at its callers.
2. Make the smallest change that solves the task. Do not tidy unrelated code in the same change.
3. Logic that can be tested without a web page gets a real test. Keep decisions in the small `*Policy` types so they stay testable.
4. Run `./scripts/check.sh`. For anything touching web views or recipe scripts, also run `./scripts/run.sh` and read `unread-debug.log`; tests cannot see live sites.
5. Commit on a branch once checks pass. Releases follow [docs/releasing.md](docs/releasing.md).

No dead code, no comments that restate the code or tell its history, no speculative options.

## Keep the project current

Part of every change, not a separate chore:

- Moved, added or removed a file or folder: update `docs/MAP.md`. `check.sh` fails if a source folder is missing from it.
- Changed behaviour a doc describes: fix that doc in the same commit.
- Hit a surprise, a wrong assumption or a regression: add one line to `docs/LESSONS.md` (private repository only). If a test can guard it, write the test and skip the lesson.
- Found a doc that is wrong: fix or delete it. A stale doc is worse than none.

## Public and private

Work happens in a private repository. Only the files on the `ALLOW` list in `scripts/publish-public.sh` reach the public repository, after a leak gate, and `site/` becomes the web page. A new top-level file or doc stays private until it is added to `ALLOW`. A public doc must not link to a private one: the gate fails. Before a release, run `./scripts/publish-public.sh --dry-run <empty folder>` (that script exists in the private repository only). Steps: [docs/releasing.md](docs/releasing.md).

## The owner

The owner decides what gets built and does not write code. Explain plans and results in plain language, and ask before deleting things or changing how the app behaves.
