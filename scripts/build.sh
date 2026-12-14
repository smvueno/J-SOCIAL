#!/usr/bin/env bash
# Standard local build = signed .app (stable identity + WebCrypto migrate).
# For compile-only: swift build. For run: ./scripts/run.sh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
exec "${ROOT}/scripts/bundle-macos.sh"
