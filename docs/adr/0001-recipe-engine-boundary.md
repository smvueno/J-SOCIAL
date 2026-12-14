# Recipe vs engine boundary

Status: accepted

Site-specific behavior lives in local **recipe** folders (`recipe.json` + optional adapters). The **engine** stays service-agnostic: WebView pool, profiles, fixed bridges (`jsocialUnread` / `jsocialProfile`), notify policy, and kick primitives. We reject per-`RecipeID` Swift branches and reject runtime remote adapter download so users (and later GitHub zip/drop packs) can add services without rebuilding — official services ship the same way, as bundled folders in an app release.

## Considered options

1. **Keep Hardcoded RecipeID switches** in Swift for “official” services only — rejected: overlays never reach parity; every new service needs an app release for behavior, not just assets.
2. **Plugin bridges / downloadable adapters** — rejected: security and support surface; map bans remote script fetch.
3. **Engine + recipe hooks (chosen)** — recipes own DOM/ready/unread-check/avatar quirks; engine owns shell and fixed contracts.

## Consequences

- **Resume URL** (where you left off) stays separate from **Unread-check URL** (default = start/inbox) so an open chat is not treated as “read.”
- Pack minimum: `recipes/<id>/recipe.json` with folder name = `id`. Optional `unread.js` / `profilePicture.js`. Discovery via catalog reload. Bad packs surface in Diagnostics.
- WhatsApp empty list: avoid 0×0 first layout (provisional WebView frame); timed remount kicks are not required.
- Migration backlog below is largely done; remaining item 8 (HTML fixtures) is optional.

## Migration backlog

Ordered work to reach this boundary (characterization first). Full text: [Rank migration backlog](../../.scratch/recipe-engine-boundary/issues/06-rank-migration-backlog.md).

1. ~~P0 characterization tests~~
2. ~~Generic `__jsocialReady`~~
3. ~~Unread-check URL ≠ Resume URL~~
4. ~~SPA kick~~ — skipped; root fix was non-zero WebView frame
5. ~~Avatar policy → recipe~~
6. ~~Diagnostics for bad packs~~
7. ~~Docs (user overlay vs bundled official)~~
8. Optional later: HTML fixtures for adapter JS

Agents must not send messages on WhatsApp or other services; human owns live send/receive checks.

Wayfinding source: [Recipe vs engine boundary map](../../.scratch/recipe-engine-boundary/map.md).
