#!/usr/bin/env bash
# Stable local code-signing identity so TCC + Keychain ACLs survive rebuilds.
#
# Ad-hoc signing changes cdhash every build → re-approve forever.
# Prefer an existing "J-SOCIAL Dev" identity (do not regenerate — new cert
# resets TCC). New installs use a dedicated keychain with a known password
# so codesign never prompts for login-keychain access.
#
# See docs/dev-signing.md.
set -euo pipefail

IDENTITY_NAME="${JSOCIAL_SIGN_IDENTITY:-J-SOCIAL Dev}"
KEYCHAIN_NAME="jsocial-signing.keychain-db"
DEDICATED="${HOME}/Library/Keychains/${KEYCHAIN_NAME}"
# Not secrets: they only protect a throwaway keychain holding a self-signed local certificate.
KEYCHAIN_PASSWORD="jsocial-dev"
P12_PASSWORD="jsocial-dev"

LOGIN_KEYCHAIN="${HOME}/Library/Keychains/login.keychain-db"
if [[ ! -f "${LOGIN_KEYCHAIN}" ]]; then
  LOGIN_KEYCHAIN="${HOME}/Library/Keychains/login.keychain"
fi

identity_in() {
  local kc="${1:-}"
  if [[ -n "${kc}" ]]; then
    security find-identity -v -p codesigning "${kc}" 2>/dev/null \
      | grep -F "\"${IDENTITY_NAME}\"" >/dev/null
  else
    security find-identity -v -p codesigning 2>/dev/null \
      | grep -F "\"${IDENTITY_NAME}\"" >/dev/null
  fi
}

unlock_dedicated() {
  security unlock-keychain -p "${KEYCHAIN_PASSWORD}" "${DEDICATED}" >/dev/null
  security set-keychain-settings "${DEDICATED}" >/dev/null 2>&1 || true
  local current
  current="$(security list-keychains -d user | tr -d '"')"
  if ! printf '%s\n' "${current}" | grep -F "${DEDICATED}" >/dev/null; then
    # shellcheck disable=SC2086
    security list-keychains -d user -s "${DEDICATED}" ${current}
  fi
}

allow_codesign_on() {
  local kc="$1"
  local pass="$2"
  security set-key-partition-list \
    -S "apple-tool:,apple:,codesign:" \
    -s -k "${pass}" \
    "${kc}" >/dev/null 2>&1 || true
}

# --- Existing dedicated identity ---------------------------------------------
if [[ -f "${DEDICATED}" ]] && identity_in "${DEDICATED}"; then
  unlock_dedicated
  allow_codesign_on "${DEDICATED}" "${KEYCHAIN_PASSWORD}"
  echo "Signing identity OK: ${IDENTITY_NAME} (${KEYCHAIN_NAME})"
  exit 0
fi

# --- Existing login-keychain identity (older setup) — keep it ----------------
if identity_in; then
  allow_codesign_on "${LOGIN_KEYCHAIN}" ""
  echo "Signing identity OK: ${IDENTITY_NAME} (login keychain)"
  echo "tip: codesign may ask once — click Always Allow"
  exit 0
fi

# --- First-time create in dedicated keychain ---------------------------------
echo "Creating self-signed code-signing identity: ${IDENTITY_NAME}"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/jsocial-sign.XXXXXX")"
cleanup() { rm -rf "${TMP}"; }
trap cleanup EXIT

openssl req -x509 -newkey rsa:2048 -days 3650 \
  -keyout "${TMP}/dev.key" -out "${TMP}/dev.crt" -nodes \
  -subj "/CN=${IDENTITY_NAME}" \
  -addext "keyUsage=critical,digitalSignature" \
  -addext "extendedKeyUsage=codeSigning"

# LibreSSL/OpenSSL on CI may not support `-legacy`; try plain export first.
if ! openssl pkcs12 -export \
  -in "${TMP}/dev.crt" -inkey "${TMP}/dev.key" \
  -out "${TMP}/dev.p12" -password "pass:${P12_PASSWORD}" 2>/dev/null
then
  openssl pkcs12 -export -legacy \
    -in "${TMP}/dev.crt" -inkey "${TMP}/dev.key" \
    -out "${TMP}/dev.p12" -password "pass:${P12_PASSWORD}"
fi

if [[ -f "${DEDICATED}" ]]; then
  security delete-keychain "${DEDICATED}" 2>/dev/null || true
fi
security create-keychain -p "${KEYCHAIN_PASSWORD}" "${DEDICATED}"
unlock_dedicated

security import "${TMP}/dev.p12" -k "${DEDICATED}" \
  -P "${P12_PASSWORD}" -T /usr/bin/codesign -T /usr/bin/security

allow_codesign_on "${DEDICATED}" "${KEYCHAIN_PASSWORD}"

security add-trusted-cert -d -r trustRoot -p codeSign -k "${LOGIN_KEYCHAIN}" \
  "${TMP}/dev.crt" 2>/dev/null \
  || security add-trusted-cert -d -r trustRoot -p codeSign \
    "${TMP}/dev.crt" 2>/dev/null \
  || echo "note: could not auto-trust — set Code Signing → Always Trust in Keychain Access" >&2

sleep 1
if ! identity_in "${DEDICATED}"; then
  echo "error: identity '${IDENTITY_NAME}' not available in ${KEYCHAIN_NAME}" >&2
  echo "ONE-TIME: Keychain Access → search \"${IDENTITY_NAME}\" → Trust → Code Signing → Always Trust" >&2
  exit 1
fi

echo "Created and trusted identity: ${IDENTITY_NAME}"
echo "Grant notifications/camera/mic once on the next signed build — they should stick across rebuilds."
echo "Do NOT delete ${KEYCHAIN_NAME} (new cert = permissions reset again)."
