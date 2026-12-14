# Unread notify baseline

## Goals

- Restart / tab wake: restore badges; **no** OS banners for already-known unread.
- While viewing an account: sound only (no banner). Other accounts / background: banner + sound.
- Same-sender preview enrichment (subject → subject+snippet) does not re-banner; unrelated preview change still does.
- Weak count↑ without sender/preview is deferred when an activity map is already known (avoids title-then-list double banner).
- Background app: banners only for **new** unread since last baseline.

## Permanent rules (Swift)

1. Persist per account: `notifiedUnreadCount`, `notifiedActivityKey`.
2. First good probe / same baseline → badge only.
3. Count↑ / new activity lines vs **persisted** baseline → candidate banner.
4. Suppress banner when `NSApp.isActive` (still advance baseline so returning to desk doesn’t dump old mail).
5. Incomplete probe (`null` / untrusted zero with no `activityKey`) → do not clear baseline or wipe activity map.
6. Trusted zero = `count == 0` **and** `activityKey` present (including `""`) → clear badge + baseline.

## Recipes (later)

- Return `null` until ready; never invent `1`; keep activity row ids stable (not volatile preview text).

## Tests

- Persisted activity/count baseline → re-probe same → no banner.
- Untrusted zero ignored → baseline kept.
- Trusted empty `activityKey` → badge 0.
- Frontmost → no enqueue; baseline still advances.
