#!/usr/bin/env bash
# Migrate WebKit WebCrypto master key out of login Keychain → Application Support,
# then delete the Keychain item so rebuilds never re-prompt.
#
# The app also migrates on launch (WebCryptoMasterKeyStore). This script runs
# from bundle-macos.sh so the Keychain item is gone before the next open.
set -euo pipefail

LABEL="J-SOCIAL WebCrypto Master Key"
ACCOUNT="com.apple.WebKit.WebCrypto.master+local.jsocial.app"
LOGIN_KEYCHAIN="${HOME}/Library/Keychains/login.keychain-db"
if [[ ! -f "${LOGIN_KEYCHAIN}" ]]; then
  LOGIN_KEYCHAIN="${HOME}/Library/Keychains/login.keychain"
fi

SUPPORT="${HOME}/Library/Application Support/J-SOCIAL"
KEYFILE="${SUPPORT}/webcrypto-master.key"
mkdir -p "${SUPPORT}"

keyfile_ok() {
  [[ -f "${KEYFILE}" ]] && [[ "$(wc -c < "${KEYFILE}" | tr -d ' ')" -eq 16 ]]
}

migrate_from_keychain() {
  local pass tmp
  pass="$(security find-generic-password -a "${ACCOUNT}" -w "${LOGIN_KEYCHAIN}" 2>/dev/null \
    || security find-generic-password -l "${LABEL}" -w "${LOGIN_KEYCHAIN}" 2>/dev/null \
    || true)"
  [[ -n "${pass}" ]] || return 1

  tmp="$(mktemp)"
  # Password is usually base64 of 16 bytes.
  if printf '%s' "${pass}" | base64 -d >"${tmp}" 2>/dev/null \
    && [[ "$(wc -c < "${tmp}" | tr -d ' ')" -eq 16 ]]; then
    mv "${tmp}" "${KEYFILE}"
    return 0
  fi
  # Raw 16-byte password string.
  if [[ "${#pass}" -eq 16 ]]; then
    printf '%s' "${pass}" >"${KEYFILE}"
    rm -f "${tmp}"
    return 0
  fi
  rm -f "${tmp}"
  echo "warning: could not normalize Keychain WebCrypto key; leaving Keychain item" >&2
  return 1
}

if ! keyfile_ok; then
  if migrate_from_keychain; then
    echo "Migrated WebCrypto master key → ${KEYFILE}"
  fi
fi

if keyfile_ok; then
  deleted=0
  security delete-generic-password -l "${LABEL}" "${LOGIN_KEYCHAIN}" >/dev/null 2>&1 && deleted=1 || true
  security delete-generic-password -a "${ACCOUNT}" "${LOGIN_KEYCHAIN}" >/dev/null 2>&1 && deleted=1 || true
  if [[ "${deleted}" -eq 1 ]]; then
    echo "Removed Keychain WebCrypto item (app/file owns master key)."
  else
    echo "No Keychain WebCrypto item (OK)."
  fi
else
  echo "WebCrypto key file not ready — Keychain item left for app migration on launch."
fi
