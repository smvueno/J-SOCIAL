#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
swift package clean
rm -rf build
