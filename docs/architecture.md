# J-SOCIAL architecture

## Stack

Native macOS app via Swift Package Manager. UI: SwiftUI + AppKit where needed. Web content: system WebKit (`WKWebView`). Notifications: `UserNotifications`. No Electron, Chromium, Tauri, or external Swift packages.

Why: one process, system WebKit profiles, predictable memory, App Store–independent local distribution later.

## Account isolation

Every account owns a distinct persistent `WKWebsiteDataStore` keyed by `profileID`. Two Instagram logins never share cookies or storage. WebKit owns session state — app JSON stores only metadata (name, URLs, badges), never passwords or cookies.

## WebView lifecycle (warm pool + per-account policy)

Up to **4** live `WKWebView`s for non-pin accounts (`maxWarmWebViews`). Per-account `keepAlivePolicy`:

| Policy | On leave |
|---|---|
| `alwaysWarm` | Stay loaded; **exempt from the warm-slot cap** (never evicted for capacity). Pins may make live WebView count exceed `maxWarmWebViews`. If a pin somehow goes cold, wakes every **5 minutes** to refresh unread (not user-editable). |
| `smartWarm` (default) | Stay loaded; subject to LRU and idle cool |
| `scheduledCheck` | Destroy; wake every N seconds (Check every, up to 1 day) for a brief reload |

Legacy `coldOnLeave` in saved accounts / prefs decodes as `scheduledCheck` (same leave/check behavior).

Warm reattach skips reload. Background warm tabs suspend media and pause CSS/Web animations (unread observers stay alive). The on-screen SwiftUI host remounts only when the **active** account’s `WKWebView` instance is replaced (Home / dead-tab recover) — background slot creates do not remount the visible page.

**Unread path:** page live watch (`MutationObserver` → `jsocialUnread`) while warm; `WarmUnreadTicker` backup every ~45s; `ScheduledCheckCoordinator` wakes **sleeping** accounts only (skips already warm), preferring recently used. **Foreground** probes run **in place** on the open page (preserve place). **Background** checks with recipe `unreadCheckUsesStartURL` (default `true`) may briefly hop to start/inbox then restore Resume URL; `false` probes the last page instead. Counts prefer title/nav chrome; rich previews when the list DOM is already visible. Off-list / incomplete scrapes omit `activityKey` so count↑ can fire; banner text uses **live** sender/preview only (never a previous conversation). Empty `activityKey` with count>0 never seeds (that blocked banners). **Notify baseline** (`notifiedUnreadCount` + `notifiedActivityKey`) persists per account (the saved activity baseline is a salted fingerprint, not sender or message text) so restart/tab wake does not re-banner known unread; OS banners are suppressed only while **viewing that account** (other accounts still banner while the app is frontmost; baseline still advances). When the list scrape finds no new activity lines but the count still rose (incomplete remount, same-chat unread↑), the weak count↑ banner is kept/scheduled so the dock badge is not the only signal. Untrusted zeros (count 0, no `activityKey`) do not clear badges. Priority: `alwaysWarm` pin → `lastSelectedAt` → LRU. Badges/banners/sound go through one `UnreadCoordinator.applyProbe`.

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
