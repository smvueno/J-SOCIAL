# J-SOCIAL architecture

## Stack

Native macOS app via Swift Package Manager. UI: SwiftUI + AppKit where needed. Web content: system WebKit (`WKWebView`). Notifications: `UserNotifications`. No Electron, Chromium, Tauri, or external Swift packages.

Why: one process, system WebKit profiles, predictable memory, App Store–independent local distribution later.

## Account isolation

Every account owns a distinct persistent `WKWebsiteDataStore` keyed by `profileID`. Two Instagram logins never share cookies or storage. WebKit owns session state — app JSON stores only metadata (name, URLs, badges), never passwords or cookies.

## WebView lifecycle (warm pool + per-account policy)

Up to **4** live `WKWebView`s for accounts that are not Always warm (`maxWarmWebViews`, Settings → **Accounts kept loaded**). Per-account `keepAlivePolicy`:

| Policy | On leave |
|---|---|
| `alwaysWarm` | Stay loaded; **exempt from the warm-slot cap** (never evicted for capacity). Always warm accounts may make the live WebView count exceed `maxWarmWebViews`. If one somehow goes cold, wakes every **5 minutes** to refresh unread (not user-editable). |
| `smartWarm` (default) | Stay loaded; subject to LRU and idle cool (Keep loaded for, counted from when you leave the account or, for a tab loaded in the background, from when it loaded; background checks do not restart it). Once cooled, wakes on its When sleeping, check every time like `scheduledCheck`: brief load, probe, unload. Startup warm leaves it loaded. |
| `scheduledCheck` | Destroy; wake every N seconds (When sleeping, check every; up to 1 day) for a brief reload |

Legacy `coldOnLeave` in saved accounts / prefs decodes as `scheduledCheck` (same leave/check behavior).

Short-lived check web views (a sleeping account loaded only for one unread check) do not count toward the cap and never push a loaded tab out. Whether an account stays loaded after a background check is `AccountKeepAlivePolicy.staysWarmAfterBackgroundCheck` (startup warm vs scheduled wake). If you open such an account while its check runs, the tab is yours: the check does not unload it, move its page or park it afterwards (`BackgroundCheckSlotPolicy`).

Warm reattach skips reload. Selecting a tab that is still loading in the background lets that load finish. Background warm tabs suspend media and pause CSS/Web animations (unread observers stay alive). The on-screen SwiftUI host remounts only when the **active** account’s `WKWebView` instance is replaced (Home / dead-tab recover / account edit) — background slot creates do not remount the visible page.

Saving an account edit updates its page (`AccountEditPolicy`): a new start address or service rebuilds the page (a new start address also forgets the Resume URL, so the new address opens); switching a background tab to Scheduled unloads it; making a sleeping account Always warm loads it in the background. The open account keeps its page until you leave it when only its keep-alive mode changed. Other edits (name, icon, mute, links) leave the page alone.

**Unread path:**

- While loaded, the page's live watch (`MutationObserver` in `_shared/unread-watch.js`) posts to `jsocialUnread`; `WarmUnreadTicker` probes every 45 s as a backup.
- `ScheduledCheckCoordinator` wakes only sleeping accounts on their check interval, one at a time, in `WebViewWarmPool.warmFillOrder` (`alwaysWarm` first, then most recently opened, then dock order). Shortening the interval pulls the next wake in.
- A cooled Smart warm account is checked like a Scheduled one: load, probe, unload.
- Recipes with their own `unread.js` wait for `__jsocialReady` before a probe: up to 60 s after a fresh load, 4 s on a page that already finished loading (`ProbeReadyPolicy`).
- The account on screen is probed in place. A background check with `unreadCheckUsesStartURL` (default `true`) may visit the start page and then return to the Resume URL; `false` probes the last page.
- A probe function that returns null (page not ready, or a page the recipe does not count) keeps the badge as it is, unless the recipe's `unread.titleRegex` reads a count above zero from the title: that count is used alone, as a count-only result (WhatsApp, Instagram; Gmail has no title regex).
- The recipe's `unread.titleRegex` / `selectors` together run only when the recipe has no probe function. On a finished page they report a zero as trusted.
- A zero without `activityKey` is untrusted and never clears a badge. An empty `activityKey` with a count above zero means an incomplete list scrape: it never seeds the baseline, and the count rise can still banner.
- Banner text uses the live sender and preview only, never an earlier conversation.
- The notify baseline (`notifiedUnreadCount`, `notifiedActivityKey`) is saved per account as a salted fingerprint, so a restart or wake does not banner known unread.
- Each message is announced once, whichever path saw it first (`UnreadNotifyPolicy.activityNotifyDecision`):
  - A count-only banner (title count, or a count rise with no new lines) saves the count it announced (`countOnlyNotified`). The next activity map is the same news unless its count is above that; then it banners once, for the top new line. A complete map, or the count falling to zero, ends this.
  - Lines from recent maps are kept as salted hashes of sender or id plus preview (`RecentActivityMemory`, newest 100, `recentActivityKey`). A row that left the list and comes back (scrolled out, list switched) is not news, and any count rise that arrives with it is silent. Lines without a preview are not kept.
  - Reaching a trusted zero (everything read) forgets the recent lines, so the same text arriving again after that banners.
  - The 0.7 s wait for a list after a title count rise only joins the two when the list comes that quickly; the saved `countOnlyNotified` covers a list that comes later or after a restart.
- While J-SOCIAL is the active app and the banner's account is the selected one, the notification plays its sound with no banner (`NotificationCoordinator.foregroundPresentation`; window visibility is not checked). Otherwise it shows in full. The baseline advances either way.
- Badges, banners and sound all go through `UnreadCoordinator.applyProbe`.

## Service recipes

Per-service behavior (UA, content mode, media prep, WebAuthn hide, reject hosts, icons, start URL) comes from declarative `recipe.json` files. Bundled defaults ship under `Resources/Recipes/`; user overlays live in Application Support `recipes/`. See [recipes.md](recipes.md). Accounts store `recipeID` (legacy `serviceKind` JSON still loads).

## Ownership

| Concern | Owner |
|---|---|
| Account metadata | `AccountStore` (Codable JSON in Application Support) |
| Service recipes | `RecipeCatalog` (bundle + App Support overlay) |
| App preferences | `PreferencesStore` (`preferences.json`) + Settings UI (⌘,) |
| Web views / profiles | `AccountWebViewManager` + `WebProfileStore` |
| Keep-alive schedule | `ScheduledCheckCoordinator` |
| Unread probe | `RecipeUnreadProbe` + recipe `unread.js` |
| Unread totals | `UnreadCoordinator` |
| Dock badge | `DockBadgeCoordinator` |
| Native notifications | `UnreadCoordinator.applyProbe` → `NotificationQueue` + `NotificationCoordinator` (increase only; muted = badge only) |
| Diagnostics | Settings → Diagnostics (warm list, recipes folder, unread-debug.log) |

## Security boundaries

- No credential storage in JSON, Keychain (for web passwords), source, logs, or tests.
- No cookie export/import.
- Unread scripts are local recipe files only (bundle / App Support); bridge accepts allowlisted payload keys only.
- Notification permission only after explicit user action (or first real unread notify after permission request).

## Non-goals (base)

Remote adapter download, cloud sync, signing/notarization, launch-at-login, Instagram non-DM social noise.
