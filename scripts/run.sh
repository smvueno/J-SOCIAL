#!/usr/bin/env bash
# Launch the stably signed .app (not ad-hoc `swift run`) so Keychain/TCC stick.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
"${ROOT}/scripts/bundle-macos.sh"
killall JSocial 2>/dev/null || true
# `open` fails with -600 while the old copy is still quitting.
while pgrep -x JSocial >/dev/null; do sleep 0.2; done
open "${ROOT}/build/J-SOCIAL.app"
