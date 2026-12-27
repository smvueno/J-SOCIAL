# J-SOCIAL

All your Gmail, Instagram and WhatsApp accounts in one small native Mac app. Each account stays logged in on its own, with unread badges and notifications, and no browser tabs to juggle.

Free. About 4 MB. No Electron. The app has no tracking and sends nothing to a server of mine.

**Website:** https://smvueno.github.io/J-SOCIAL/

<p align="center"><a href="https://ko-fi.com/jensmadsen"><img src="https://ko-fi.com/img/githubbutton_sm.svg" alt="Support me on Ko-fi"></a></p>

<p align="center"><img src="docs/screenshots/demo.gif" width="720" alt="J-SOCIAL switching between a mail inbox, an Instagram inbox and a WhatsApp chat with one click each"></p>

<p align="center"><sub>Demo data: the clients and messages are made up.</sub></p>

## Download

1. Get **J-SOCIAL-mac.zip** from the [latest release](https://github.com/smvueno/J-SOCIAL/releases/latest).
2. Unzip it and drag **J-SOCIAL** into Applications.
3. Open it. The first time, macOS blocks it because the app is not signed with a paid Apple certificate. Go to **System Settings → Privacy & Security** and click **Open Anyway**. You only do this once.

Needs macOS 15.6 or newer on an Apple-silicon Mac.

## What it does

- **Many accounts, one window.** Several Gmail, Instagram and WhatsApp logins side by side, each in its own private profile. Any other website works as a Custom account.
- **Unread at a glance.** A badge per account, a total on the Dock icon, and a notification with sound when something new arrives.
- **No bundled browser.** It uses the web engine already built into macOS. You choose per account whether it stays loaded (Always warm), sleeps when idle (Smart warm), or only checks every few minutes (Scheduled check).
- **Tries not to mark chats as read.** Background accounts are checked for new messages without opening your chats. This is best effort: a service can still mark a message as read.
- **Private by design.** Your logins stay in the system's own web storage. The app's own files hold no passwords or message text, and you always log in yourself.
- **Yours to change.** Each service is a small folder of settings and scripts, so you can adjust one or add your own without rebuilding the app.

| Add an account | Settings |
|---|---|
| <img src="docs/screenshots/add-account.jpg" width="420" alt="Add Account sheet"> | <img src="docs/screenshots/settings.jpg" width="240" alt="Settings window"> |

## Build it yourself

You need a Mac with Xcode's command line tools (Swift 6). No other dependencies.

```bash
git clone https://github.com/smvueno/J-SOCIAL.git
cd J-SOCIAL
./scripts/run.sh
```

`./scripts/check.sh` builds and runs the tests.

Want to change it with an AI coding assistant? Point it at [AGENTS.md](AGENTS.md). It explains where everything lives and the rules to follow. To add or adjust a service, see [docs/recipes.md](docs/recipes.md).

More detail: [how it works](docs/architecture.md) · [known limits](docs/known-limitations.md)

## Licence

Free to use, change and share. Not free to sell. In plain words:

| You want to | Allowed? |
|---|---|
| Use J-SOCIAL at home or at work | Yes |
| Install it on all computers in your own company | Yes |
| Change it and share your version for free, keeping the credit to Jens Madsen | Yes |
| Sell J-SOCIAL or a renamed copy | No |
| Charge people to install, set up, host or support it for them | No |

The legal text is in [LICENSE](LICENSE) (MIT with the Commons Clause).

## Support the project

<img src="site/screenshots/jens.png" width="96" align="left" alt="Jens Madsen">

Hi, I'm Jens. I'm a photographer with too many inboxes, and I built J-SOCIAL for myself, alone, in my spare time. Then I gave it away: no ads, no subscription, nothing sold about you.

It costs nothing, but it isn't free to make. If it saves you ten minutes a day, a coffee is how you tell me to keep going:

<br clear="left">

<p align="center"><a href="https://ko-fi.com/jensmadsen"><img height="40" src="https://storage.ko-fi.com/cdn/kofi3.png?v=6" alt="Buy me a coffee at ko-fi.com"></a></p>

## Commercial licence

Want to sell J-SOCIAL, bundle it with your product, or offer paid installation, hosting or support? You can, with a commercial licence from Jens Madsen. Good deals are welcome.

Email [jens@harudigi.com](mailto:jens@harudigi.com?subject=J-SOCIAL%20commercial%20licence) with what you have in mind.

## Contributing

Bug reports and pull requests are welcome. By contributing you agree that your contribution is licensed under the same terms as the project, and that Jens Madsen may also license it under other terms.

J-SOCIAL is not affiliated with Google, Meta, Instagram or WhatsApp.
