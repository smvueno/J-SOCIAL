# Manual verification

User-required checks. Agents do not automate third-party login, QR pairing, 2FA, CAPTCHA, or notification permission dialogs.

## Launch

1. `./scripts/bundle-macos.sh` then `open build/J-SOCIAL.app` (kill any prior `JSocial` first). Confirm Dock + Finder show the J-SOCIAL logo (rounded by macOS).
2. Confirm Instagram Client A loads in the content area.

## Isolation

3. Log in manually to Client A.
4. Switch to Client B and log in to a different Instagram account.
5. Switch back to Client A — login stays separate.
6. Add a WhatsApp account and pair it with QR.
7. Restart the app — each login persists.

## Unread reliability (IG / WA / Gmail)

8. Grant notification permission via Settings → Diagnostics → **Send test notification** if needed.
9. Restart with existing unread badges → badges restore; **no** OS banners for old items.
10. While viewing an account: **sound** on new mail for that tab, **no banner**. Other tabs → banner + sound.
11. **Warm / pinned:** with account warm and app in background, send a new message → banner + sound + badge within seconds.
12. **Scheduled:** leave account scheduled; wait for check interval → badge updates; new increase may banner when app is backgrounded.
13. **Mute:** title-bar bell or dock right-click → muted account updates badge only — no banner/sound.
14. Diagnostics → test notification still shows while frontmost.
15. **No spam:** same unread after reload does not re-banner; clearing one chat must not re-banner unchanged others (IG activity map).
16. **Boot safety:** launch with existing unread → no false-zero wipe then “N new” spam. Bare title (Instagram / Gmail / WhatsApp) skips probe.
17. WhatsApp: after QR pair, chat list appears (layout nudge if needed); unread badges work.
18. **Banner text:** Inbox list → `Sender: Subject — snippet`. Off Inbox (Starred/Sent/…) → generic “N new message(s)” (no stale previous mail). Rich text returns on Inbox list.
19. **Preserve place:** open Gmail thread / WA / IG chat → switch service → new unread → return → same URL.

## External links (default browser)

19a. Edit Account → confirm **no** “Also allow hosts” field; toggle **Open external links in default browser** is present.
19b. Gmail (toggle **on**): click a clearly off-allowlist link (e.g. `support.google.com` or a non-Google http link) → opens in the Mac default browser. Fresh Google login / SetOSID / inbox hops stay in-app (`mail.google.com`, `accounts.google.com`, `myaccount.google.com`). Redirects and auth popups must not open Safari.
19c. Toggle **off** → same style of link stays in the WebView.
19d. One other service (WA or IG, toggle **on**): off-start-host http(s) → default browser; start host stays in-app.

## Control UI

20. Title bar: **Back · Home · Reload · Mute · Add** (no Clear / test bell). Back disabled with nowhere to go.
21. **Settings…** (⌘,) — change Appearance (Automatic / Light / Dark) and confirm chrome updates; change max warm WebViews and default keep-alive; new accounts pick up default; quit/reopen keeps Appearance.
22. Dock **right-click → Pin** sets always-warm; Unpin restores default policy; pin mark visible. No Move Left/Right in the menu.
23. `N/max loaded` and pin-slot meter stay coherent; tip when pins ≥ max warm slots.
24. **Dock reorder:** short-click an icon → selects only; drag past a small move → live gap preview → drop reorders; quit/reopen → order matches; selection stays on the same account.

## Icons

20. Service icon loads from Simple Icons (slug); Refresh re-fetches; bad slug shows failure state.
21. Profile picture (IG / WA / Gmail): set icon source to Profile picture after login; dock shows *your* avatar (not a chat contact). Gmail with no Google photo keeps the Gmail brand mark. Diagnostics → Re-fetch profile pictures writes `profile-dump` lines to unread-debug.log.

## Diagnostics

22. Open Diagnostics — warm list / last probe hints; reveal recipes folder; open unread-debug.log.

Automated: `./scripts/check.sh`
Debug: `~/Library/Application Support/J-SOCIAL/unread-debug.log`
