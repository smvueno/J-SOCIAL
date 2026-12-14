#!/usr/bin/env bash
# Assert the local .app is stably signed (TCC/Keychain survive rebuilds).
# See docs/dev-signing.md. Called from bundle-macos.sh; safe to run alone.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP_DIR="${1:-${ROOT}/build/J-SOCIAL.app}"
IDENTITY_NAME="${JSOCIAL_SIGN_IDENTITY:-J-SOCIAL Dev}"
EXPECT_ADHOC="${JSOCIAL_ADHOC_SIGN:-}"

if [[ ! -d "${APP_DIR}" ]]; then
  echo "error: missing ${APP_DIR} — run ./scripts/bundle-macos.sh first" >&2
  exit 1
fi

INFO="$(codesign -dv --verbose=4 "${APP_DIR}" 2>&1 || true)"
IDENTIFIER="$(printf '%s\n' "${INFO}" | sed -n 's/^Identifier=//p' | head -1)"
AUTHORITY="$(printf '%s\n' "${INFO}" | sed -n 's/^Authority=//p' | head -1)"
SIGNATURE="$(printf '%s\n' "${INFO}" | sed -n 's/^Signature=//p' | head -1)"

if [[ "${IDENTIFIER}" != "local.jsocial.app" ]]; then
  echo "error: Identifier=${IDENTIFIER:-?} (want local.jsocial.app)" >&2
  exit 1
fi

if [[ "${EXPECT_ADHOC}" == "1" ]]; then
  echo "verify: ad-hoc allowed (JSOCIAL_ADHOC_SIGN=1) — TCC/Keychain will reset each rebuild"
  exit 0
fi

if [[ "${SIGNATURE}" == *"adhoc"* ]] || [[ -z "${AUTHORITY}" ]]; then
  echo "error: app is ad-hoc signed (Signature=${SIGNATURE:-?})" >&2
  echo "  Use ./scripts/bundle-macos.sh (stable ${IDENTITY_NAME}), not swift run." >&2
  exit 1
fi

if [[ "${AUTHORITY}" != "${IDENTITY_NAME}" ]]; then
  echo "error: Authority=${AUTHORITY} (want ${IDENTITY_NAME})" >&2
  exit 1
fi

# Soft check: legacy WebKit Keychain item should be gone (app owns file key).
if security find-generic-password -l "J-SOCIAL WebCrypto Master Key" >/dev/null 2>&1; then
  echo "warning: Keychain still has J-SOCIAL WebCrypto Master Key — run ./scripts/fix-webcrypto-keychain.sh" >&2
fi

KEYFILE="${HOME}/Library/Application Support/J-SOCIAL/webcrypto-master.key"
if [[ -f "${KEYFILE}" ]] && [[ "$(wc -c < "${KEYFILE}" | tr -d ' ')" -eq 16 ]]; then
  echo "verify: WebCrypto master key file OK"
else
  echo "verify: WebCrypto key file not created yet (OK until first launch)"
fi

echo "verify: OK — Identifier=${IDENTIFIER} Authority=${AUTHORITY}"
