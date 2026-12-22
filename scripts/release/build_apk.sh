#!/usr/bin/env bash
# Builds the release APKs with the key given in ORBIT_KEYSTORE_BASE64,
# ORBIT_STORE_PASSWORD, ORBIT_KEY_PASSWORD and ORBIT_KEY_ALIAS.
# For CI only: it writes, then deletes, android/key.properties.
set -euo pipefail
cd "$(dirname "$0")/../.."

for name in ORBIT_KEYSTORE_BASE64 ORBIT_STORE_PASSWORD ORBIT_KEY_PASSWORD ORBIT_KEY_ALIAS; do
  if [ -z "${!name:-}" ]; then
    echo "::error::$name is not set. Run scripts/setup-release-secrets.ps1 once (docs/RELEASING.md)."
    exit 1
  fi
done
if [ -e android/key.properties ]; then
  echo "::error::android/key.properties already exists, refusing to overwrite it."
  exit 1
fi

umask 077
keydir="$(mktemp -d)"
trap 'rm -rf "$keydir" android/key.properties' EXIT
printf '%s' "$ORBIT_KEYSTORE_BASE64" | base64 -d > "$keydir/orbit.jks"
# The values are copied from a key.properties file as written there, so they
# already carry any escaping that format needs.
{
  printf 'storeFile=%s\n' "$keydir/orbit.jks"
  printf 'storePassword=%s\n' "$ORBIT_STORE_PASSWORD"
  printf 'keyPassword=%s\n' "$ORBIT_KEY_PASSWORD"
  printf 'keyAlias=%s\n' "$ORBIT_KEY_ALIAS"
} > android/key.properties
unset ORBIT_KEYSTORE_BASE64 ORBIT_STORE_PASSWORD ORBIT_KEY_PASSWORD ORBIT_KEY_ALIAS

# --split-per-abi stays: it adds 2000 to the arm64 build number, and every
# installed Orbit has it.
flutter build apk --release --split-per-abi
