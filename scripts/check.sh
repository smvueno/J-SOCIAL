#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

for s in scripts/*.sh; do bash -n "$s"; done

# The page states the app version twice; both must equal VERSION.
version="$(tr -d '[:space:]' < VERSION)"
for pattern in 'softwareVersion": "[0-9][^"]*' 'version [0-9][^ <]*'; do
  found="$(grep -oE "$pattern" site/index.html | grep -oE '[0-9][^ ]*$' | sort -u)"
  [ "$found" = "$version" ] || { echo "site/index.html version ($found) does not match VERSION ($version)" >&2; exit 1; }
done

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
