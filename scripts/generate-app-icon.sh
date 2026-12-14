#!/usr/bin/env bash
# Regenerates Resources/AppIcon.icns from Resources/AppIcon.svg (square, unmasked).
# macOS Dock/Finder apply rounded corners — do not bake a mask into the SVG.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SVG="${ROOT}/Resources/AppIcon.svg"
OUT_ICNS="${ROOT}/Resources/AppIcon.icns"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/jsocial-appicon.XXXXXX")"
trap 'rm -rf "${WORK}"' EXIT

MASTER="${WORK}/master-1024.png"
ICONSET="${WORK}/AppIcon.iconset"

if [[ ! -f "${SVG}" ]]; then
  echo "error: missing ${SVG}" >&2
  exit 1
fi

swift -e "
import AppKit
let url = URL(fileURLWithPath: \"${SVG}\")
guard let img = NSImage(contentsOf: url) else { fatalError(\"SVG load failed\") }
let rep = NSBitmapImageRep(
  bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024,
  bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
  colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
NSGraphicsContext.current!.cgContext.clear(CGRect(x: 0, y: 0, width: 1024, height: 1024))
img.draw(in: NSRect(x: 0, y: 0, width: 1024, height: 1024), from: .zero, operation: .sourceOver, fraction: 1)
NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: \"${MASTER}\"))
"

mkdir -p "${ICONSET}"
for s in 16 32 128 256 512; do
  sips -z "$s" "$s" "${MASTER}" --out "${ICONSET}/icon_${s}x${s}.png" >/dev/null
  d=$((s * 2))
  sips -z "$d" "$d" "${MASTER}" --out "${ICONSET}/icon_${s}x${s}@2x.png" >/dev/null
done
cp "${MASTER}" "${ICONSET}/icon_512x512@2x.png"
iconutil -c icns "${ICONSET}" -o "${OUT_ICNS}"
echo "Wrote ${OUT_ICNS}"
