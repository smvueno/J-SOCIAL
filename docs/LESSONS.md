# Lessons

Things that went wrong here, or were not obvious, that the code alone does not tell you. Read before changing the area named in a line.

Rules for this file: one or two lines per lesson, newest at the top of its section, with the date. Say what to do, not the story. If a test now guards the lesson, delete the line. Keep the file under about 40 entries; merge or drop old ones.

## Web views and background checks

- 2026-12: A background unread check navigates the page away and back. Anything that reacts to page loads (saving the Resume URL, probing on `didFinish`) must skip accounts in `unreadCheckNavigatingAccountIDs`, or it saves the wrong page or probes twice.
- 2026-12: A wait with a timeout needs its own token. Without one, an old timeout resumes a newer wait on the same web view (`loadWaitTokens`).
- 2026-12: When removing an account, delete it from `AccountStore` first, then tear down the web view. Teardown code must not look the account up in the store.
- 2026-12: SwiftUI `scenePhase` does not change on macOS when the user switches apps, hides or minimises. Use AppKit activation notifications for "app is in the background".
- 2026-10: Recreating web views on a timer leaks WebKit file handles until pages fail with "Too many open files". An idle-cooled `smartWarm` account stays cold until selected.

## Recipes and page scripts

- 2026-12: Recipe scripts are cached in memory. An edited overlay script takes effect after a catalog reload or restart.
- 2026-12: `check.sh` only proves page scripts parse. Whether they still read a live site can only be seen with `./scripts/run.sh` and `unread-debug.log`.
- 2026-12: Page observers fire many times a second. Throttle them and guard against overlapping async work before posting to the app.

## Storage and privacy

- 2026-12: Nothing saved to disk may contain sender names or message text; the notify baseline is stored as a fingerprint. Still never print or paste `accounts.json`.
- 2026-12: A file that fails to load is moved aside (`*.corrupt-<time>`), never overwritten with defaults.
- 2026-12: Write to disk only when a value changed. Probes run constantly; an unconditional save rewrites the whole accounts file each time.
- 2026-12: Anything logged on a timer needs a change check, and the log needs a size cap. The debug log once reached 98 MB.

## Working in this repository

- 2026-12: Tests that build `AppSession` must pass `fileManager:` (isolated), `startsBackgroundWork: false`, `NotificationCoordinator(center: nil)` and a `WebProfileStore` with a fixed-key crypto delegate. Any storage call that falls back to `FileManager.default` (`AccountStore.delete` once did) reaches the real J-SOCIAL folder.
- 2026-12: When several agents edit at once, give each its own folders and let only one of them build. A build during someone else's half-finished edit fails for the wrong reason.
- 2026-12: Before deleting "unused" code, search `Sources/` and `Tests/`. Code used only by its own test is dead; a property decoded from the user's saved files is not.
