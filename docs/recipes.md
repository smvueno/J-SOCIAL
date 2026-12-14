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

### JSON (minimum pack)

Fill at least: `id`, `displayName`, `groupId`, `startURL`, UA / content mode, icons as desired, link/host defaults.  
Other fields as needed (`unreadCheckUsesStartURL`, `leaveOpenConversation`, `minProfilePictureBytes`, `prepareMediaCapture`, unread fallback regex/selectors, `defaults`, `iconSlug`, …).

### “Done” for a new pack (agent / AI)

1. Folder shows under **Add Account** (catalog reload or restart).
2. **Diagnostics → Recipe packs** reports no errors for that pack.
3. Files/hooks match the **level claimed** (minimum JSON-only is enough if that was the goal).

Live website spot-check (real unread/avatar look) = **optional human check**, not required to close an agent ticket.

### Fields (schemaVersion 1)

| Field | Notes |
|---|---|
| `id` | Stable string; **must** match folder name |
| `displayName` / `groupId` | Sidebar label + group |
| `startURL` | Default start page for new accounts (also default Unread-check URL) |
| `userAgent` | `safari` \| `chrome` \| `custom` (+ optional `customUserAgent`) |
| `preferredContentMode` | `desktop` \| `mobile` |
| `prepareMediaCapture` | Pre-prompt camera/mic (WhatsApp) |
| `hideWebAuthn` | Hide passkey API in WKWebView |
| `rejectHostSuffixes` | Hosts never persisted as last URL |
| `openExternalLinks` | Default for new accounts’ “Open external links in default browser” toggle |
| `allowedHostSuffixes` | **Recipe-only** internal host list (plus Start URL host). When the toggle is on, only these hosts stay in-app; everything else opens in the Mac default browser. Exact host-suffix match (host + its subdomains) — no 2-label site-root collapse. There is no Edit Account “Also allow hosts” field; account-stored suffixes are not used for policy |
| `iconSymbol` / `monogram` | SF Symbol + monogram defaults |
| `iconSlug` | Simple Icons slug (e.g. `"gmail"`) — when set, new accounts auto-fetch the brand mark from the Simple Icons CDN and tint it with the current text color |
| `profilePicture` | When `true`, requires sibling `profilePicture.js` + shared watch |
| `minProfilePictureBytes` | Optional; reject captured images smaller than this (Gmail uses `8000` to skip letter monograms). Global floor is always 1200 |
| `unreadCheckUsesStartURL` | Default `true`: background unread checks use start/inbox URL, not the open chat (Resume URL). Set `false` to probe the last page instead |
| `leaveOpenConversation` | Optional leave behavior. Object: `mode` (`visibility` \| `stay` \| `navigateToList` \| `none`), optional `pathContainsAny` (path substrings = open chat; required for navigate), optional `listURL` (`null`/omit → account start/inbox), optional `navigateStyle` (`soft` \| `load`; default `load`). Missing field = off. Back-compat (JSON decode **and** Swift init): paths without `mode` → `navigateToList`. Soft restore success uses path / open-conversation thread equivalence (not exact `absoluteString`), so slash/query/`hl` differences skip load fallback. Soft leave for `navigateToList` may run optional recipe sibling `leave.js` (`__jsocialLeaveOpenConversation(listURL)`) before `location.assign`, with load fallback. **WhatsApp:** `visibility` (fake Page Visibility + hasFocus/blur; no URL change). **Instagram:** `stay` — keep open DM URL; `leave.js` atDocumentStart wraps fetch/XHR to suppress mark-seen while `__jsocialIGAway`; leave/restore via `__jsocialLeaveAway` / `__jsocialLeaveRestore`. **Custom / Gmail:** omit |
| `unread` | `titleRegex` / `selectors` fallback; optional sibling `unread.js` |
| `defaults` | Optional `keepAlive`, `checkIntervalSeconds`, `idleCoolSeconds` for new accounts |

Account fields still override recipe defaults at runtime (URL, link allowlist, mute, keep-alive, idle cool). Shared live helper: `Recipes/_shared/unread-watch.js` (injected before each recipe `unread.js`).

## App preferences

`preferences.json` next to `accounts.json`:

```json
{
  "schemaVersion": 1,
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

`defaultKeepAlivePolicy`, `defaultCheckIntervalSeconds`, and `defaultIdleCoolSeconds` seed new accounts when the recipe omits the matching `defaults.*` field. Dock **Pin** sets `alwaysWarm`; Unpin restores the default keep-alive policy.

`startupWarmConcurrency` controls how many accounts load in parallel on launch (session refresh / unread). Selected account is checked first; cold/scheduled unload after; smart/always may stay in the warm pool.

**Diagnostics** tab: warm/pin summary, recipe pack errors, reveal recipes folder, open `unread-debug.log`.

Opening **Add Account** reloads the recipe catalog so new folders under `recipes/` appear without quitting.

## Security

Local files only. No remote recipe download. Optional `unread.js` beside `recipe.json` is executed in the page via the allowlisted unread bridge / probe.

Packaged apps must include `JSocial_JSocial.bundle` (handled by `scripts/bundle-macos.sh`). If the bundle is missing, the app still launches using in-code factory defaults.

Boundary decision: [ADR 0001](adr/0001-recipe-engine-boundary.md).
