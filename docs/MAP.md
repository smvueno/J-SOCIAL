# Map

Where things live and what a change can break. Folder level on purpose: file names change, responsibilities do not. Update this file in the same commit as any move, add or removal; `scripts/check.sh` fails when a source folder is not listed here.

## Layout

```
Sources/JSocial/      the app
VERSION               the app version: the bundle script reads it, `check.sh` compares it with the web page
Tests/JSocialTests/   tests, named for the behaviour they check
scripts/              build, check, run, signing
Resources/            app icon and entitlements for the bundle
docs/                 this map, architecture, recipes, signing, releasing, decisions (adr/), README screenshots
site/                 the public web page: index.html, its fonts and media, llms.txt
```

## Source folders

| Folder | Owns | Start here |
|---|---|---|
| `App/` | Start-up, wiring, the one object the UI talks to | `AppSession` (add, edit, remove, select an account), `JSocialAppDelegate` (window, Dock, wake) |
| `UI/` | Everything drawn by the app itself: account dock, title bar, settings, account editor | `MainWindowView`, `TopAccountDock`, `AccountEditorSheet`, `SettingsView` |
| `WebKit/` | Web views: one per account, the warm pool, parking, leave behaviour, links, permissions | `AccountWebViewManager` (the hub, split into `AccountWebViewManager+*.swift` files by responsibility), small `*Policy` types (pure decisions) |
| `Notifications/` | Unread counts, banners, sound, Dock badge | `UnreadCoordinator.applyProbe`, `UnreadNotifyPolicy`, `RecentActivityMemory` |
| `Adapters/` | The bridge between page scripts and Swift | `RecipeUnreadProbe`, `UnreadBridgeHandler`, `ProfilePictureBridgeHandler` |
| `Storage/` | Files on disk: accounts, preferences, icons, recipe loading | `AccountStore`, `PreferencesStore`, `RecipeCatalog`, `AppPaths` |
| `Diagnostics/` | CPU and memory readouts for the stats display | `ProcessResourceMonitor` |
| `Models/` | Plain data types saved to disk or passed around | `Account`, `Recipe`, `AppPreferences`, `UnreadSnapshot` |
| `Resources/` | Bundled recipes and the icon index | see below |

## Recipes (`Sources/JSocial/Resources/Recipes/`)

One folder per service. `recipe.json` declares the service; the scripts run inside its web pages. Contract: [recipes.md](recipes.md).

| Folder | Contents |
|---|---|
| `_shared/` | Helpers the app puts in front of every recipe's `unread.js` and `profilePicture.js`. Recipes reach them only through `window.__jsocial*` names |
| `gmail/` | Primary-inbox unread, profile picture |
| `instagram/` | Direct unread, profile picture, leave hooks, page lightening |
| `whatsApp/` | Chat-list unread, profile picture, page lightening |
| `custom/` | Any URL, no scripts |

## If you change this, check that

| Change | Can break | Guard |
|---|---|---|
| A saved property on `Account`, `AppPreferences` or `Recipe` | Loading existing users' files | Keep old keys decodable; `AccountTests`, `AccountIconBackcompatTests`, `RecipeCatalogTests` |
| A name in `_shared/*.js` | Every recipe, including users' own overlay recipes | Only add names, never rename or remove |
| A page script | Unread or pictures on the live site | Tests only prove it parses; run the app and read `unread-debug.log` |
| The shape of what a page script posts | `UnreadBridgeHandler` / `ProfilePictureBridgeHandler` reject unknown keys | Bridge handler tests |
| When a web view is created, parked or removed | Unread checks, the warm pool cap, memory | `AccountWebViewManagerPoolTests`, `WebViewWarmPoolTests`, `BackgroundCheckSlotPolicyTests`, then a real run |
| Anything in `UnreadNotifyPolicy`, `RecentActivityMemory` or `applyProbe` | Duplicate or missing banners | `UnreadNotifyPolicyTests`, `RecentActivityMemoryTests`, `UnreadCoordinatorTests` |
| How a link is classified | Logins leaving the app, or outside links opening inside it | `ExternalLinkPolicyTests` |
| File locations in `AppPaths` | Users' data appears lost | Never move without a migration |
| Bundle id, signing, entitlements | WhatsApp pairing and saved logins | [dev-signing.md](dev-signing.md), `scripts/verify-dev-signing.sh` |
| Moving or renaming a doc, a screenshot or a file in `site/` | Links in the README, the docs and the web page | The link check in the publish gate (`publish-public.sh --dry-run`, private repository only) |

## Keeping changes from spreading

- A decision that can be made without a web view goes in a small `*Policy` type with its own test. `AccountWebViewManager` should call policies, not contain rules.
- New UI code goes through `AppSession` for anything that changes an account or a web view.
- Service-specific knowledge stays in that service's recipe folder. The Swift side is the same for every service.
- User data lives in `~/Library/Application Support/J-SOCIAL/`. Only `Storage/` reads or writes it.

## Scripts

| Script | Use |
|---|---|
| `scripts/check.sh` | Script syntax, page version matches `VERSION`, map guard, build, all tests. Run before every commit |
| `scripts/run.sh` | Build the signed app and launch it. The only supported way to launch |
| `scripts/bundle-macos.sh` | Build the signed app without launching |
| `scripts/clean.sh` | Remove build output |
| `scripts/set-contact-email.sh` | Put the commercial-licence contact address (from an environment variable) on the web page and in the README |
| `scripts/publish-public.sh` | Private repository only. Export the public files, run the leak gate, publish the repository and the web page. See [releasing.md](releasing.md) |
| `scripts/verify-dev-signing.sh`, `ensure-dev-signing-identity.sh`, `fix-webcrypto-keychain.sh` | Signing set-up and repair |
| `scripts/generate-app-icon.sh`, `generate-simple-icons-index.sh` | Regenerate bundled assets |
