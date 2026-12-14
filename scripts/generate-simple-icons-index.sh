#!/usr/bin/env bash
# Regenerates the compact Simple Icons title/slug index bundled with the app.
# Pins to the same major as ServiceIconFetcher CDN: simple-icons@v16.
# Usage: ./scripts/generate-simple-icons-index.sh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
MAJOR="${SIMPLE_ICONS_MAJOR:-v16}"
OUT="${ROOT}/Sources/JSocial/Resources/simple-icons-${MAJOR}-index.json"
SRC_URL="https://cdn.jsdelivr.net/npm/simple-icons@${MAJOR}/data/simple-icons.json"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/jsocial-simple-icons.XXXXXX")"
trap 'rm -rf "${WORK}"' EXIT

echo "Fetching ${SRC_URL} …"
curl -fsSL "${SRC_URL}" -o "${WORK}/simple-icons.json"

python3 - "${WORK}/simple-icons.json" "${OUT}" <<'PY'
import json, sys
src, dest = sys.argv[1], sys.argv[2]
raw = json.load(open(src))
if not isinstance(raw, list):
    raise SystemExit("expected a JSON array from simple-icons data")
compact = []
for item in raw:
    title = item.get("title")
    slug = item.get("slug")
    if not isinstance(title, str) or not title:
        continue
    if not isinstance(slug, str) or not slug:
        continue
    compact.append({"title": title, "slug": slug})
compact.sort(key=lambda e: (e["title"].casefold(), e["slug"]))
with open(dest, "w", encoding="utf-8") as f:
    json.dump(compact, f, ensure_ascii=False, separators=(",", ":"))
    f.write("\n")
print(f"Wrote {len(compact)} entries → {dest}")
PY
