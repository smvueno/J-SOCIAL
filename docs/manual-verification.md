# Manual verification

User-required checks. Agents do not automate third-party login, QR pairing, 2FA, CAPTCHA, or notification permission dialogs.

## Launch

1. `./scripts/bundle-macos.sh` then `open build/J-SOCIAL.app` (kill any prior `JSocial` first). Confirm Dock + Finder show the J-SOCIAL logo (rounded by macOS).
2. First launch shows "No accounts yet" with an **Add your first account** button. Add two Instagram accounts (A and B); A loads in the content area.

## Isolation

3. Log in manually to A.
4. Switch to B and log in to a different Instagram account.
5. Switch back to A — login stays separate.
6. Add a WhatsApp account and pair it with QR.
7. Restart the app — each login persists.
7a. Remove B and confirm. Add a new Instagram account — it asks for a fresh login (B's saved login is gone). The app retries the delete for about half a minute; if the login is still there after that, look for `profile-delete failed` in `unread-debug.log`.
7b. Open a Custom account on a page that asks for the camera or microphone — macOS asks first. A WhatsApp or Instagram call does not ask again once allowed.

## Unread reliability (IG / WA / Gmail)

8. Grant notification permission via Settings → Diagnostics → **Send test notification** if needed.
9. Restart with existing unread badges → badges restore; **no** OS banners for old items.
10. While viewing an account: **sound** on new mail for that tab, **no banner**. Other tabs → banner + sound.
11. **Loaded / Always warm:** with account warm and app in background, send a new message → banner + sound + badge within seconds.
12. **Scheduled:** leave account scheduled; wait for its When sleeping, check every time → badge updates; new increase may banner when app is backgrounded.
12a. **Smart warm asleep:** use a Smart account longer than its Keep loaded time, switch away — it stays loaded for the full Keep loaded time, then sleeps. While asleep, a new message still updates the badge within its When sleeping, check every time.
12b. **Long run:** after a few hours with several Smart accounts asleep, pages still load (no "Too many open files"; `lsof -p <pid> | wc -l` stays level).
13. **Mute:** title-bar bell or dock right-click → muted account updates badge only — no banner/sound.
14. Diagnostics → test notification still shows while frontmost.
15. **No spam:** same unread after reload does not re-banner; clearing one chat must not re-banner unchanged others (IG activity map).
15a. **Once per message:** with a title count banner shown before the chat list loaded (`notify count↑` in `unread-debug.log`), restart → the list for the same message logs `notify skipped (count-only banner covered N)`, no second banner. WhatsApp: scroll an unread chat out of the list and back → no banner (`notify skipped (known lines back)`).
16. **Boot safety:** launch with existing unread → no false-zero wipe then “N new” spam. Bare title (Instagram / Gmail / WhatsApp) skips probe.
17. WhatsApp: after QR pair, chat list appears (layout nudge if needed); unread badges work.
18. **Banner text:** Inbox list → `Sender: Subject — snippet`. Off Inbox (Starred/Sent/…) → generic “N new message(s)” (no stale previous mail). Rich text returns on Inbox list.
19. **Preserve place:** open Gmail thread / WA / IG chat → switch service → new unread → return → same URL.

## External links (default browser)

19a. Edit Account → confirm **no** “Also allow hosts” field; toggle **Open links to other websites in your web browser** is present (under **Customize**).
19b. Gmail (toggle **on**): click a clearly off-allowlist link (e.g. `support.google.com` or a non-Google http link) → opens in the Mac default browser. Fresh Google login / SetOSID / inbox hops stay in-app (`mail.google.com`, `accounts.google.com`, `myaccount.google.com`). Redirects and auth popups must not open Safari.
19c. Toggle **off** → same style of link stays in the WebView.
19d. One other service (WA or IG, toggle **on**): off-start-host http(s) → default browser; start host stays in-app.

## Control UI

20. Title bar: **Back · Home · Reload · Mute · Add** (no Clear / test bell). Back disabled with nowhere to go.
20a. **Mouse back button:** open a chat or a mail, press the mouse's side back button over the window — the page goes back one step, same as the Back arrow.
20b. **Back after Reload:** open a chat or a mail, press Reload — the page comes back in the same place and Back still goes back one step.
21. **Settings…** (⌘,) — change Appearance (Automatic / Light / Dark) and confirm chrome updates; change **Accounts kept loaded** and the **New accounts** mode; a new account of a service without its own default picks up that mode; quit/reopen keeps Appearance.
22. Dock **right-click → Keep always warm** sets Always warm and shows the flame; **Stop keeping always warm** restores the Settings mode. No Move Left/Right in the menu.
23. **View → Show Stats:** `N/max loaded · K always warm` matches the dots and flames on the icons.
24a. **Menus:** close the window with the red X, press ⌘N — the window opens with Add Account. Add or remove an account — the Account menu's ⌘1 … ⌘9 list follows; **Back** turns on after following a link in a page and off at the start.
24. **Dock reorder:** short-click an icon → selects only; drag past a small move → live gap preview → drop reorders; quit/reopen → order matches; selection stays on the same account.

## Icons

20. Service logo loads from Simple Icons (logo name); Refresh re-fetches; an unknown logo name shows a failure state.
21. Profile picture (IG / WA / Gmail): set **Icon** to Profile picture after login; dock shows *your* avatar (not a chat contact). Gmail with no Google photo keeps the Gmail brand mark. Diagnostics → Re-fetch profile pictures writes `profile-fetch` lines to unread-debug.log.

## Diagnostics

22. Open Diagnostics — warm slots, Always warm count, one line per account; reveal recipes folder; open unread-debug.log.

Automated: `./scripts/check.sh`
Debug: `~/Library/Application Support/J-SOCIAL/unread-debug.log`
