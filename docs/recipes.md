# Service recipes

Declarative per-service templates. Drop a folder → new or overridden service without rebuilding the app.

## User overlay vs official service

| | **You add a recipe** | **Official service (IG / WA / Gmail / …)** |
|---|---|---|
| Where | `~/Library/Application Support/J-SOCIAL/recipes/<id>/` | Bundled in the app (`Resources/Recipes/<id>/`) |
| How it ships | Copy/zip folder onto disk (future: GitHub drop) | New app release |
| When it appears | Open **Add Account** (catalog reload) or restart | After updating the app |
| Override | Same `id` in App Support **wins** over the bundle | — |

Same rules for both: no Swift special-cases, no remote script download. Broken packs show under **Settings → Diagnostics → Recipe packs**.

## Layout

```
App bundle: Resources/Recipes/<id>/recipe.json

~/Library/Application Support/J-SOCIAL/
  preferences.json
  accounts.json
  recipes/<id>/recipe.json         # required (minimum pack)
  recipes/<id>/unread.js           # optional (+ Unread)
  recipes/<id>/profilePicture.js   # optional (+ Picture; needs profilePicture: true)
  recipes/<id>/optimize.js         # optional (+ Page fixes)
```

**Folder name must equal JSON `id`** (otherwise scripts won’t load). Unknown account `recipeID` falls back to `custom` (runtime only — not a starter pack).

## Author a recipe

AI / maker contract for a new service. Folder only — no app edits.

### Standing rules

- Do **not** edit the app for a new service — **folder only**.
- Folder name **must equal** `recipe.json` `"id"`.
- Do **not** copy `_shared/` into the new service (engine injects it).
- No service-specific hardcoding in the app.
- Prefer **Diagnostics** when something fails.

### No starter folder — copy a live recipe

There is no maintained `template` / `_starter` pack. Do **not** treat empty `custom` as the full AI starting pack.

When adding scripts, **copy from a live bundled recipe** (`gmail` / `whatsApp` / `instagram`) and rewrite for the new site. Place the folder at `~/Library/Application Support/J-SOCIAL/recipes/<your-id>/` with matching `"id"`.

### Levels (required vs optional)

| Level | Files | Outcome |
|---|---|---|
| **Minimum** | `recipe.json` only | Appears in **Add Account** |
| **+ Unread** | + `unread.js` | Live badge + notification text (`sender` / `preview` / `activityKey` as needed) |
| **+ Picture** | `"profilePicture": true` + `profilePicture.js` | Avatar capture |
| **+ Page fixes** | + `optimize.js` (optional) | Custom CSS/JS on the page |

Minimum alone is valid if unread/avatar/fixes are not needed.

### What each optional script must provide (when shipped)

- **`unread.js`:** `__jsocialProbeUnread`, usually `__jsocialReady`, call `__jsocialStartUnreadWatch`
- **`profilePicture.js`:** `__jsocialProfileReady`, `__jsocialFetchProfilePicture` (prefer in-page / data URL; site quirks stay in the recipe)
- **`optimize.js`:** optional page patches only — not required

### Unread probe contract

`__jsocialProbeUnread()` returns `null` or `{count, sender?, preview?, activityKey?}`; other keys are ignored, so send no other page text. What it returns decides whether badges clear and banners fire:

| Return | Effect |
|---|---|
| `null` (or it throws) | Not ready. If the recipe has `unread.titleRegex` and the title gives a count above 0, that count is used alone (no sender, preview or `activityKey`): the badge follows it and a rise banners with plain text. Otherwise the badge is kept |
| `count: 0`, no `activityKey` | Ignored while a count is showing (untrusted zero) |
| `count: 0`, `activityKey: ""` | Trusted empty: the badge clears |
| `count > 0`, `activityKey: ""` | Treated as an incomplete list: count only, logged |
| `activityKey` with lines | One line per unread conversation; a new line banners |
| `count` rises, no `activityKey` | Count-only banner |

Activity line format: `id<TAB>sender=preview`. The `id` and tab are optional (`sender=preview` also works); a stable id stops a changed preview in the same thread from bannering again. `sender` and `preview` feed the banner text.

The full `unread.titleRegex` / `unread.selectors` fallback runs only when the page has no `__jsocialProbeUnread` after the recipe script is injected; a probe that returns `null` uses the title regex alone, never the selectors. WhatsApp and Instagram declare the title regex so a check web view that never reaches a probe-ready list still updates the badge. Gmail has none on purpose: its probe returns `null` off the Primary list to keep the last inbox count. It uses the title's first capture group when the regex matches, otherwise the sum of numbers in the matched nodes (each node once). Its zero counts as trusted once the page has finished loading with a non-empty title.

### Other hooks

| Hook | Where | Use |
|---|---|---|
| `__jsocialReady()` | `unread.js` | `true` once the page can be probed; the app waits for it (up to a minute) before it runs a probe |
| `__jsocialStartUnreadWatch(opts)` | shared, call from `unread.js` | Live watch. `opts`: `root`, `backupMs`, `startDelayMs`, `observeMutations`, `observeTitle` |
| `__jsocialStartProfileWatch(opts)` | shared | Starts on its own; `opts`: `backupMs`, `startDelayMs` |
| `__jsocialUpgradeAvatarURL(url)` | shared, override in `profilePicture.js` | Ask the CDN for a larger avatar; return `url` unchanged to opt out |
| `__jsocialBestImgURL(img)` | shared | Largest `srcset` candidate of an `<img>` |
| `__jsocialResetProfileWatch()` | shared | Allow another capture on this page load |
| `__jsocialProfileRejected()` | shared, called by the app | A posted picture was not saved (not an image, too large, download failed, or under `minProfilePictureBytes`); the watch tries again up to three times, each after a longer wait |
| `__jsocialCaptureProfileNow(opts)` | shared, called by the app | One capture right now (Re-fetch profile pictures); resolves to a short status for the log |
| `leave.js` | recipe folder, runs at document start | `__jsocialLeaveAway()` / `__jsocialLeaveRestore()` for `stay` |

Only the main frame may post to the app; messages from embedded frames are dropped.

### JSON (minimum pack)

Fill at least: `id`, `displayName`, `groupId`, `startURL`, UA / content mode, icons as desired, link/host defaults.  
Other fields as needed (`unreadCheckUsesStartURL`, `leaveOpenConversation`, `minProfilePictureBytes`, `prepareMediaCapture`, `allowsMediaCaptureWithoutAsking`, unread fallback regex/selectors, `defaults`, `iconSlug`, …).

### “Done” for a new pack (agent / AI)

1. Folder shows under **Add Account** (catalog reload or restart).
2. **Diagnostics → Recipe packs** reports no errors for that pack.
3. Files/hooks match the **level claimed** (minimum JSON-only is enough if that was the goal).

Live website spot-check (real unread/avatar look) = **optional human check**, not required to close an agent ticket.

### Fields

| Field | Notes |
|---|---|
| `id` | Stable string; **must** match folder name |
| `displayName` / `groupId` | Sidebar label + group |
| `startURL` | Default start page for new accounts (also default Unread-check URL) |
| `userAgent` | `safari` \| `chrome` \| `custom` (+ optional `customUserAgent`) |
| `preferredContentMode` | `desktop` \| `mobile` |
| `prepareMediaCapture` | Ask macOS for camera and microphone access before each load (WhatsApp). Does not decide what the page may use |
| `allowsMediaCaptureWithoutAsking` | Default `false`. When `true`, the page itself (main frame or its own site) gets camera and microphone without the app asking each time; embedded frames from other sites still ask. WhatsApp and Instagram set it (calls, voice messages). Gmail does not: Meet and Chat calls run on other Google hosts, so they would ask anyway. Custom and your own recipes ask unless they set it |
| `hideWebAuthn` | Hide passkey API in WKWebView |
| `rejectHostSuffixes` | Hosts never persisted as last URL |
| `openExternalLinks` | Default for new accounts’ “Open links to other websites in your web browser” toggle |
| `allowedHostSuffixes` | **Recipe-only** internal host list (plus the `startURL` host). When the toggle is on, only these hosts stay in-app; everything else opens in the Mac default browser. Exact host-suffix match (host + its subdomains) — no 2-label site-root collapse. There is no Edit Account “Also allow hosts” field; account-stored suffixes are not used for policy |
| `iconSymbol` / `monogram` | SF Symbol + monogram defaults |
| `iconSlug` | Simple Icons logo name (e.g. `"gmail"`) — when set, new accounts auto-fetch the brand mark from the Simple Icons CDN and tint it with the current text color |
| `profilePicture` | When `true`, requires sibling `profilePicture.js` + shared watch |
| `minProfilePictureBytes` | Optional; reject captured images smaller than this (Gmail uses `8000` to skip letter monograms). Global floor is always 1200 |
| `unreadCheckUsesStartURL` | Default `true`: background unread checks use start/inbox URL, not the open chat (Resume URL). Set `false` to probe the last page instead |
| `leaveOpenConversation` | Optional leave behavior. Object: `mode` (`visibility` \| `stay` \| `none`). Missing field = off. An older recipe that says `navigateToList`, or lists `pathContainsAny` without a `mode`, loads as `stay` (that mode was removed; `listURL` and `navigateStyle` are ignored). **WhatsApp:** `visibility` (fake Page Visibility + hasFocus/blur; no URL change). **Instagram:** `stay` — keep open DM URL; `leave.js` atDocumentStart wraps fetch/XHR to suppress mark-seen while `__jsocialIGAway`; leave/restore via `__jsocialLeaveAway` / `__jsocialLeaveRestore`. **Custom / Gmail:** omit |
| `unread` | `titleRegex` / `selectors` fallback without a probe function; `titleRegex` alone when the probe returns `null` (see [Unread probe contract](#unread-probe-contract)); optional sibling `unread.js` |
| `defaults` | Optional `keepAlive`, `checkIntervalSeconds`, `idleCoolSeconds` for new accounts |

Account fields still override recipe defaults at runtime (URL, link allowlist, mute, keep-alive, idle cool). Shared live helper: `Recipes/_shared/unread-watch.js` (injected before each recipe `unread.js`).

## App preferences

`preferences.json` next to `accounts.json`:

```json
{
  "maxWarmWebViews": 4,
  "chromeVersion": "136.0.0.0",
  "systemURLSchemes": ["mailto", "tel", "sms", "facetime", "facetime-audio"],
  "startupWarmEnabled": true,
  "startupWarmConcurrency": 2,
  "defaultKeepAlivePolicy": "smartWarm",
  "defaultCheckIntervalSeconds": 300,
  "defaultIdleCoolSeconds": 600,
  "appearance": "automatic",
  "showDockTitles": true
}
```

`appearance` is `automatic` (follow macOS), `light`, or `dark`. Missing key → Automatic.

`showDockTitles` (default `true`): when `false`, the upper dock hides short labels and the title bar shrinks.

Prefer **Settings → General** (⌘,) over hand-editing. Changes apply immediately.

`defaultKeepAlivePolicy`, `defaultCheckIntervalSeconds`, and `defaultIdleCoolSeconds` seed new accounts when the recipe omits the matching `defaults.*` field. Settings shows only the keep-alive mode (**New accounts**) and `maxWarmWebViews` (**Accounts kept loaded**); the two default times are edited in the file. Dock **Keep always warm** sets `alwaysWarm`; **Stop keeping always warm** restores `defaultKeepAlivePolicy`.

`startupWarmConcurrency` controls how many accounts load in parallel on launch (session refresh / unread). Selected account is checked first; cold/scheduled unload after; smart/always may stay in the warm pool.

**Diagnostics** tab: warm slots and Always warm count, one line per account, recipe pack errors, reveal recipes folder, open `unread-debug.log`.

Opening **Add Account** reloads the recipe catalog so new folders under `recipes/` appear without quitting.

## Security

Local files only. No remote recipe download. Optional `unread.js` beside `recipe.json` is executed in the page via the allowlisted unread bridge / probe.

Packaged apps must include `JSocial_JSocial.bundle` (handled by `scripts/bundle-macos.sh`). If the bundle is missing, the app still launches with only the Custom service (`Recipe.fallbackCustom`).

Boundary decision: [ADR 0001](adr/0001-recipe-engine-boundary.md).
