#!/usr/bin/env bash
# Launch the stably signed .app (not ad-hoc `swift run`) so Keychain/TCC stick.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
"${ROOT}/scripts/bundle-macos.sh"
killall JSocial 2>/dev/null || true
open "${ROOT}/build/J-SOCIAL.app"
