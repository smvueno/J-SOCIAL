#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

VERSION="$(tr -d '[:space:]' < VERSION)"
IDENTITY_NAME="${JSOCIAL_SIGN_IDENTITY:-J-SOCIAL Dev}"

swift build -c release

BIN_DIR="$(swift build -c release --show-bin-path)"
EXECUTABLE="${BIN_DIR}/JSocial"
APP_DIR="${ROOT}/build/J-SOCIAL.app"
CONTENTS="${APP_DIR}/Contents"
MACOS_DIR="${CONTENTS}/MacOS"
RESOURCES_DIR="${CONTENTS}/Resources"

rm -rf "${APP_DIR}"
mkdir -p "${MACOS_DIR}" "${RESOURCES_DIR}"

cp "${EXECUTABLE}" "${MACOS_DIR}/JSocial"
chmod +x "${MACOS_DIR}/JSocial"

# SPM resource bundle must live under Contents/ (not .app root — breaks codesign).
RESOURCE_BUNDLE="${BIN_DIR}/JSocial_JSocial.bundle"
if [[ -d "${RESOURCE_BUNDLE}" ]]; then
  rm -rf "${RESOURCES_DIR}/JSocial_JSocial.bundle"
  cp -R "${RESOURCE_BUNDLE}" "${RESOURCES_DIR}/JSocial_JSocial.bundle"
else
  echo "warning: missing ${RESOURCE_BUNDLE} — recipes fall back to in-code defaults" >&2
fi

APP_ICON_ICNS="${ROOT}/Resources/AppIcon.icns"
if [[ -f "${APP_ICON_ICNS}" ]]; then
  cp "${APP_ICON_ICNS}" "${RESOURCES_DIR}/AppIcon.icns"
else
  echo "warning: missing ${APP_ICON_ICNS} — Dock/Finder will use the generic icon" >&2
fi

cat > "${CONTENTS}/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleDevelopmentRegion</key>
	<string>en</string>
	<key>CFBundleDisplayName</key>
	<string>J-SOCIAL</string>
	<key>CFBundleExecutable</key>
	<string>JSocial</string>
	<key>CFBundleIconFile</key>
	<string>AppIcon</string>
	<key>CFBundleIdentifier</key>
	<string>local.jsocial.app</string>
	<key>CFBundleInfoDictionaryVersion</key>
	<string>6.0</string>
	<key>CFBundleName</key>
	<string>J-SOCIAL</string>
	<key>CFBundlePackageType</key>
	<string>APPL</string>
	<key>CFBundleShortVersionString</key>
	<string>@VERSION@</string>
	<key>CFBundleVersion</key>
	<string>1</string>
	<key>LSMinimumSystemVersion</key>
	<string>15.6</string>
	<key>NSHighResolutionCapable</key>
	<true/>
	<key>NSCameraUsageDescription</key>
	<string>J-SOCIAL needs camera access for WhatsApp Web photo capture.</string>
	<key>NSMicrophoneUsageDescription</key>
	<string>J-SOCIAL needs microphone access for WhatsApp Web voice messages and calls.</string>
	<key>NSPrincipalClass</key>
	<string>NSApplication</string>
	<key>NSUserNotificationAlertStyle</key>
	<string>alert</string>
</dict>
</plist>
EOF

sed -i '' "s/@VERSION@/${VERSION}/" "${CONTENTS}/Info.plist"
printf 'APPL????' > "${CONTENTS}/PkgInfo"

# Stable identity → TCC permissions survive rebuilds (see docs/dev-signing.md).
SIGN_ARGS=()
if [[ "${JSOCIAL_ADHOC_SIGN:-}" == "1" ]]; then
  echo "warning: JSOCIAL_ADHOC_SIGN=1 — permissions will reset every rebuild" >&2
  SIGN_ARGS=(--sign -)
else
  "${ROOT}/scripts/ensure-dev-signing-identity.sh"
  SIGN_ARGS=(--sign "${IDENTITY_NAME}")
fi

ENTITLEMENTS="${ROOT}/Resources/JSocial.entitlements"
# Recipes folder is data-only (not a real code bundle) — sign the .app only.
CODESIGN_CMD=(codesign --force --timestamp=none "${SIGN_ARGS[@]}")
if [[ -f "${ENTITLEMENTS}" ]]; then
  CODESIGN_CMD+=(--entitlements "${ENTITLEMENTS}")
fi
CODESIGN_CMD+=("${APP_DIR}")

if ! "${CODESIGN_CMD[@]}"; then
  echo "" >&2
  echo "codesign failed. Usually the cert is not trusted for Code Signing yet:" >&2
  echo "  Keychain Access → search \"${IDENTITY_NAME}\" → Trust → Code Signing → Always Trust" >&2
  echo "Or temporary: JSOCIAL_ADHOC_SIGN=1 ./scripts/bundle-macos.sh" >&2
  exit 1
fi

echo "Created ${APP_DIR}"
codesign -dv --verbose=2 "${APP_DIR}" 2>&1 | grep -E '^(Authority|Identifier|Signature|Flags)=' || true

# Migrate/delete legacy WebCrypto Keychain item (app owns Application Support key).
"${ROOT}/scripts/fix-webcrypto-keychain.sh"

# Fail the build if signing drifted to ad-hoc (standard path must stay stable).
"${ROOT}/scripts/verify-dev-signing.sh" "${APP_DIR}"

echo "Launch with: open \"${APP_DIR}\""
echo "Tip: killall JSocial before open so you run the new binary."
