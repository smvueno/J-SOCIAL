#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

# Every source folder must be on the map, so the map cannot fall behind the code.
missing=0
for dir in Sources/JSocial/*/ Sources/JSocial/Resources/Recipes/*/; do
  name="$(basename "$dir")"
  if ! grep -q "\`${name}/\`" docs/MAP.md; then
    echo "docs/MAP.md does not mention ${dir}" >&2
    missing=1
  fi
done
[ "$missing" -eq 0 ] || exit 1

swift package resolve
swift build
swift test
