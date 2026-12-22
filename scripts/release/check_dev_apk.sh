#!/usr/bin/env bash
# Checks that the built Orbit Dev APK can be installed next to Orbit: its own
# app id, and no provider name that the real app already uses.
# Usage: check_dev_apk.sh [apk]
set -euo pipefail
cd "$(dirname "$0")/../.."

apk="${1:-build/app/outputs/flutter-apk/app-profile.apk}"
fail() { echo "::error::$1"; exit 1; }

sdk="${ANDROID_HOME:-}"
if [ -n "$sdk" ]; then
  PATH="$(find "$sdk/build-tools" -mindepth 1 -maxdepth 1 -type d | sort -V | tail -n 1):$PATH"
fi

id="$(aapt dump badging "$apk" | sed -nE "1s/^package: name='([^']+)'.*/\1/p")"
[ "$id" = "com.sira.orbit.dev" ] || fail "app id is '$id', expected com.sira.orbit.dev"

providers="$(aapt dump xmltree "$apk" AndroidManifest.xml | sed -nE 's/.*android:authorities.*="([^"]+)" \(Raw.*/\1/p')"
[ -n "$providers" ] || fail "found no providers in the manifest"
while IFS= read -r name; do
  case "$name" in
    com.sira.orbit.dev.*) ;;
    *) fail "provider '$name' does not follow the app id" ;;
  esac
done <<< "$(printf '%s\n' "$providers" | tr ';' '\n')"
echo "$id can be installed next to Orbit."
